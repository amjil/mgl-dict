defmodule Mdictionary.Batch2HardeningTest do
  use MdictionaryWeb.ConnCase, async: true

  import Ecto.Query
  import Mdictionary.DataCase, only: [errors_on: 1]

  alias Mdictionary.Audit
  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.{Entry, Lemma, SearchDocument}
  alias Mdictionary.Repo
  alias Mdictionary.Search
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Batch2 Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "b2-mori",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)
    {:ok, _} = Indexer.index_entry(published.id)

    %{source: source, entry: published, lemma: Lexicon.primary_lemma(published)}
  end

  describe "WrittenForm review boundary (2.2)" do
    test "add_written_form forces pending and hides from get_published_entry until approved", %{
      entry: entry,
      lemma: lemma
    } do
      {:ok, wf} =
        Lexicon.add_written_form(lemma.id, %{
          form_text: "ᠮᠣᠷᠢᠨ",
          form_type: "variant",
          review_status: "approved"
        })

      assert wf.review_status == "pending"
      assert [%{written_forms: []}] = Lexicon.get_published_entry(entry.id).lemmas

      actor_id = Ecto.UUID.generate()

      assert {:ok, approved} =
               Lexicon.approve_written_form(wf.id,
                 entry_id: entry.id,
                 actor_id: actor_id,
                 comment: "verified spelling"
               )

      assert approved.review_status == "approved"
      assert [%{written_forms: [%{id: wf_id}]}] = Lexicon.get_published_entry(entry.id).lemmas
      assert wf_id == wf.id

      # Double approval is rejected with :invalid_status
      assert {:error, :invalid_status} = Lexicon.approve_written_form(wf.id, entry_id: entry.id)

      # Audit log recorded atomically with actor_id and comment
      logs = Audit.list_for_resource("written_form", wf.id)

      assert Enum.any?(
               logs,
               &(&1.action == "written_form.approved" and &1.actor_id == actor_id and
                   &1.metadata["comment"] == "verified spelling")
             )
    end
  end

  describe "One primary lemma per (entry, language, script) (2.1)" do
    test "rejects duplicate primary lemma for same script, allows different script or secondary",
         %{entry: entry} do
      assert {:error, cs} =
               %Lemma{}
               |> Lemma.changeset(%{
                 entry_id: entry.id,
                 language_code: "mn",
                 script_code: "Mong",
                 lemma_text: "ᠮᠣᠷᠢᠨ",
                 is_primary: true
               })
               |> Repo.insert()

      assert errors_on(cs)[:is_primary]

      # Secondary lemma in same script is allowed
      assert {:ok, _} =
               %Lemma{}
               |> Lemma.changeset(%{
                 entry_id: entry.id,
                 language_code: "mn",
                 script_code: "Mong",
                 lemma_text: "ᠮᠣᠷᠢᠨ",
                 is_primary: false
               })
               |> Repo.insert()

      # Primary lemma in a different script (Cyrl) is allowed
      assert {:ok, _} =
               %Lemma{}
               |> Lemma.changeset(%{
                 entry_id: entry.id,
                 language_code: "mn",
                 script_code: "Cyrl",
                 lemma_text: "морь",
                 is_primary: true
               })
               |> Repo.insert()
    end
  end

  describe "Child approval audit logs and state guard (3.2)" do
    test "records audit log with actor_id and prevents double approval", %{
      entry: entry,
      lemma: lemma
    } do
      actor_id = Ecto.UUID.generate()
      {:ok, ex} = Lexicon.add_example(entry.id, %{sentence_text: "ᠮᠣᠷᠢ ᠭᠦᠶᠦᠨ᠎ᠡ"})
      {:ok, pron} = Lexicon.add_pronunciation(lemma.id, %{ipa: "mɔrʲ"})

      assert {:ok, _} = Lexicon.approve_example(ex.id, entry_id: entry.id, actor_id: actor_id)
      assert {:error, :invalid_status} = Lexicon.approve_example(ex.id, entry_id: entry.id)

      assert {:ok, _} =
               Lexicon.approve_pronunciation(pron.id, entry_id: entry.id, actor_id: actor_id)

      assert {:error, :invalid_status} =
               Lexicon.approve_pronunciation(pron.id, entry_id: entry.id)

      assert Enum.any?(
               Audit.list_for_resource("example", ex.id),
               &(&1.action == "example.approved" and &1.actor_id == actor_id)
             )

      assert Enum.any?(
               Audit.list_for_resource("pronunciation", pron.id),
               &(&1.action == "pronunciation.approved" and &1.actor_id == actor_id)
             )
    end
  end

  describe "Search defensive publish check and morphology limit (1.1, 1.3, 1.4)" do
    test "never returns stale search_documents if underlying entry is unpublished or soft-deleted",
         %{entry: entry} do
      # Simulate stale search_documents left behind after an out-of-band status change
      from(e in Entry, where: e.id == ^entry.id)
      |> Repo.update_all(set: [status: "draft"])

      assert Repo.aggregate(from(sd in SearchDocument, where: sd.entry_id == ^entry.id), :count) >
               0

      {:ok, %{data: exact_hits}} = Search.search("ᠮᠣᠷᠢ", match: "exact")
      refute Enum.any?(exact_hits, &(&1.id == entry.id))

      {:ok, %{data: prefix_hits}} = Search.search("ᠮᠣ", match: "prefix")
      refute Enum.any?(prefix_hits, &(&1.id == entry.id))
    end

    test "morphology_lookup enforces limit and reports meta.has_more via context and API", %{
      conn: conn,
      lemma: lemma
    } do
      for conf <- ["0.900", "0.700"] do
        {:ok, m} =
          Lexicon.add_morphological_form(lemma.id, %{
            form_text: "ᠮᠣᠷᠢᠳ",
            confidence: conf
          })

        {:ok, _} = Lexicon.approve_morphological_form(m.id)
      end

      {:ok, %{data: [top], meta: %{has_more: true}}} =
        Search.morphology_lookup("ᠮᠣᠷᠢᠳ", limit: 1)

      assert top.confidence == 0.9

      resp = get(conn, ~p"/api/v1/morphology/lookup", form: "ᠮᠣᠷᠢᠳ", limit: 1)

      assert %{
               "data" => [%{"matched_form" => "ᠮᠣᠷᠢᠳ"}],
               "meta" => %{"has_more" => true}
             } = json_response(resp, 200)
    end
  end
end
