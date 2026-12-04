defmodule Mdictionary.Quality do
  @moduledoc """
  Data quality checks for import rows and lexicon entries (SPEC §9.3).
  """

  import Ecto.Query

  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.{Entry, Lemma, PartOfSpeech}
  alias Mdictionary.MongolianText
  alias Mdictionary.Repo
  alias Mdictionary.Sources
  alias Mdictionary.Sources.LexiconSource

  @builtin_pos ~w(noun verb adjective adverb particle interjection)
  @prefetch_chunk_size 5_000

  @doc """
  Validate a single normalized import payload map.

  Returns `:ok` or `{:error, [issue]}` where each issue is
  `%{code: atom, message: String.t()}`.
  """
  def check_import_row(payload, opts \\ []) when is_map(payload) do
    source_id = Keyword.get(opts, :source_id)
    issues = []

    issues = require_text(issues, payload, "lemma_text", :missing_lemma)
    issues = require_text(issues, payload, "definition_text", :missing_definition)
    issues = check_pos(issues, payload)
    issues = check_unicode(issues, payload)
    issues = check_source_license(issues, source_id)
    issues = check_duplicate_entry_code(issues, payload)
    issues = check_duplicate_lemma(issues, payload)

    case issues do
      [] -> :ok
      list -> {:error, Enum.reverse(list)}
    end
  end

  @doc """
  Batch-validate normalized import rows with chunked DB prefetching and
  in-batch duplicate detection (entry_code and lemma_text).

  Returns a list of `{row_number, payload, :ok | {:error, [issue]}}` in original order.
  """
  def check_import_rows(rows, opts \\ []) when is_list(rows) do
    source_id = Keyword.get(opts, :source_id)
    source_issues = check_source_license([], source_id)

    valid_pos =
      from(p in PartOfSpeech, select: p.code)
      |> Repo.all()
      |> MapSet.new()
      |> MapSet.union(MapSet.new(@builtin_pos))

    existing_codes = prefetch_existing_codes(rows)
    existing_lemmas = prefetch_existing_lemmas(rows)

    {checked_rev, _seen_codes, _seen_lemmas} =
      Enum.reduce(rows, {[], MapSet.new(), MapSet.new()}, fn row,
                                                             {acc, seen_codes, seen_lemmas} ->
        row_number = Map.get(row, "_row_number")
        payload = Map.delete(row, "_row_number")

        {result, next_codes, next_lemmas} =
          check_row_with_context(
            payload,
            source_issues,
            valid_pos,
            existing_codes,
            existing_lemmas,
            seen_codes,
            seen_lemmas
          )

        {[{row_number, payload, result} | acc], next_codes, next_lemmas}
      end)

    Enum.reverse(checked_rev)
  end

  @doc "Quality gate before publishing an entry."
  def check_entry_for_publish(%Entry{} = entry) do
    entry =
      Repo.preload(entry, [
        :lemmas,
        :examples,
        definitions: :part_of_speech,
        entry_sources: :source,
        lemmas: [:morphological_forms]
      ])

    issues = []

    issues =
      if entry.lemmas == [],
        do: [issue(:missing_lemma, "Entry has no lemma") | issues],
        else: issues

    issues =
      if entry.definitions == [] do
        [issue(:missing_definition, "Entry has no definition") | issues]
      else
        issues
      end

    issues =
      if Enum.any?(entry.definitions, & &1.part_of_speech_id) do
        issues
      else
        [issue(:missing_pos, "Definition missing part of speech") | issues]
      end

    issues =
      if Enum.any?(entry.entry_sources, fn es ->
           es.source && LexiconSource.publishable?(es.source)
         end) do
        issues
      else
        [issue(:invalid_source_license, "No publishable licensed source") | issues]
      end

    issues =
      Enum.reduce(entry.lemmas, issues, fn lemma, acc ->
        case MongolianText.validate_text(lemma.lemma_text) do
          :ok -> acc
          {:error, reason} -> [issue(:invalid_lemma_text, "Lemma invalid: #{reason}") | acc]
        end
      end)

    issues =
      Enum.reduce(entry.examples || [], issues, fn ex, acc ->
        if is_nil(ex.source_id) and ex.usage_context != "authored" do
          [issue(:example_missing_source, "Example lacks source or authored mark") | acc]
        else
          acc
        end
      end)

    case issues do
      [] -> :ok
      list -> {:error, Enum.reverse(list)}
    end
  end

  @doc "Scan published/draft corpus for exact duplicate lemmas."
  def find_exact_lemma_duplicates do
    from(l in Lemma,
      join: e in Entry,
      on: e.id == l.entry_id,
      where: is_nil(e.deleted_at),
      group_by: [l.lemma_text, l.language_code, l.script_code],
      having: count(l.id) > 1,
      select: %{
        lemma_text: l.lemma_text,
        language_code: l.language_code,
        script_code: l.script_code,
        count: count(l.id)
      }
    )
    |> Repo.all()
  end

  @doc """
  List exact duplicate lemmas with their linked entries for QA triage.

  Options: `:limit` (default 50, max 200).
  """
  def list_exact_lemma_duplicates(opts \\ []) do
    limit = opts |> Keyword.get(:limit, 50) |> min(200) |> max(1)

    groups =
      from(l in Lemma,
        join: e in Entry,
        on: e.id == l.entry_id,
        where: is_nil(e.deleted_at),
        group_by: [l.lemma_text, l.language_code, l.script_code],
        having: count(l.id) > 1,
        order_by: [desc: count(l.id), asc: l.lemma_text],
        limit: ^limit,
        select: %{
          lemma_text: l.lemma_text,
          language_code: l.language_code,
          script_code: l.script_code,
          count: count(l.id)
        }
      )
      |> Repo.all()

    case groups do
      [] ->
        []

      _ ->
        lemma_texts = groups |> Enum.map(& &1.lemma_text) |> Enum.uniq()

        members_by_key =
          from(l in Lemma,
            join: e in Entry,
            on: e.id == l.entry_id,
            where: is_nil(e.deleted_at) and l.lemma_text in ^lemma_texts,
            order_by: [asc: e.entry_code],
            select: %{
              lemma_text: l.lemma_text,
              language_code: l.language_code,
              script_code: l.script_code,
              entry_id: e.id,
              entry_code: e.entry_code,
              status: e.status
            }
          )
          |> Repo.all()
          |> Enum.group_by(&{&1.lemma_text, &1.language_code, &1.script_code})

        Enum.map(groups, fn g ->
          key = {g.lemma_text, g.language_code, g.script_code}

          entries =
            members_by_key
            |> Map.get(key, [])
            |> Enum.uniq_by(& &1.entry_id)

          Map.put(g, :entries, entries)
        end)
    end
  end

  defp prefetch_existing_codes(rows) do
    rows
    |> Enum.map(&payload_get(&1, "entry_code"))
    |> Enum.filter(&(is_binary(&1) and &1 != ""))
    |> Enum.uniq()
    |> Enum.chunk_every(@prefetch_chunk_size)
    |> Enum.flat_map(fn chunk ->
      from(e in Entry, where: e.entry_code in ^chunk, select: e.entry_code)
      |> Repo.all()
    end)
    |> MapSet.new()
  end

  defp prefetch_existing_lemmas(rows) do
    # Group by {language_code, script_code} to hit lemmas_lang_script_text_idx directly.
    rows
    |> Enum.reduce(%{}, fn row, acc ->
      lemma = payload_get(row, "lemma_text")

      if is_binary(lemma) and lemma != "" do
        lang = payload_get(row, "language_code") || "mn"
        script = payload_get(row, "script_code") || "Mong"
        Map.update(acc, {lang, script}, MapSet.new([lemma]), &MapSet.put(&1, lemma))
      else
        acc
      end
    end)
    |> Enum.flat_map(fn {{lang, script}, lemma_set} ->
      lemma_set
      |> MapSet.to_list()
      |> Enum.chunk_every(@prefetch_chunk_size)
      |> Enum.flat_map(fn chunk ->
        from(l in Lemma,
          join: e in Entry,
          on: e.id == l.entry_id,
          where:
            is_nil(e.deleted_at) and l.language_code == ^lang and l.script_code == ^script and
              l.lemma_text in ^chunk,
          select: {l.language_code, l.script_code, l.lemma_text}
        )
        |> Repo.all()
      end)
    end)
    |> MapSet.new()
  end

  defp check_row_with_context(
         payload,
         source_issues,
         valid_pos,
         existing_codes,
         existing_lemmas,
         seen_codes,
         seen_lemmas
       ) do
    issues = []
    issues = require_text(issues, payload, "lemma_text", :missing_lemma)
    issues = require_text(issues, payload, "definition_text", :missing_definition)
    issues = check_pos_from_set(issues, payload, valid_pos)
    issues = check_unicode(issues, payload)
    issues = source_issues ++ issues

    code = payload_get(payload, "entry_code")

    {issues, next_codes} =
      cond do
        not is_binary(code) or code == "" ->
          {issues, seen_codes}

        MapSet.member?(existing_codes, code) ->
          {[issue(:duplicate_entry_code, "entry_code already exists: #{code}") | issues],
           seen_codes}

        MapSet.member?(seen_codes, code) ->
          {[issue(:duplicate_entry_code, "Duplicate entry_code in batch: #{code}") | issues],
           seen_codes}

        true ->
          {issues, MapSet.put(seen_codes, code)}
      end

    lemma = payload_get(payload, "lemma_text")
    lang = payload_get(payload, "language_code") || "mn"
    script = payload_get(payload, "script_code") || "Mong"
    lemma_key = {lang, script, lemma}

    {issues, next_lemmas} =
      cond do
        not is_binary(lemma) or lemma == "" ->
          {issues, seen_lemmas}

        MapSet.member?(existing_lemmas, lemma_key) ->
          {[issue(:duplicate_lemma, "Lemma already exists: #{lemma}") | issues], seen_lemmas}

        MapSet.member?(seen_lemmas, lemma_key) ->
          {[issue(:duplicate_lemma, "Duplicate lemma in batch: #{lemma}") | issues], seen_lemmas}

        true ->
          {issues, MapSet.put(seen_lemmas, lemma_key)}
      end

    result =
      case issues do
        [] -> :ok
        list -> {:error, Enum.reverse(list)}
      end

    {result, next_codes, next_lemmas}
  end

  defp require_text(issues, payload, key, code) do
    value = payload_get(payload, key)

    if is_binary(value) and String.trim(value) != "" do
      issues
    else
      [issue(code, "Missing #{key}") | issues]
    end
  end

  defp check_pos(issues, payload) do
    code = payload_get(payload, "part_of_speech")

    cond do
      not is_binary(code) or String.trim(code) == "" ->
        [issue(:missing_pos, "Missing part_of_speech") | issues]

      Lexicon.get_part_of_speech_by_code(code) ->
        issues

      code in @builtin_pos ->
        issues

      true ->
        [issue(:unknown_pos, "Unknown part_of_speech: #{code}") | issues]
    end
  end

  defp check_pos_from_set(issues, payload, valid_pos) do
    code = payload_get(payload, "part_of_speech")

    cond do
      not is_binary(code) or String.trim(code) == "" ->
        [issue(:missing_pos, "Missing part_of_speech") | issues]

      MapSet.member?(valid_pos, code) ->
        issues

      true ->
        [issue(:unknown_pos, "Unknown part_of_speech: #{code}") | issues]
    end
  end

  defp check_unicode(issues, payload) do
    Enum.reduce(["lemma_text", "definition_text"], issues, fn key, acc ->
      case payload_get(payload, key) do
        text when is_binary(text) ->
          case MongolianText.validate_text(text) do
            :ok ->
              if String.contains?(text, <<0>>) do
                [issue(:invalid_control, "#{key} contains NUL") | acc]
              else
                acc
              end

            {:error, reason} ->
              [issue(:invalid_text, "#{key}: #{reason}") | acc]
          end

        _ ->
          acc
      end
    end)
  end

  defp check_source_license(issues, nil),
    do: [issue(:missing_source, "Import batch missing source") | issues]

  defp check_source_license(issues, source_id) do
    case Sources.get_source(source_id) do
      nil ->
        [issue(:missing_source, "Source not found") | issues]

      source ->
        if LexiconSource.publishable?(source) do
          issues
        else
          [issue(:invalid_source_license, "Source license is not clear/publishable") | issues]
        end
    end
  end

  defp check_duplicate_entry_code(issues, payload) do
    code = payload_get(payload, "entry_code")

    if is_binary(code) and code != "" and Repo.get_by(Entry, entry_code: code) do
      [issue(:duplicate_entry_code, "entry_code already exists: #{code}") | issues]
    else
      issues
    end
  end

  defp check_duplicate_lemma(issues, payload) do
    lemma = payload_get(payload, "lemma_text")
    lang = payload_get(payload, "language_code") || "mn"
    script = payload_get(payload, "script_code") || "Mong"

    if is_binary(lemma) and lemma != "" do
      existing =
        from(l in Lemma,
          join: e in Entry,
          on: e.id == l.entry_id,
          where:
            is_nil(e.deleted_at) and l.lemma_text == ^lemma and l.language_code == ^lang and
              l.script_code == ^script,
          select: l.id,
          limit: 1
        )
        |> Repo.one()

      if existing do
        [issue(:duplicate_lemma, "Lemma already exists: #{lemma}") | issues]
      else
        issues
      end
    else
      issues
    end
  end

  defp payload_get(payload, key) do
    Map.get(payload, key) || Map.get(payload, String.to_atom(key))
  end

  defp issue(code, message), do: %{code: code, message: message}
end
