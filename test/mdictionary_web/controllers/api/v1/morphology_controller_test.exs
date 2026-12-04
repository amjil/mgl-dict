defmodule MdictionaryWeb.Api.V1.MorphologyControllerTest do
  use MdictionaryWeb.ConnCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun")
    tag = Lexicon.ensure_grammatical_tag!("gen", %{label_en: "genitive"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Morph API Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "morph-api-1",
        lemma_text: "ᠨᠣᠮ",
        definition_text: "book",
        part_of_speech: "noun",
        source_id: source.id
      })

    lemma = Lexicon.primary_lemma(entry)

    {:ok, morph} =
      Lexicon.add_morphological_form(lemma.id, %{
        form_text: "ᠨᠣᠮᠤᠨ",
        grammatical_tag_id: tag.id
      })

    {:ok, _} = Lexicon.approve_morphological_form(morph.id)
    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)

    %{entry: published}
  end

  test "GET /api/v1/morphology/lookup", %{conn: conn, entry: entry} do
    conn = get(conn, ~p"/api/v1/morphology/lookup", form: "ᠨᠣᠮᠤᠨ")
    assert %{"data" => [hit | _]} = json_response(conn, 200)
    assert hit["entry_id"] == entry.id
    assert hit["matched_form"] == "ᠨᠣᠮᠤᠨ"
    assert hit["grammatical_tag"] == "gen"
  end
end
