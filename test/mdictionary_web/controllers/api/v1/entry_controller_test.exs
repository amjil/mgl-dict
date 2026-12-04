defmodule MdictionaryWeb.Api.V1.EntryControllerTest do
  use MdictionaryWeb.ConnCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "Entry API Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, a} =
      Lexicon.create_entry(%{
        entry_code: "entry-api-a",
        lemma_text: "ᠠ",
        definition_text: "a",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, a} = Lexicon.submit_for_review(a)
    {:ok, a} = Lexicon.approve_entry(a)

    %{entry: a}
  end

  test "entry detail hides examples that are not approved", %{conn: conn, entry: entry} do
    {:ok, approved} = Lexicon.add_example(entry.id, %{sentence_text: "ᠨᠢᠭᠡ"})
    {:ok, _} = Lexicon.approve_example(approved.id)
    {:ok, _pending} = Lexicon.add_example(entry.id, %{sentence_text: "ᠬᠣᠶᠠᠷ"})

    conn = get(conn, ~p"/api/v1/entries/#{entry.id}")
    assert %{"data" => %{"examples" => examples}} = json_response(conn, 200)
    assert [%{"id" => id}] = examples
    assert id == approved.id
  end

  test "entry detail exposes approved pronunciations and definition source", %{
    conn: conn,
    entry: entry
  } do
    lemma = Lexicon.primary_lemma(entry)
    {:ok, pron} = Lexicon.add_pronunciation(lemma.id, %{notation: "ᠠ", ipa: "ʔɑ"})

    conn1 = get(conn, ~p"/api/v1/entries/#{entry.id}")
    assert %{"data" => %{"lemmas" => [%{"pronunciations" => []}]}} = json_response(conn1, 200)

    {:ok, _} = Lexicon.approve_pronunciation(pron.id)

    conn2 = get(build_conn(), ~p"/api/v1/entries/#{entry.id}")

    assert %{
             "data" => %{
               "lemmas" => [%{"pronunciations" => [%{"id" => id, "ipa" => "ʔɑ"}]}],
               "definitions" => [%{"source_id" => source_id}]
             }
           } = json_response(conn2, 200)

    assert id == pron.id
    assert is_binary(source_id)
  end

  test "entry detail exposes tag labels and structured etymology origin", %{
    conn: conn,
    entry: entry
  } do
    tag = Lexicon.ensure_grammatical_tag!("gen", %{label_en: "genitive"})
    lemma = Lexicon.primary_lemma(entry)

    {:ok, morph} =
      Lexicon.add_morphological_form(lemma.id, %{form_text: "ᠨᠣᠮᠤᠨ", grammatical_tag_id: tag.id})

    {:ok, _} = Lexicon.approve_morphological_form(morph.id)

    {:ok, et} =
      Lexicon.add_etymology(entry.id, %{
        etymology_text: "loan word",
        origin_language_code: "sa",
        origin_text: "ᠨᠠᠮᠠ"
      })

    {:ok, _} = Lexicon.approve_etymology(et.id)

    conn = get(conn, ~p"/api/v1/entries/#{entry.id}")

    assert %{"data" => data} = json_response(conn, 200)

    assert [%{"part_of_speech" => "noun", "part_of_speech_detail" => %{"code" => "noun"}}] =
             data["definitions"]

    assert [%{"morphological_forms" => [form]}] = data["lemmas"]

    assert form["grammatical_tag"] == %{
             "code" => "gen",
             "label_mn" => nil,
             "label_en" => "genitive"
           }

    assert [%{"origin_language_code" => "sa", "origin_text" => "ᠨᠠᠮᠠ"}] = data["etymologies"]
  end

  test "relations endpoint hides relations to unpublished targets", %{conn: conn, entry: entry} do
    {:ok, draft} =
      Lexicon.create_entry(%{
        entry_code: "entry-api-draft-target",
        lemma_text: "ᠪ",
        definition_text: "b",
        part_of_speech: "noun"
      })

    {:ok, rel} =
      Lexicon.add_relation(entry.id, %{target_entry_id: draft.id, relation_type: "synonym"})

    {:ok, _} = Lexicon.approve_relation(rel.id)

    conn = get(conn, ~p"/api/v1/entries/#{entry.id}/relations", type: "synonym")
    assert %{"data" => []} = json_response(conn, 200)
  end
end
