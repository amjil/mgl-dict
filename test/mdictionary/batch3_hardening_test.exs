defmodule Mdictionary.Batch3HardeningTest do
  use MdictionaryWeb.ConnCase, async: true

  import Ecto.Query
  import Phoenix.LiveViewTest
  import Mdictionary.DataCase, only: [errors_on: 1]

  alias Mdictionary.Audit
  alias Mdictionary.Imports
  alias Mdictionary.Imports.ImportBatch
  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.{EntryRevision, Lemma}
  alias Mdictionary.Repo
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources
  alias Mdictionary.Workers.CleanupImportFiles

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Batch3 Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    %{source: source}
  end

  describe "Search SQL cursor pagination (1.2)" do
    test "paginates across exact, prefix, and definition ranks without duplicates or gaps", %{
      conn: conn,
      source: source
    } do
      entries =
        for {code, lemma, def_text} <- [
              {"b3-1", "ᠮᠣᠷᠢ", "horse"},
              {"b3-2", "ᠮᠣᠷᠢᠨ", "equine"},
              {"b3-3", "ᠮᠣᠷᠢᠴᠢ", "horseman"},
              {"b3-4", "ᠮᠣᠷᠢᠯᠠᠬᠤ", "to ride"},
              {"b3-5", "ᠠᠳᠤᠭᠤ", "ᠮᠣᠷᠢ ᠰᠦᠷᠦᠭ"}
            ] do
          {:ok, e} =
            Lexicon.create_entry(%{
              entry_code: code,
              lemma_text: lemma,
              definition_text: def_text,
              part_of_speech: "noun",
              source_id: source.id
            })

          {:ok, e} = Lexicon.submit_for_review(e)
          {:ok, e} = Lexicon.approve_entry(e)
          {:ok, _} = Indexer.index_entry(e.id)
          e
        end

      # Walk pages of size 2 via API cursor
      p1 = json_response(get(conn, ~p"/api/v1/search", q: "ᠮᠣᠷᠢ", limit: 2), 200)
      assert length(p1["data"]) == 2
      assert p1["meta"]["has_more"] == true
      assert is_binary(p1["meta"]["next_cursor"])

      p2 =
        json_response(
          get(build_conn(), ~p"/api/v1/search",
            q: "ᠮᠣᠷᠢ",
            limit: 2,
            cursor: p1["meta"]["next_cursor"]
          ),
          200
        )

      assert length(p2["data"]) == 2
      assert p2["meta"]["has_more"] == true
      assert is_binary(p2["meta"]["next_cursor"])

      p3 =
        json_response(
          get(build_conn(), ~p"/api/v1/search",
            q: "ᠮᠣᠷᠢ",
            limit: 2,
            cursor: p2["meta"]["next_cursor"]
          ),
          200
        )

      assert length(p3["data"]) == 1
      assert p3["meta"]["has_more"] == false
      assert p3["meta"]["next_cursor"] == nil

      collected_ids =
        (p1["data"] ++ p2["data"] ++ p3["data"])
        |> Enum.map(& &1["id"])

      assert length(collected_ids) == 5
      assert Enum.uniq(collected_ids) == collected_ids
      assert MapSet.new(collected_ids) == MapSet.new(Enum.map(entries, & &1.id))

      # Exact match ranks first; definition match ranks last
      assert hd(p1["data"])["match_type"] == "exact"
      assert hd(p3["data"])["match_type"] == "definition"

      # Malformed cursor returns 400 invalid_cursor
      bad = get(build_conn(), ~p"/api/v1/search", q: "ᠮᠣᠷᠢ", cursor: "not-a-valid-cursor")
      assert %{"error" => %{"code" => "invalid_cursor"}} = json_response(bad, 400)
    end
  end

  describe "Structured EntryRevision snapshot & backward-compatible UI (2.3)" do
    test "captures full v2 snapshot and revisions tab renders both v1 and v2 snapshots", %{
      conn: conn,
      source: source
    } do
      {:ok, entry} =
        Lexicon.create_entry(%{
          entry_code: "b3-rev-1",
          lemma_text: "ᠨᠣᠮ",
          definition_text: "ᠨᠣᠮ ᠪᠢᠴᠢᠭ",
          part_of_speech: "noun",
          source_id: source.id
        })

      lemma = Lexicon.primary_lemma(entry)
      {:ok, _} = Lexicon.add_written_form(lemma.id, %{form_text: "ᠨᠣᠮ ᠤᠨ", form_type: "variant"})
      {:ok, _} = Lexicon.add_pronunciation(lemma.id, %{ipa: "nɔm"})
      {:ok, _} = Lexicon.add_example(entry.id, %{sentence_text: "ᠨᠣᠮ ᠤᠩᠰᠢᠬᠤ"})
      {:ok, _} = Lexicon.add_etymology(entry.id, %{etymology_text: "ᠰᠠᠩᠰᠺᠷᠢᠲ ᠭᠠᠷᠠᠯᠲᠠᠢ"})

      {:ok, entry} = Lexicon.submit_for_review(entry)
      [latest | _] = Lexicon.list_revisions(entry.id)

      assert latest.snapshot["schema_version"] == 2

      assert [%{"lemma_text" => "ᠨᠣᠮ", "written_forms" => [_], "pronunciations" => [_]}] =
               latest.snapshot["lemmas"]

      assert [%{"definition_text" => "ᠨᠣᠮ ᠪᠢᠴᠢᠭ", "part_of_speech_code" => "noun"}] =
               latest.snapshot["definitions"]

      assert [%{"sentence_text" => "ᠨᠣᠮ ᠤᠩᠰᠢᠬᠤ"}] = latest.snapshot["examples"]
      assert [%{"etymology_text" => "ᠰᠠᠩᠰᠺᠷᠢᠲ ᠭᠠᠷᠠᠯᠲᠠᠢ"}] = latest.snapshot["etymologies"]
      assert [%{"license_code" => "CC-BY-4.0"}] = latest.snapshot["entry_sources"]

      # Insert a legacy v1 string-list revision to verify backward-compatible LiveView rendering
      Repo.insert!(%EntryRevision{
        entry_id: entry.id,
        revision_number: 99,
        change_summary: "edit",
        snapshot: %{
          "id" => entry.id,
          "entry_code" => entry.entry_code,
          "status" => "draft",
          "lemmas" => ["ᠨᠣᠮ ᠬᠠᠭᠤᠴᠢᠨ"],
          "definitions" => ["ᠬᠠᠭᠤᠴᠢᠨ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ"]
        }
      })

      {:ok, _lv, html} = live(conn, ~p"/admin/entries/#{entry.id}?tab=revisions")
      assert html =~ "ᠨᠣᠮ"
      assert html =~ "ᠨᠣᠮ ᠬᠠᠭᠤᠴᠢᠨ"
      assert html =~ "ᠬᠠᠭᠤᠴᠢᠨ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ"
    end
  end

  describe "Schema-level MongolianText safety validation (5.3)" do
    test "rejects control characters and overly long text in Lemma changeset", %{source: source} do
      {:ok, entry} =
        Lexicon.create_entry(%{
          entry_code: "b3-ctrl-1",
          lemma_text: "ᠠ",
          definition_text: "a",
          part_of_speech: "noun",
          source_id: source.id
        })

      cs_ctrl =
        Lemma.changeset(%Lemma{}, %{
          entry_id: entry.id,
          lemma_text: "ᠮᠣᠷᠢ\x00bad"
        })

      refute cs_ctrl.valid?
      assert errors_on(cs_ctrl)[:lemma_text]

      cs_long =
        Lemma.changeset(%Lemma{}, %{
          entry_id: entry.id,
          lemma_text: String.duplicate("ᠠ", 501)
        })

      refute cs_long.valid?
      assert errors_on(cs_long)[:lemma_text]
    end
  end

  describe "Scheduled import file retention cleanup (6.1)" do
    test "deletes expired terminal batch files while keeping recent and active batches intact", %{
      source: source
    } do
      payload =
        Jason.encode!([
          %{
            entry_code: "b3-clean-1",
            lemma_text: "ᠰᠠᠷᠠ",
            definition_text: "moon",
            part_of_speech: "noun"
          }
        ])

      {:ok, old_done} =
        Imports.create_batch_from_content(payload, "json", source.id, auto_process: :sync)

      {:ok, old_done} = Imports.commit_batch(old_done.id)

      {:ok, recent_done} =
        Imports.create_batch_from_content(
          Jason.encode!([
            %{
              entry_code: "b3-clean-2",
              lemma_text: "ᠨᠠᠷᠠ",
              definition_text: "sun",
              part_of_speech: "noun"
            }
          ]),
          "json",
          source.id,
          auto_process: :sync
        )

      {:ok, recent_done} = Imports.commit_batch(recent_done.id)

      {:ok, active_old} =
        Imports.create_batch_from_content(payload, "json", source.id, auto_process: false)

      ten_days_ago = DateTime.add(DateTime.utc_now(), -10 * 86_400, :second)

      from(b in ImportBatch, where: b.id in ^[old_done.id, active_old.id])
      |> Repo.update_all(set: [updated_at: ten_days_ago])

      assert File.regular?(old_done.file_path)
      assert File.regular?(recent_done.file_path)
      assert File.regular?(active_old.file_path)

      assert :ok = perform_job(CleanupImportFiles, %{"retention_days" => 7})

      refute File.exists?(old_done.file_path)
      assert is_nil(Imports.get_batch(old_done.id).file_path)

      # Recent completed batch and old non-terminal batch keep their files
      assert File.regular?(recent_done.file_path)
      assert File.regular?(active_old.file_path)

      assert Enum.any?(Audit.list_logs(limit: 10), &(&1.action == "import.files_cleaned"))
    end
  end
end
