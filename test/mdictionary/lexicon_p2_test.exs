defmodule Mdictionary.LexiconP2Test do
  use Mdictionary.DataCase, async: true

  import Ecto.Query, only: [from: 2]

  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.ReviewTask
  alias Mdictionary.Repo
  alias Mdictionary.Sources
  alias Mdictionary.Workers.IndexEntry

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "P2 Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, other_source} =
      Sources.create_source(%{
        name: "P2 Other Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, a} =
      Lexicon.create_entry(%{
        entry_code: "p2-a",
        lemma_text: "ᠠ",
        definition_text: "first sense",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{a: a, source: source, other_source: other_source}
  end

  defp publish(entry_id) do
    entry = Lexicon.get_entry!(entry_id)
    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)
    published
  end

  defp pending_review_tasks(entry_id) do
    Repo.aggregate(
      from(t in ReviewTask, where: t.entry_id == ^entry_id and t.status == "pending"),
      :count
    )
  end

  describe "add_definition/2" do
    test "assigns the next sense number and creates a draft sense", %{
      a: a,
      source: source
    } do
      assert {:ok, d} =
               Lexicon.add_definition(a.id, %{
                 "definition_text" => "second sense",
                 "part_of_speech" => "verb",
                 "source_id" => source.id,
                 "usage_note" => "rare"
               })

      assert d.sense_number == 2
      assert d.status == "draft"
      assert d.source_id == source.id
      assert d.usage_note == "rare"

      senses = Lexicon.get_entry!(a.id).definitions |> Enum.sort_by(& &1.sense_number)
      assert Enum.map(senses, & &1.sense_number) == [1, 2]
      assert Enum.find(senses, &(&1.sense_number == 2)).part_of_speech.code == "verb"
    end

    test "returns a published entry to review and records a revision", %{a: a} do
      publish(a.id)

      assert {:ok, _} = Lexicon.add_definition(a.id, %{"definition_text" => "extra"})

      assert Lexicon.get_entry!(a.id).status == "pending_review"
      assert pending_review_tasks(a.id) == 1
      assert Lexicon.get_published_entry(a.id) == nil
      assert_enqueued(worker: IndexEntry, args: %{"entry_id" => a.id})

      assert Enum.any?(Lexicon.list_revisions(a.id), &(&1.change_summary == "edit_published"))
    end

    test "returns not_found for an unknown entry" do
      assert {:error, :not_found} =
               Lexicon.add_definition(Ecto.UUID.generate(), %{"definition_text" => "x"})
    end
  end

  describe "senses after approval" do
    test "all senses are published in sense order", %{a: a} do
      {:ok, _} = Lexicon.add_definition(a.id, %{"definition_text" => "second"})
      publish(a.id)

      pub = Lexicon.get_published_entry(a.id)
      assert Enum.map(pub.definitions, & &1.sense_number) == [1, 2]
      assert Enum.all?(pub.definitions, &(&1.status == "published"))
    end

    test "a sense added after publication is hidden until the entry is approved again", %{a: a} do
      publish(a.id)
      {:ok, _} = Lexicon.add_definition(a.id, %{"definition_text" => "third"})

      entry = Lexicon.get_entry!(a.id)
      {:ok, _} = Lexicon.approve_entry(entry)

      pub = Lexicon.get_published_entry(a.id)
      assert Enum.map(pub.definitions, & &1.sense_number) == [1, 2]
    end
  end

  describe "update_definition/2" do
    test "updates text, part of speech, source and usage note of one sense", %{
      a: a,
      other_source: other
    } do
      [d] = Lexicon.get_entry!(a.id).definitions

      assert {:ok, _} =
               Lexicon.update_definition(d.id, %{
                 "definition_text" => "changed",
                 "part_of_speech" => "verb",
                 "source_id" => other.id,
                 "usage_note" => ""
               })

      [updated] = Lexicon.get_entry!(a.id).definitions
      assert updated.definition_text == "changed"
      assert updated.part_of_speech.code == "verb"
      assert updated.source_id == other.id
    end

    test "an empty part of speech clears it", %{a: a} do
      [d] = Lexicon.get_entry!(a.id).definitions

      assert {:ok, _} = Lexicon.update_definition(d.id, %{"part_of_speech" => ""})

      [updated] = Lexicon.get_entry!(a.id).definitions
      assert updated.part_of_speech_id == nil
    end

    test "cannot move a sense to another entry", %{a: a} do
      [d] = Lexicon.get_entry!(a.id).definitions

      assert {:ok, updated} =
               Lexicon.update_definition(d.id, %{
                 "entry_id" => Ecto.UUID.generate(),
                 "status" => "published"
               })

      assert updated.entry_id == a.id
      assert updated.status == "draft"
    end

    test "editing a published entry sends it back to review", %{a: a} do
      publish(a.id)
      [d] = Lexicon.get_entry!(a.id).definitions

      assert {:ok, _} = Lexicon.update_definition(d.id, %{"definition_text" => "edited"})

      assert Lexicon.get_entry!(a.id).status == "pending_review"
      assert Lexicon.get_published_entry(a.id) == nil
    end

    test "returns not_found for an unknown or malformed id" do
      assert {:error, :not_found} = Lexicon.update_definition(Ecto.UUID.generate(), %{})
      assert {:error, :not_found} = Lexicon.update_definition("not-a-uuid", %{})
    end
  end

  describe "delete_definition/1" do
    test "removes an extra sense", %{a: a} do
      {:ok, extra} = Lexicon.add_definition(a.id, %{"definition_text" => "extra"})

      assert {:ok, _} = Lexicon.delete_definition(extra.id)
      assert length(Lexicon.get_entry!(a.id).definitions) == 1
    end

    test "refuses to delete the last remaining sense", %{a: a} do
      [d] = Lexicon.get_entry!(a.id).definitions

      assert {:error, :last_definition} = Lexicon.delete_definition(d.id)
      assert length(Lexicon.get_entry!(a.id).definitions) == 1
    end

    test "refuses to delete a sense that examples still point to", %{a: a} do
      {:ok, extra} = Lexicon.add_definition(a.id, %{"definition_text" => "extra"})
      {:ok, _} = Lexicon.add_example(a.id, %{sentence_text: "ᠠ", definition_id: extra.id})

      assert {:error, :in_use} = Lexicon.delete_definition(extra.id)
      assert length(Lexicon.get_entry!(a.id).definitions) == 2
    end

    test "deleting a sense of a published entry sends it back to review", %{a: a} do
      {:ok, extra} = Lexicon.add_definition(a.id, %{"definition_text" => "extra"})
      publish(a.id)

      assert {:ok, _} = Lexicon.delete_definition(extra.id)
      assert Lexicon.get_entry!(a.id).status == "pending_review"
    end
  end

  describe "structured etymology" do
    test "stores origin language and origin text", %{a: a} do
      assert {:ok, et} =
               Lexicon.add_etymology(a.id, %{
                 etymology_text: "borrowed in the 13th century",
                 origin_language_code: "sa",
                 origin_text: "ᠠᠮᠢᠲᠠ"
               })

      assert et.origin_language_code == "sa"
      assert et.origin_text == "ᠠᠮᠢᠲᠠ"
    end
  end
end
