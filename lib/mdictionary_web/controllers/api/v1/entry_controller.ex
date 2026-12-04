defmodule MdictionaryWeb.Api.V1.EntryController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.LexicalRelation

  def show(conn, %{"id" => id}) do
    case Lexicon.get_published_entry(id) do
      nil -> {:error, :not_found}
      entry -> json(conn, %{data: serialize_entry(entry)})
    end
  end

  def relations(conn, %{"id" => id} = params) do
    case Lexicon.get_published_entry(id) do
      nil ->
        {:error, :not_found}

      _entry ->
        type = Map.get(params, "type")

        if type && type not in LexicalRelation.relation_types() do
          conn
          |> put_status(:bad_request)
          |> json(%{
            error: %{
              code: "invalid_relation_type",
              message: "Unknown relation type",
              details: %{type: type}
            }
          })
        else
          relations = Lexicon.public_relations_for(id, type)
          json(conn, %{data: Enum.map(relations, &serialize_relation(&1, id))})
        end
    end
  end

  defp serialize_entry(entry) do
    primary_lemma = Enum.find(entry.lemmas, & &1.is_primary) || List.first(entry.lemmas)

    %{
      id: entry.id,
      entry_code: entry.entry_code,
      status: entry.status,
      verified: entry.is_verified,
      published_at: entry.published_at,
      lemmas:
        Enum.map(entry.lemmas, fn l ->
          %{
            id: l.id,
            text: l.lemma_text,
            language_code: l.language_code,
            script_code: l.script_code,
            is_primary: l.is_primary,
            written_forms:
              Enum.map(l.written_forms || [], fn w ->
                %{id: w.id, text: w.form_text, form_type: w.form_type}
              end),
            morphological_forms:
              Enum.map(l.morphological_forms || [], fn m ->
                %{
                  id: m.id,
                  text: m.form_text,
                  review_status: m.review_status,
                  grammatical_tag: tag_detail(m.grammatical_tag)
                }
              end),
            pronunciations:
              Enum.map(l.pronunciations || [], fn p ->
                %{
                  id: p.id,
                  notation: p.notation,
                  ipa: p.ipa,
                  audio_url: p.audio_url,
                  notes: p.notes
                }
              end)
          }
        end),
      lemma: primary_lemma && primary_lemma.lemma_text,
      script: primary_lemma && primary_lemma.script_code,
      definitions:
        Enum.map(entry.definitions, fn d ->
          %{
            id: d.id,
            text: d.definition_text,
            language_code: d.definition_language_code,
            sense_number: d.sense_number,
            part_of_speech: d.part_of_speech && d.part_of_speech.code,
            part_of_speech_detail: tag_detail(d.part_of_speech),
            usage_note: d.usage_note,
            source_id: d.source_id
          }
        end),
      examples:
        Enum.map(entry.examples || [], fn ex ->
          %{
            id: ex.id,
            sentence: ex.sentence_text,
            translation: ex.translation_text,
            definition_id: ex.definition_id
          }
        end),
      etymologies:
        Enum.map(entry.etymologies || [], fn et ->
          %{
            id: et.id,
            text: et.etymology_text,
            origin_language_code: et.origin_language_code,
            origin_text: et.origin_text,
            source_id: et.source_id
          }
        end),
      sources:
        Enum.map(entry.entry_sources || [], fn es ->
          %{
            id: es.source_id,
            name: es.source && es.source.name,
            license_code: es.source && es.source.license_code,
            attribution_required: es.source && es.source.attribution_required
          }
        end)
    }
  end

  # Works for PartOfSpeech and GrammaticalTag, which share the same label fields.
  defp tag_detail(nil), do: nil

  defp tag_detail(%{code: code, label_mn: label_mn, label_en: label_en}) do
    %{code: code, label_mn: label_mn, label_en: label_en}
  end

  defp serialize_relation(relation, entry_id) do
    target =
      if relation.source_entry_id == entry_id do
        relation.target_entry
      else
        relation.source_entry
      end

    %{
      id: relation.id,
      relation_type: relation.relation_type,
      is_symmetric: relation.is_symmetric,
      target_entry_id: target && target.id,
      target_entry_code: target && target.entry_code
    }
  end
end
