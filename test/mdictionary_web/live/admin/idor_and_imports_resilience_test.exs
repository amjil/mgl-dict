defmodule MdictionaryWeb.Admin.IdorAndImportsResilienceTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Audit
  alias Mdictionary.Imports
  alias Mdictionary.Lexicon
  alias Mdictionary.Sources
  alias Mdictionary.Workers.{CommitImport, ProcessImport}

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Resilience Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry_a} =
      Lexicon.create_entry(%{
        entry_code: "idor-a",
        lemma_text: "ᠠ",
        definition_text: "sense a",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, entry_b} =
      Lexicon.create_entry(%{
        entry_code: "idor-b",
        lemma_text: "ᠪ",
        definition_text: "sense b",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{source: source, entry_a: entry_a, entry_b: entry_b}
  end

  describe "EntryFormLive IDOR protection and resilience" do
    test "cannot modify or delete entry B's child records from entry A's LiveView", %{
      conn: conn,
      entry_a: entry_a,
      entry_b: entry_b
    } do
      {:ok, extra_b_def} = Lexicon.add_definition(entry_b.id, %{"definition_text" => "b extra"})
      {:ok, ex_b} = Lexicon.add_example(entry_b.id, %{sentence_text: "ᠪ ᠵᠢᠰᠢᠶ᠎ᠡ"})
      {:ok, et_b} = Lexicon.add_etymology(entry_b.id, %{etymology_text: "b origin"})
      lemma_b = Lexicon.primary_lemma(entry_b)
      {:ok, pron_b} = Lexicon.add_pronunciation(lemma_b.id, %{ipa: "b"})

      {:ok, lv, _html} = live(conn, ~p"/admin/entries/#{entry_a.id}")

      # Craft cross-entry events targeting entry B's IDs
      render_hook(lv, "delete_definition", %{"id" => extra_b_def.id})
      render_hook(lv, "delete_example", %{"id" => ex_b.id})
      render_hook(lv, "approve_example", %{"id" => ex_b.id})
      render_hook(lv, "delete_etymology", %{"id" => et_b.id})
      render_hook(lv, "delete_pronunciation", %{"id" => pron_b.id})

      reloaded_b = Lexicon.get_entry!(entry_b.id)
      assert Enum.any?(reloaded_b.definitions, &(&1.id == extra_b_def.id))
      assert [%{id: ex_id, review_status: "pending"}] = reloaded_b.examples
      assert ex_id == ex_b.id
      assert [%{id: et_id}] = reloaded_b.etymologies
      assert et_id == et_b.id
      assert [%{id: pron_id}] = Lexicon.primary_lemma(reloaded_b).pronunciations
      assert pron_id == pron_b.id
    end

    test "redirects gracefully on malformed or unknown entry UUID", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/admin/entries"}}} =
               live(conn, ~p"/admin/entries/not-a-uuid")
    end
  end

  describe "ReviewLive actor_id propagation and resilience" do
    test "records actor_id in audit log on approve and handles malformed id safely", %{
      conn: conn,
      entry_a: entry_a
    } do
      {:ok, _pending} = Lexicon.submit_for_review(entry_a)
      reviewer_id = Ecto.UUID.generate()

      review_conn =
        init_test_session(conn, %{
          "current_user_id" => reviewer_id,
          "current_scopes" => ["dictionary:review"]
        })

      {:ok, lv, _html} = live(review_conn, ~p"/admin/reviews")

      # Invalid UUID does not crash LiveView
      assert render_hook(lv, "approve", %{"id" => "not-a-uuid"}) =~ "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"

      # Valid approve records actor_id in audit log
      lv
      |> element("button[phx-click=approve][phx-value-id='#{entry_a.id}']")
      |> render_click()

      logs = Audit.list_for_resource("lexicon_entry", entry_a.id)
      assert Enum.any?(logs, &(&1.action == "entry.approved" and &1.actor_id == reviewer_id))
    end
  end

  describe "Sources UUID validation and Imports CAS / retry behavior" do
    test "Sources.get_source/1 returns nil for malformed ids" do
      assert Sources.get_source("not-a-uuid") == nil
      assert Sources.get_source(nil) == nil
      refute Sources.publishable_source?("not-a-uuid")
    end

    test "POST /api/v1/admin/imports with malformed source_id returns 422 instead of 500", %{
      conn: conn
    } do
      resp =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/v1/admin/imports", %{
          content: ~s({"lemma_text":"ᠠ","definition_text":"a","part_of_speech":"noun"}),
          format: "jsonl",
          source_id: "not-a-uuid"
        })

      assert %{"error" => %{"code" => "missing_source"}} = json_response(resp, 422)
    end

    test "enqueue_process and process_batch cannot overwrite an importing or completed batch", %{
      source: source
    } do
      content =
        Jason.encode!([
          %{
            entry_code: "cas-1",
            lemma_text: "ᠨᠣᠮ",
            definition_text: "book",
            part_of_speech: "noun"
          }
        ])

      {:ok, batch} =
        Imports.create_batch_from_content(content, "json", source.id, auto_process: :sync)

      {:ok, importing} = Imports.enqueue_commit(batch.id)
      assert importing.status == "importing"

      assert {:error, :invalid_status} = Imports.enqueue_process(batch.id)
      assert {:error, :invalid_status} = Imports.process_batch(batch.id)

      assert :ok =
               perform_job(CommitImport, %{"batch_id" => batch.id, "submit_for_review" => false})

      assert Imports.get_batch(batch.id).status == "completed"
      assert {:error, :invalid_status} = Imports.enqueue_process(batch.id)
    end

    test "CommitImport keeps the batch importing on intermediate failure and resumes on retry",
         %{source: source} do
      content =
        Jason.encode!([
          %{
            entry_code: "retry-1",
            lemma_text: "ᠨᠣᠮ",
            definition_text: "book",
            part_of_speech: "noun"
          }
        ])

      {:ok, batch} =
        Imports.create_batch_from_content(content, "json", source.id, auto_process: :sync)

      {:ok, _} = Imports.enqueue_commit(batch.id)

      # Simulate an interrupted attempt: batch is still "importing" with a valid row left.
      assert Imports.get_batch(batch.id).status == "importing"

      assert :ok =
               perform_job(CommitImport, %{"batch_id" => batch.id}, attempt: 2, max_attempts: 3)

      done = Imports.get_batch(batch.id)
      assert done.status == "completed"
      assert done.stats["imported"] == 1
    end

    test "ProcessImport discards malformed files immediately and hides file_path from API", %{
      conn: conn,
      source: source
    } do
      {:ok, batch} =
        Imports.create_batch_from_content("{not valid json", "json", source.id,
          auto_process: :async
        )

      assert {:discard, _} = perform_job(ProcessImport, %{"batch_id" => batch.id})

      updated = Imports.get_batch(batch.id)
      assert updated.status == "failed"
      assert updated.stats["error"] == "Malformed JSON payload"

      resp = get(conn, ~p"/api/v1/admin/imports/#{batch.id}")
      data = json_response(resp, 200)["data"]
      refute Map.has_key?(data, "file_path")
    end
  end
end
