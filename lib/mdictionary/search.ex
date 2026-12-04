defmodule Mdictionary.Search do
  @moduledoc """
  Dictionary search powered by the unified `search_documents` index and
  GIN-trigram-indexed published `definitions`.

  Returns only published entries. Ranking follows SPEC §6.5:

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

  @default_limit 20
  @max_limit 100
  @valid_matches ~w(auto exact prefix)
  @min_definition_query_len 3

  @rank %{
    "exact" => 1,
    "nfc" => 2,
    "search_key" => 3,
    "variant" => 4,
    "morphology" => 5,
    "prefix" => 6,
    "definition" => 7
  }

  def search(query_text, opts \\ []) do
    match = Keyword.get(opts, :match, "auto")

    with :ok <- MongolianText.validate_text(query_text),
         :ok <- validate_match(match) do
      limit = opts |> Keyword.get(:limit, @default_limit) |> clamp_limit()
      include_definitions? = Keyword.get(opts, :include_definitions, true)
      include_definitions_match? = Keyword.get(opts, :include_definition_match, match == "auto")

      original = String.trim(query_text)
      nfc = MongolianText.normalize_unicode(original)
      key = MongolianText.to_search_key(original)

      ranked =
        []
        |> maybe_exact_document_matches(original, nfc, key, match, limit)
        |> maybe_prefix_matches(nfc, key, match, limit)
        |> maybe_definition_matches(
          original,
          include_definitions_match? and match == "auto",
          limit
        )
        |> rank_and_dedupe()

      has_more = length(ranked) > limit

      results =
        ranked
        |> Enum.take(limit)
        |> maybe_attach_definitions(include_definitions?)

      {:ok, %{data: results, meta: %{next_cursor: nil, has_more: has_more}}}
    end
  end

  @doc """
  Look up registered morphological forms with bounded limit and `has_more` metadata.

  Returns multiple ranked candidates; never forces a single result.
  """
  def morphology_lookup(form_text, opts \\ []) do
    with :ok <- MongolianText.validate_text(form_text) do
      limit = opts |> Keyword.get(:limit, @default_limit) |> clamp_limit()
      original = String.trim(form_text)
      key = MongolianText.to_search_key(original)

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
          order_by: [desc: m.confidence, asc: m.inserted_at, asc: m.id],
          limit: ^(limit + 1),
          select: %{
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
        |> Repo.all()

      has_more = length(rows) > limit

      candidates =
        rows
        |> Enum.take(limit)
        |> Enum.map(fn row ->
          Map.update!(row, :confidence, fn
            nil -> nil
            %Decimal{} = d -> Decimal.to_float(d)
            other -> other
          end)
        end)

      {:ok, %{data: candidates, meta: %{has_more: has_more}}}
    end
  end

  defp validate_match(match) when match in @valid_matches, do: :ok
  defp validate_match(_), do: {:error, :invalid_match}

  # Single indexed query on search_documents joined with published lexicon_entries.
  # Prioritizes lemma -> variant -> morphology in SQL before applying the fetch limit.
  defp maybe_exact_document_matches(acc, original, nfc, key, match, limit)
       when match in ["auto", "exact"] do
    fetch_limit = query_fetch_limit(limit)

    rows =
      from(sd in SearchDocument,
        join: e in Entry,
        on: e.id == sd.entry_id,
        where: e.status == "published" and is_nil(e.deleted_at),
        where: sd.search_key == ^key,
        order_by: [
          asc:
            fragment(
              "CASE ? WHEN 'lemma' THEN 1 WHEN 'variant' THEN 2 WHEN 'morphology' THEN 3 ELSE 4 END",
              sd.match_kind
            ),
          asc: sd.lemma_text,
          asc: sd.entry_id,
          asc: sd.id
        ],
        limit: ^fetch_limit,
        select: {
          sd.entry_id,
          sd.lemma_text,
          sd.form_text,
          sd.normalized_text,
          sd.search_key,
          sd.match_kind,
          sd.script_code,
          sd.is_verified,
          sd.part_of_speech,
          sd.short_definition
        }
      )
      |> Repo.all()

    hits =
      Enum.map(rows, fn {entry_id, lemma_text, form_text, normalized, _search_key, match_kind,
                         script, verified, pos, short_def} ->
        matched_form = form_text || lemma_text

        match_type =
          case match_kind do
            "lemma" ->
              cond do
                matched_form == original -> "exact"
                normalized == nfc -> "nfc"
                true -> "search_key"
              end

            "variant" ->
              "variant"

            "morphology" ->
              "morphology"

            _ ->
              "search_key"
          end

        hit(entry_id, lemma_text, script, verified, match_type, matched_form, pos, short_def)
      end)

    acc ++ hits
  end

  defp maybe_exact_document_matches(acc, _, _, _, _, _), do: acc

  defp maybe_prefix_matches(acc, nfc, key, match, limit) when match in ["auto", "prefix"] do
    if unique_entry_count(acc) > limit do
      acc
    else
      pattern = "#{escape_like(key)}%"
      fetch_limit = query_fetch_limit(limit)

      base_query =
        from(sd in SearchDocument,
          join: e in Entry,
          on: e.id == sd.entry_id,
          where: e.status == "published" and is_nil(e.deleted_at),
          where: sd.match_kind == "lemma" and sd.search_key != ^key,
          order_by: [asc: sd.lemma_text, asc: sd.entry_id],
          limit: ^fetch_limit,
          select: {
            sd.entry_id,
            sd.lemma_text,
            sd.script_code,
            sd.is_verified,
            sd.part_of_speech,
            sd.short_definition
          }
        )

      query =
        if key == nfc do
          where(base_query, [sd], like(sd.search_key, ^pattern))
        else
          nfc_pattern = "#{escape_like(nfc)}%"

          where(
            base_query,
            [sd],
            like(sd.search_key, ^pattern) or like(sd.normalized_text, ^nfc_pattern)
          )
        end

      hits =
        query
        |> Repo.all()
        |> Enum.map(fn {entry_id, lemma, script, verified, pos, short_def} ->
          hit(entry_id, lemma, script, verified, "prefix", lemma, pos, short_def)
        end)

      acc ++ hits
    end
  end

  defp maybe_prefix_matches(acc, _, _, _, _), do: acc

  defp maybe_definition_matches(acc, original, true, limit) do
    # `LIKE '%term%'` needs at least 3 characters to utilize the GIN pg_trgm index.
    if String.length(original) < @min_definition_query_len or unique_entry_count(acc) > limit do
      acc
    else
      pattern = "%#{escape_like(original)}%"
      fetch_limit = query_fetch_limit(limit)

      rows =
        from(d in Definition,
          join: e in Entry,
          on: e.id == d.entry_id,
          join: l in Lemma,
          on: l.entry_id == e.id and l.is_primary == true,
          where: is_nil(e.deleted_at) and e.status == "published" and d.status == "published",
          where: like(d.definition_text, ^pattern),
          order_by: [asc: l.lemma_text, asc: e.id],
          limit: ^fetch_limit,
          select: {l.lemma_text, l.script_code, e.id, e.is_verified, l.lemma_text}
        )
        |> Repo.all()

      hits =
        Enum.map(rows, fn {lemma, script, entry_id, verified, form} ->
          hit(entry_id, lemma, script, verified, "definition", form, nil, nil, true)
        end)

      acc ++ hits
    end
  end

  defp maybe_definition_matches(acc, _, _, _), do: acc

  defp hit(
         entry_id,
         lemma,
         script,
         verified,
         match_type,
         matched_form,
         pos,
         short_def,
         needs_def? \\ false
       ) do
    %{
      id: entry_id,
      lemma: lemma,
      script: script,
      part_of_speech: pos,
      short_definition: short_def,
      match_type: match_type,
      matched_form: matched_form,
      verified: verified,
      _rank: Map.get(@rank, match_type, 99),
      _needs_def: needs_def?
    }
  end

  defp rank_and_dedupe(results) do
    results
    |> Enum.sort_by(&{&1._rank, &1.lemma, &1.id})
    |> Enum.reduce({[], MapSet.new()}, fn item, {acc, seen} ->
      if MapSet.member?(seen, item.id) do
        {acc, seen}
      else
        {[Map.delete(item, :_rank) | acc], MapSet.put(seen, item.id)}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end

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

  defp unique_entry_count(hits) do
    hits
    |> Enum.reduce(MapSet.new(), &MapSet.put(&2, &1.id))
    |> MapSet.size()
  end

  defp query_fetch_limit(limit), do: min(max(limit * 2 + 1, 50), 300)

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
