defmodule Mdictionary.LexiconP1Test do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "P1 Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, other_source} =
      Sources.create_source(%{
        name: "P1 Other Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, a} =
      Lexicon.create_entry(%{
        entry_code: "p1-a",
        lemma_text: "ᠠ",
        definition_text: "a",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, b} =
      Lexicon.create_entry(%{
        entry_code: "p1-b",
        lemma_text: "ᠪ",
        definition_text: "b",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{a: a, b: b, source: source, other_source: other_source}
  end

  defp publish(entry_id) do
    entry = Lexicon.get_entry!(entry_id)
    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)
    published
  end

  describe "pronunciations" do
    test "requires at least one of notation, ipa or audio_url", %{a: a} do
      lemma = Lexicon.primary_lemma(a)

      assert {:error, changeset} = Lexicon.add_pronunciation(lemma.id, %{notes: "only a note"})
      assert changeset.errors[:notation]

      assert {:ok, _} = Lexicon.add_pronunciation(lemma.id, %{ipa: "ʔɑ"})
    end

    test "is hidden from public until reviewed, then approved by entry publication", %{a: a} do
      lemma = Lexicon.primary_lemma(a)
      {:ok, pron} = Lexicon.add_pronunciation(lemma.id, %{notation: "a", ipa: "ʔɑ"})
      assert pron.review_status == "pending"

      publish(a.id)

      entry = Lexicon.get_published_entry(a.id)
      assert [%{pronunciations: [%{id: id, review_status: "approved"}]}] = entry.lemmas
      assert id == pron.id
    end

    test "pronunciation added after publication stays hidden until approved", %{a: a} do
      publish(a.id)
      lemma = Lexicon.primary_lemma(Lexicon.get_published_entry(a.id))

      {:ok, pron} = Lexicon.add_pronunciation(lemma.id, %{audio_url: "https://example.com/a.mp3"})
      assert [%{pronunciations: []}] = Lexicon.get_published_entry(a.id).lemmas

      {:ok, _} = Lexicon.approve_pronunciation(pron.id)
      assert [%{pronunciations: [%{id: id}]}] = Lexicon.get_published_entry(a.id).lemmas
      assert id == pron.id
    end

    test "delete_pronunciation removes the record", %{a: a} do
      lemma = Lexicon.primary_lemma(a)
      {:ok, pron} = Lexicon.add_pronunciation(lemma.id, %{ipa: "ʔɑ"})

      assert {:ok, _} = Lexicon.delete_pronunciation(pron.id)
      assert {:error, :not_found} = Lexicon.delete_pronunciation(pron.id)
    end
  end

  describe "example to definition link" do
    test "accepts a definition belonging to the same entry", %{a: a} do
      [definition] = Lexicon.get_entry!(a.id).definitions

      assert {:ok, ex} =
               Lexicon.add_example(a.id, %{
                 sentence_text: "ᠠ ᠵᠢᠰᠢᠶ᠎ᠡ",
                 definition_id: definition.id
               })

      assert ex.definition_id == definition.id
    end

    test "rejects a definition that belongs to another entry", %{a: a, b: b} do
      [other_definition] = Lexicon.get_entry!(b.id).definitions

      assert {:error, :invalid_definition} =
               Lexicon.add_example(a.id, %{
                 sentence_text: "ᠠ",
                 definition_id: other_definition.id
               })
    end

    test "rejects a malformed definition id", %{a: a} do
      assert {:error, :invalid_definition} =
               Lexicon.add_example(a.id, %{sentence_text: "ᠠ", definition_id: "not-a-uuid"})
    end

    test "blank definition id is treated as no link", %{a: a} do
      assert {:ok, ex} =
               Lexicon.add_example(a.id, %{sentence_text: "ᠠ", definition_id: ""})

      assert ex.definition_id == nil
    end
  end

  describe "definition source" do
    test "create_entry records the entry source on the primary definition", %{
      a: a,
      source: source
    } do
      [definition] = Lexicon.get_entry!(a.id).definitions
      assert definition.source_id == source.id
    end

    test "update_entry changes the primary definition source", %{a: a, other_source: other} do
      entry = Lexicon.get_entry!(a.id)
      {:ok, _} = Lexicon.update_entry(entry, %{source_id: other.id})

      [definition] = Lexicon.get_entry!(a.id).definitions
      assert definition.source_id == other.id
    end

    test "update_entry without a source keeps the existing definition source", %{
      a: a,
      source: source
    } do
      entry = Lexicon.get_entry!(a.id)
      {:ok, _} = Lexicon.update_entry(entry, %{definition_text: "a2"})

      [definition] = Lexicon.get_entry!(a.id).definitions
      assert definition.definition_text == "a2"
      assert definition.source_id == source.id
    end
  end
end
