defmodule Mdictionary.Lookup do
  @moduledoc """
  Unified dictionary lookup facade for inline text-selection lookup (`mgl-dict-lookup`).

  Coordinates exact/normalized/written-form/morphology matching via `Mdictionary.Search`
  and batch-hydrates published definitions, approved examples, and approved pronunciations
  without N+1 queries.
  """

  import Ecto.Query

  alias Mdictionary.Lexicon.{Definition, Example, Lemma, Pronunciation}
  alias Mdictionary.{MongolianText, Repo, Search}

  @default_limit 5
  @max_limit 20
  @max_query_length 80
  @default_max_definitions 3
  @max_definitions_cap 10
  @default_max_examples 2
  @max_examples_cap 5

  # Strip leading/trailing whitespace, punctuation, and symbols while preserving
  # internal Mongolian format controls (FVS, MVS, NNBSP, ZWJ, ZWNJ).
  @edge_noise_regex ~r/^[\s\p{P}\p{S}]+|[\s\p{P}\p{S}]+$/u

  @script_aliases %{
    "auto" => :auto,
    "mong" => "Mong",
    "traditional" => "Mong",
    "cyrl" => "Cyrl",
    "cyrillic" => "Cyrl",
    "latn" => "Latn",
    "latin" => "Latn"
  }

  @doc """
  Looks up a selected word or short phrase against published lexicon entries.

  Options:
    * `:limit` - maximum candidate entries to return (default `5`, max `20`)
    * `:script` - `"auto"` (default), `"Mong"`/`"traditional"`, `"Cyrl"`/`"cyrillic"`, `"Latn"`/`"latin"`
    * `:include_examples` - whether to hydrate approved examples (default `true`)
    * `:max_definitions` - max senses per entry (default `3`, max `10`)
    * `:max_examples` - max examples per entry (default `2`, max `5`)
  """
  def lookup(query_text, opts \\ [])

  def lookup(query_text, opts) when is_binary(query_text) do
    raw_script = Keyword.get(opts, :script, "auto")

    with {:ok, script_filter} <- normalize_script(raw_script),
         {:ok, original, cleaned} <- sanitize_and_validate(query_text) do
      limit = opts |> Keyword.get(:limit, @default_limit) |> clamp(1, @max_limit)
      include_examples? = Keyword.get(opts, :include_examples, true) == true

      max_definitions =
        opts
        |> Keyword.get(:max_definitions, @default_max_definitions)
        |> clamp(1, @max_definitions_cap)

      max_examples =
        opts |> Keyword.get(:max_examples, @default_max_examples) |> clamp(0, @max_examples_cap)

      normalized = MongolianText.normalize_unicode(cleaned)
      detected_script = detect_script(cleaned)

      # Fetch extra candidates when filtering by script so we still fill up to `limit`.
      fetch_limit = if script_filter == :auto, do: limit + 1, else: min(limit * 3 + 1, 60)

      with {:ok, %{data: raw_hits}} <-
             Search.search(cleaned,
               match: "exact",
               limit: fetch_limit,
               include_definitions: false
             ) do
        filtered_hits = filter_hits_by_script(raw_hits, script_filter)
        has_more = length(filtered_hits) > limit
        page_hits = Enum.take(filtered_hits, limit)

        results =
          hydrate_hits(
            page_hits,
            cleaned,
            include_examples?,
            max_definitions,
            max_examples
          )

        {status, top_match_type} = classify_results(results)

        {:ok,
         %{
           query: %{
             original: original,
             cleaned: cleaned,
             normalized: normalized,
             script: detected_script
           },
           status: status,
           match_type: top_match_type,
           results: Enum.map(results, &Map.delete(&1, :_rank)),
           meta: %{
             total: length(results),
             has_more: has_more
           }
         }}
      end
    end
  end

  def lookup(_, _), do: {:error, :invalid_type}

  ## Input sanitization & script helpers

  defp sanitize_and_validate(query_text) do
    original = String.trim(query_text)
    cleaned = Regex.replace(@edge_noise_regex, original, "")

    with :ok <- MongolianText.validate_text(cleaned) do
      if String.length(cleaned) > @max_query_length do
        {:error, :too_long}
      else
        {:ok, original, cleaned}
      end
    end
  end

  defp normalize_script(nil), do: {:ok, :auto}
  defp normalize_script(""), do: {:ok, :auto}

  defp normalize_script(value) when is_binary(value) do
    case Map.fetch(@script_aliases, value |> String.trim() |> String.downcase()) do
      {:ok, resolved} -> {:ok, resolved}
      :error -> {:error, :invalid_script}
    end
  end

  defp normalize_script(_), do: {:error, :invalid_script}

  defp filter_hits_by_script(hits, :auto), do: hits

  defp filter_hits_by_script(hits, script_code) do
    Enum.filter(hits, &(&1.script == script_code))
  end

  defp detect_script(text) do
    cps = String.to_charlist(text)
    has_mong? = Enum.any?(cps, &(&1 in 0x1820..0x1878 or &1 in 0x1880..0x18AA))
    has_cyrl? = Enum.any?(cps, &(&1 in 0x0400..0x04FF or &1 in 0x0500..0x052F))
    has_latn? = Enum.any?(cps, &((&1 >= ?A and &1 <= ?Z) or (&1 >= ?a and &1 <= ?z)))

    case Enum.filter(
           [{"Mong", has_mong?}, {"Cyrl", has_cyrl?}, {"Latn", has_latn?}],
           &elem(&1, 1)
         ) do
      [{script, true}] -> script
      [] -> "unknown"
      _multiple -> "mixed"
    end
  end

  ## Batch hydration (constant query count, zero N+1)

  defp hydrate_hits([], _cleaned, _include_examples?, _max_defs, _max_examples), do: []

  defp hydrate_hits(hits, cleaned, include_examples?, max_defs, max_examples) do
    entry_ids = Enum.map(hits, & &1.id)
    defs_by_entry = fetch_published_definitions(entry_ids, max_defs)
    prons_by_entry = fetch_approved_pronunciations(entry_ids)

    examples_by_entry =
      if include_examples? and max_examples > 0 do
        fetch_approved_examples(entry_ids, max_examples)
      else
        %{}
      end

    morph_by_entry =
      if Enum.any?(hits, &(&1.match_type == "morphology")) do
        fetch_morphology_metadata(cleaned)
      else
        %{}
      end

    Enum.map(hits, fn hit ->
      {match_type, rank, default_confidence} = map_match_type(hit.match_type)
      morph_info = Map.get(morph_by_entry, hit.id)
      defs = Map.get(defs_by_entry, hit.id, [])
      primary_def = List.first(defs)

      %{
        _rank: rank,
        entry_id: hit.id,
        headword: hit.lemma,
        script: hit.script,
        verified: hit.verified,
        part_of_speech: primary_def && primary_def.part_of_speech,
        part_of_speech_detail: primary_def && primary_def.part_of_speech_detail,
        definitions: defs,
        examples: Map.get(examples_by_entry, hit.id, []),
        pronunciations: Map.get(prons_by_entry, hit.id, []),
        match: %{
          type: match_type,
          matched_form: hit.matched_form,
          confidence: (morph_info && morph_info.confidence) || default_confidence,
          grammatical_tag: morph_info && morph_info.grammatical_tag,
          grammatical_tag_label_mn: morph_info && morph_info.grammatical_tag_label_mn
        }
      }
    end)
  end

  defp fetch_published_definitions(entry_ids, max_defs) do
    from(d in Definition,
      where: d.entry_id in ^entry_ids and d.status == "published",
      order_by: [asc: d.entry_id, asc: d.sense_number, asc: d.id],
      preload: [:part_of_speech]
    )
    |> Repo.all()
    |> Enum.group_by(& &1.entry_id)
    |> Map.new(fn {entry_id, defs} ->
      serialized =
        defs
        |> Enum.take(max_defs)
        |> Enum.map(fn d ->
          %{
            id: d.id,
            sense_number: d.sense_number,
            text: d.definition_text,
            language_code: d.definition_language_code,
            part_of_speech: d.part_of_speech && d.part_of_speech.code,
            part_of_speech_detail: tag_detail(d.part_of_speech),
            usage_note: d.usage_note
          }
        end)

      {entry_id, serialized}
    end)
  end

  defp fetch_approved_examples(entry_ids, max_examples) do
    from(ex in Example,
      where: ex.entry_id in ^entry_ids and ex.review_status == "approved",
      order_by: [asc: ex.entry_id, asc: ex.inserted_at, asc: ex.id]
    )
    |> Repo.all()
    |> Enum.group_by(& &1.entry_id)
    |> Map.new(fn {entry_id, examples} ->
      serialized =
        examples
        |> Enum.take(max_examples)
        |> Enum.map(fn ex ->
          %{
            id: ex.id,
            sentence: ex.sentence_text,
            translation: ex.translation_text,
            definition_id: ex.definition_id
          }
        end)

      {entry_id, serialized}
    end)
  end

  defp fetch_approved_pronunciations(entry_ids) do
    from(p in Pronunciation,
      join: l in Lemma,
      on: l.id == p.lemma_id,
      where: l.entry_id in ^entry_ids and p.review_status == "approved",
      order_by: [desc: l.is_primary, asc: p.inserted_at, asc: p.id],
      select: {l.entry_id, p}
    )
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), fn {_entry_id, p} ->
      %{
        id: p.id,
        notation: p.notation,
        ipa: p.ipa,
        audio_url: p.audio_url,
        notes: p.notes
      }
    end)
  end

  defp fetch_morphology_metadata(cleaned) do
    case Search.morphology_lookup(cleaned, limit: 50) do
      {:ok, %{data: candidates}} ->
        # Candidates are already ordered by confidence desc; keep the top candidate per entry.
        Enum.reduce(candidates, %{}, fn cand, acc ->
          Map.put_new(acc, cand.entry_id, cand)
        end)

      _ ->
        %{}
    end
  end

  ## Ranking & status classification

  defp map_match_type("exact"), do: {"exact", 1, 1.0}
  defp map_match_type("nfc"), do: {"normalized", 2, 1.0}
  defp map_match_type("search_key"), do: {"normalized", 2, 1.0}
  defp map_match_type("variant"), do: {"written_form", 3, 0.95}
  defp map_match_type("morphology"), do: {"morphology", 4, nil}
  defp map_match_type(_), do: {"normalized", 2, 1.0}

  defp classify_results([]), do: {"not_found", nil}
  defp classify_results([single]), do: {"matched", single.match.type}

  defp classify_results([first, second | _]) do
    # A single exact/normalized headword outranking secondary variant/morphology hits
    # is treated as a primary match; homographs or multi-morphology hits are ambiguous.
    if first._rank <= 2 and second._rank > 2 do
      {"matched", first.match.type}
    else
      {"ambiguous", first.match.type}
    end
  end

  defp tag_detail(nil), do: nil

  defp tag_detail(%{code: code, label_mn: label_mn, label_en: label_en}) do
    %{code: code, label_mn: label_mn, label_en: label_en}
  end

  defp clamp(n, min_val, max_val) when is_integer(n), do: n |> max(min_val) |> min(max_val)
  defp clamp(_, min_val, _max_val), do: min_val
end
