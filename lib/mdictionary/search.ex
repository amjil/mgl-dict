defmodule Mdictionary.Search do
  @moduledoc """
  Dictionary search powered by the unified `search_documents` index and
  GIN-trigram-indexed published `definitions`.

  Returns only published entries with deterministic SQL keyset cursor pagination.
  Ranking follows SPEC §6.5:

  1. original exact
  2. NFC exact
  3. search_key exact
  4. registered variant
  5. approved morphology
  6. prefix
  7. definition (optional substring)
  """

  import Ecto.Query

  alias Mdictionary.Lexicon.{
    Definition,
    Entry,
    GrammaticalTag,
    Lemma,
    MorphologicalForm,
    SearchDocument
  }

  alias Mdictionary.MongolianText
  alias Mdictionary.Repo
  alias Mdictionary.Validators

  @default_limit 20
  @max_limit 100
  @valid_matches ~w(auto exact prefix)
  @min_definition_query_len 3

  def search(query_text, opts \\ []) do
    match = Keyword.get(opts, :match, "auto")
    raw_cursor = Keyword.get(opts, :cursor)

    with :ok <- MongolianText.validate_text(query_text),
         :ok <- validate_match(match) do
      limit = opts |> Keyword.get(:limit, @default_limit) |> clamp_limit()
      include_definitions? = Keyword.get(opts, :include_definitions, true)

      include_definitions_match? =
        Keyword.get(opts, :include_definition_match, match == "auto") and match == "auto"

      original = String.trim(query_text)
      nfc = MongolianText.normalize_unicode(original)
      key = MongolianText.to_search_key(original)
      query_hash = hash_query(["search", original, match, include_definitions_match?])

      with {:ok, cursor} <- decode_cursor(raw_cursor, query_hash) do
        candidates_query =
          build_candidates_query(original, nfc, key, match, include_definitions_match?)

        # Deduplicate per entry_id keeping the highest-priority (lowest rank) match in SQL.
        deduped_query =
          from(c in subquery(candidates_query),
            distinct: c.id,
            order_by: [asc: c.id, asc: c.rank, asc: c.lemma, asc: c.matched_form],
            select: %{
              id: c.id,
              lemma: c.lemma,
              script: c.script,
              part_of_speech: c.part_of_speech,
              short_definition: c.short_definition,
              match_type: c.match_type,
              matched_form: c.matched_form,
              verified: c.verified,
              rank: c.rank,
              needs_def: c.needs_def
            }
          )

        rows =
          from(d in subquery(deduped_query),
            order_by: [asc: d.rank, asc: d.lemma, asc: d.id],
            limit: ^(limit + 1),
            select: %{
              id: d.id,
              lemma: d.lemma,
              script: d.script,
              part_of_speech: d.part_of_speech,
              short_definition: d.short_definition,
              match_type: d.match_type,
              matched_form: d.matched_form,
              verified: d.verified,
              _rank: d.rank,
              _needs_def: d.needs_def
            }
          )
          |> maybe_apply_cursor(cursor)
          |> Repo.all()

        has_more = length(rows) > limit
        page_rows = Enum.take(rows, limit)

        next_cursor =
          if has_more and page_rows != [] do
            last = List.last(page_rows)
            encode_cursor(last._rank, last.lemma, last.id, query_hash)
          else
            nil
          end

        results =
          page_rows
          |> Enum.map(&Map.delete(&1, :_rank))
          |> maybe_attach_definitions(include_definitions?)

        {:ok, %{data: results, meta: %{next_cursor: next_cursor, has_more: has_more}}}
      end
    end
  end

  @doc """
  Look up registered morphological forms with bounded limit and keyset cursor pagination.

  Returns multiple ranked candidates; never forces a single result.
  """
  def morphology_lookup(form_text, opts \\ []) do
    raw_cursor = Keyword.get(opts, :cursor)

    with :ok <- MongolianText.validate_text(form_text) do
      limit = opts |> Keyword.get(:limit, @default_limit) |> clamp_limit()
      original = String.trim(form_text)
      key = MongolianText.to_search_key(original)
      query_hash = hash_query(["morphology", key])

      with {:ok, cursor} <- decode_morph_cursor(raw_cursor, query_hash) do
        # Query only the indexed search_key column (exact/nfc forms always share the same search_key).
        rows =
          from(m in MorphologicalForm,
            join: l in Lemma,
            on: l.id == m.lemma_id,
            join: e in Entry,
            on: e.id == l.entry_id,
            left_join: g in GrammaticalTag,
            on: g.id == m.grammatical_tag_id,
            where: is_nil(e.deleted_at) and e.status == "published",
            where: m.review_status == "approved",
            where: m.search_key == ^key,
            order_by: [desc_nulls_last: m.confidence, asc: m.inserted_at, asc: m.id],
            limit: ^(limit + 1),
            select: %{
              _id: m.id,
              _inserted_at: m.inserted_at,
              _raw_confidence: m.confidence,
              entry_id: e.id,
              lemma: l.lemma_text,
              script: l.script_code,
              matched_form: m.form_text,
              grammatical_tag: g.code,
              grammatical_tag_label_mn: g.label_mn,
              segmentation: m.segmentation,
              confidence: m.confidence,
              match_source: "morphological_form",
              review_status: m.review_status
            }
          )
          |> maybe_apply_morph_cursor(cursor)
          |> Repo.all()

        has_more = length(rows) > limit
        page_rows = Enum.take(rows, limit)

        next_cursor =
          if has_more and page_rows != [] do
            last = List.last(page_rows)
            encode_morph_cursor(last._raw_confidence, last._inserted_at, last._id, query_hash)
          else
            nil
          end

        candidates =
          Enum.map(page_rows, fn row ->
            row
            |> Map.drop([:_id, :_inserted_at, :_raw_confidence])
            |> Map.update!(:confidence, fn
              nil -> nil
              %Decimal{} = d -> Decimal.to_float(d)
              other -> other
            end)
          end)

        {:ok, %{data: candidates, meta: %{next_cursor: next_cursor, has_more: has_more}}}
      end
    end
  end

  ## Candidate SQL branches

  defp build_candidates_query(original, nfc, key, match, include_definitions_match?) do
    branches =
      []
      |> maybe_add_branch(match in ["auto", "exact"], fn ->
        exact_candidates_query(original, nfc, key)
      end)
      |> maybe_add_branch(match in ["auto", "prefix"], fn ->
        prefix_candidates_query(nfc, key)
      end)
      |> maybe_add_branch(
        match == "auto" and include_definitions_match? and
          String.length(original) >= @min_definition_query_len,
        fn -> definition_candidates_query(original) end
      )

    Enum.reduce(branches, fn next_q, acc_q -> union_all(acc_q, ^next_q) end)
  end

  defp maybe_add_branch(list, true, fun), do: list ++ [fun.()]
  defp maybe_add_branch(list, false, _fun), do: list

  defp exact_candidates_query(original, nfc, key) do
    from(sd in SearchDocument,
      join: e in Entry,
      on: e.id == sd.entry_id,
      where: e.status == "published" and is_nil(e.deleted_at),
      where: sd.search_key == ^key,
      select: %{
        id: type(sd.entry_id, :binary_id),
        lemma: type(fragment("COALESCE(?, '')", sd.lemma_text), :string),
        script: type(sd.script_code, :string),
        part_of_speech: type(sd.part_of_speech, :string),
        short_definition: type(sd.short_definition, :string),
        match_type:
          type(
            fragment(
              "CASE ? WHEN 'lemma' THEN CASE WHEN COALESCE(?, ?) = ? THEN 'exact' WHEN ? = ? THEN 'nfc' ELSE 'search_key' END WHEN 'variant' THEN 'variant' WHEN 'morphology' THEN 'morphology' ELSE 'search_key' END",
              sd.match_kind,
              sd.form_text,
              sd.lemma_text,
              ^original,
              sd.normalized_text,
              ^nfc
            ),
            :string
          ),
        matched_form: type(fragment("COALESCE(?, ?)", sd.form_text, sd.lemma_text), :string),
        verified: type(sd.is_verified, :boolean),
        rank:
          type(
            fragment(
              "CASE ? WHEN 'lemma' THEN CASE WHEN COALESCE(?, ?) = ? THEN 1 WHEN ? = ? THEN 2 ELSE 3 END WHEN 'variant' THEN 4 WHEN 'morphology' THEN 5 ELSE 3 END",
              sd.match_kind,
              sd.form_text,
              sd.lemma_text,
              ^original,
              sd.normalized_text,
              ^nfc
            ),
            :integer
          ),
        needs_def: type(fragment("FALSE"), :boolean)
      }
    )
  end

  defp prefix_candidates_query(nfc, key) do
    pattern = "#{escape_like(key)}%"

    base =
      from(sd in SearchDocument,
        join: e in Entry,
        on: e.id == sd.entry_id,
        where: e.status == "published" and is_nil(e.deleted_at),
        where: sd.match_kind == "lemma" and sd.search_key != ^key,
        select: %{
          id: type(sd.entry_id, :binary_id),
          lemma: type(fragment("COALESCE(?, '')", sd.lemma_text), :string),
          script: type(sd.script_code, :string),
          part_of_speech: type(sd.part_of_speech, :string),
          short_definition: type(sd.short_definition, :string),
          match_type: type(fragment("'prefix'::text"), :string),
          matched_form: type(fragment("COALESCE(?, '')", sd.lemma_text), :string),
          verified: type(sd.is_verified, :boolean),
          rank: type(fragment("6"), :integer),
          needs_def: type(fragment("FALSE"), :boolean)
        }
      )

    if key == nfc do
      where(base, [sd], like(sd.search_key, ^pattern))
    else
      nfc_pattern = "#{escape_like(nfc)}%"

      where(
        base,
        [sd],
        like(sd.search_key, ^pattern) or like(sd.normalized_text, ^nfc_pattern)
      )
    end
  end

  defp definition_candidates_query(original) do
    pattern = "%#{escape_like(original)}%"

    from(d in Definition,
      join: e in Entry,
      on: e.id == d.entry_id,
      join: l in Lemma,
      on: l.entry_id == e.id and l.is_primary == true,
      where: is_nil(e.deleted_at) and e.status == "published" and d.status == "published",
      where: like(d.definition_text, ^pattern),
      select: %{
        id: type(e.id, :binary_id),
        lemma: type(l.lemma_text, :string),
        script: type(l.script_code, :string),
        part_of_speech: type(fragment("NULL::text"), :string),
        short_definition: type(fragment("NULL::text"), :string),
        match_type: type(fragment("'definition'::text"), :string),
        matched_form: type(l.lemma_text, :string),
        verified: type(e.is_verified, :boolean),
        rank: type(fragment("7"), :integer),
        needs_def: type(fragment("TRUE"), :boolean)
      }
    )
  end

  ## Keyset cursor helpers

  defp maybe_apply_cursor(query, nil), do: query

  defp maybe_apply_cursor(query, %{rank: r, lemma: l, id: id}) do
    where(
      query,
      [d],
      d.rank > ^r or
        (d.rank == ^r and d.lemma > ^l) or
        (d.rank == ^r and d.lemma == ^l and d.id > type(^id, :binary_id))
    )
  end

  defp hash_query(parts) do
    parts
    |> Jason.encode!()
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.url_encode64(padding: false)
    |> binary_part(0, 16)
  end

  defp encode_cursor(rank, lemma, id, query_hash) do
    %{"v" => 1, "r" => rank, "l" => lemma, "i" => id, "q" => query_hash}
    |> Jason.encode!()
    |> Base.url_encode64(padding: false)
  end

  defp decode_cursor(nil, _expected_hash), do: {:ok, nil}
  defp decode_cursor("", _expected_hash), do: {:ok, nil}

  defp decode_cursor(raw, expected_hash) when is_binary(raw) do
    with {:ok, json} <- Base.url_decode64(raw, padding: false),
         {:ok, %{"v" => 1, "r" => rank, "l" => lemma, "i" => id, "q" => q_hash}}
         when is_integer(rank) and rank in 1..7 and is_binary(lemma) and is_binary(q_hash) <-
           Jason.decode(json),
         true <- Plug.Crypto.secure_compare(q_hash, expected_hash),
         {:ok, uuid} <- Validators.cast_uuid(id) do
      {:ok, %{rank: rank, lemma: lemma, id: uuid}}
    else
      _ -> {:error, :invalid_cursor}
    end
  end

  defp decode_cursor(_, _), do: {:error, :invalid_cursor}

  defp maybe_apply_morph_cursor(query, nil), do: query

  defp maybe_apply_morph_cursor(query, %{confidence: nil, inserted_at: ts, id: id}) do
    where(
      query,
      [m],
      is_nil(m.confidence) and
        (m.inserted_at > ^ts or (m.inserted_at == ^ts and m.id > ^id))
    )
  end

  defp maybe_apply_morph_cursor(query, %{confidence: %Decimal{} = c, inserted_at: ts, id: id}) do
    where(
      query,
      [m],
      is_nil(m.confidence) or
        m.confidence < ^c or
        (m.confidence == ^c and m.inserted_at > ^ts) or
        (m.confidence == ^c and m.inserted_at == ^ts and m.id > ^id)
    )
  end

  defp encode_morph_cursor(confidence, inserted_at, id, query_hash) do
    %{
      "v" => 1,
      "c" => confidence && Decimal.to_string(confidence),
      "t" => DateTime.to_iso8601(inserted_at),
      "i" => id,
      "q" => query_hash
    }
    |> Jason.encode!()
    |> Base.url_encode64(padding: false)
  end

  defp decode_morph_cursor(nil, _expected_hash), do: {:ok, nil}
  defp decode_morph_cursor("", _expected_hash), do: {:ok, nil}

  defp decode_morph_cursor(raw, expected_hash) when is_binary(raw) do
    with {:ok, json} <- Base.url_decode64(raw, padding: false),
         {:ok, %{"v" => 1, "c" => raw_conf, "t" => raw_ts, "i" => id, "q" => q_hash}}
         when is_binary(raw_ts) and is_binary(q_hash) <- Jason.decode(json),
         true <- Plug.Crypto.secure_compare(q_hash, expected_hash),
         {:ok, confidence} <- parse_optional_decimal(raw_conf),
         {:ok, inserted_at, 0} <- DateTime.from_iso8601(raw_ts),
         {:ok, uuid} <- Validators.cast_uuid(id) do
      {:ok, %{confidence: confidence, inserted_at: inserted_at, id: uuid}}
    else
      _ -> {:error, :invalid_cursor}
    end
  end

  defp decode_morph_cursor(_, _), do: {:error, :invalid_cursor}

  defp parse_optional_decimal(nil), do: {:ok, nil}

  defp parse_optional_decimal(str) when is_binary(str) do
    case Decimal.parse(str) do
      {dec, ""} -> {:ok, dec}
      _ -> :error
    end
  end

  defp parse_optional_decimal(_), do: :error

  ## Formatting & validation helpers

  defp validate_match(match) when match in @valid_matches, do: :ok
  defp validate_match(_), do: {:error, :invalid_match}

  defp maybe_attach_definitions([], _), do: []

  defp maybe_attach_definitions(results, false) do
    Enum.map(results, fn result ->
      result
      |> Map.delete(:_needs_def)
      |> Map.put(:short_definition, nil)
      |> Map.put(:part_of_speech, nil)
    end)
  end

  defp maybe_attach_definitions(results, true) do
    ids =
      results
      |> Enum.filter(&Map.get(&1, :_needs_def, false))
      |> Enum.map(& &1.id)

    defs =
      case ids do
        [] ->
          %{}

        _ ->
          from(d in Definition,
            left_join: p in assoc(d, :part_of_speech),
            where: d.entry_id in ^ids and d.status == "published",
            distinct: d.entry_id,
            order_by: [asc: d.entry_id, asc: d.sense_number],
            select: {d.entry_id, {d.definition_text, p.code}}
          )
          |> Repo.all()
          |> Map.new()
      end

    Enum.map(results, fn result ->
      needs_def? = Map.get(result, :_needs_def, false)
      cleaned = Map.delete(result, :_needs_def)

      if needs_def? do
        case Map.get(defs, cleaned.id) do
          {text, pos} ->
            cleaned
            |> Map.put(:short_definition, truncate(text, 80))
            |> Map.put(:part_of_speech, pos)

          nil ->
            cleaned
        end
      else
        cleaned
      end
    end)
  end

  defp clamp_limit(n) when is_integer(n) and n > 0, do: min(n, @max_limit)
  defp clamp_limit(_), do: @default_limit

  defp escape_like(text) do
    text
    |> String.replace("\\", "\\\\")
    |> String.replace("%", "\\%")
    |> String.replace("_", "\\_")
  end

  defp truncate(text, max) when is_binary(text) do
    if String.length(text) <= max, do: text, else: String.slice(text, 0, max) <> "…"
  end

  defp truncate(_, _), do: nil
end
