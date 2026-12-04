defmodule Mdictionary.LexiconMassAssignmentTest do
  use MdictionaryWeb.ConnCase, async: true

  import Ecto.Changeset, only: [get_change: 2]
  import Ecto.Query

  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.{Entry, SearchDocument}
  alias Mdictionary.Repo
  alias Mdictionary.Search
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "Security Test Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    %{source: source}
  end

  describe "Entry.editable_changeset/2" do
    test "drops protected workflow and audit fields" do
      now = DateTime.utc_now() |> DateTime.truncate(:microsecond)
      fake_actor = Ecto.UUID.generate()

      changeset =
        Entry.editable_changeset(%Entry{}, %{
          "entry_code" => "safe-1",
          "difficulty_level" => 3,
          "frequency_rank" => 42,
          "status" => "published",
          "is_verified" => true,
          "published_at" => now,
          "deleted_at" => now,
          "created_by" => fake_actor,
          "updated_by" => fake_actor
        })

      assert changeset.valid?
      assert get_change(changeset, :entry_code) == "safe-1"
      assert get_change(changeset, :difficulty_level) == 3
      assert get_change(changeset, :frequency_rank) == 42

      refute Map.has_key?(changeset.changes, :status)
      refute Map.has_key?(changeset.changes, :is_verified)
      refute Map.has_key?(changeset.changes, :published_at)
      refute Map.has_key?(changeset.changes, :deleted_at)
      refute Map.has_key?(changeset.changes, :created_by)
      refute Map.has_key?(changeset.changes, :updated_by)
    end

    test "validates difficulty_level and frequency_rank bounds" do
      bad =
        Entry.editable_changeset(%Entry{}, %{
          entry_code: "b1",
          difficulty_level: 99,
          frequency_rank: 0
        })

      refute bad.valid?
      assert Keyword.has_key?(bad.errors, :difficulty_level)
      assert Keyword.has_key?(bad.errors, :frequency_rank)
    end
  end

  describe "Lexicon.create_entry/2 and update_entry/3 protection" do
    test "create_entry ignores injected status, verification, deletion and actor fields", %{
      source: source
    } do
      real_actor = Ecto.UUID.generate()
      spoofed_actor = Ecto.UUID.generate()
      now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

      assert {:ok, entry} =
               Lexicon.create_entry(
                 %{
                   "entry_code" => "ma-create-1",
                   "lemma_text" => "ᠭᠠᠯ",
                   "definition_text" => "fire",
                   "part_of_speech" => "noun",
                   "source_id" => source.id,
                   "status" => "published",
                   "is_verified" => true,
                   "published_at" => now,
                   "deleted_at" => now,
                   "created_by" => spoofed_actor,
                   "updated_by" => spoofed_actor
                 },
                 actor_id: real_actor
               )

      assert entry.status == "draft"
      assert entry.is_verified == false
      assert entry.published_at == nil
      assert entry.deleted_at == nil
      assert entry.created_by == real_actor
      assert entry.updated_by == real_actor
    end

    test "update_entry on draft cannot escalate status or soft-delete", %{source: source} do
      {:ok, draft} =
        Lexicon.create_entry(%{
          entry_code: "ma-draft-1",
          lemma_text: "ᠤᠰᠤ",
          definition_text: "water",
          part_of_speech: "noun",
          source_id: source.id
        })

      now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

      assert {:ok, updated} =
               Lexicon.update_entry(draft, %{
                 "definition_text" => "water updated",
                 "difficulty_level" => 2,
                 "status" => "published",
                 "is_verified" => true,
                 "published_at" => now,
                 "deleted_at" => now
               })

      assert updated.status == "draft"
      assert updated.is_verified == false
      assert updated.published_at == nil
      assert updated.deleted_at == nil
      assert updated.difficulty_level == 2
    end

    test "update_entry on published entry forces pending_review and clears search_documents immediately",
         %{source: source} do
      {:ok, entry} =
        Lexicon.create_entry(%{
          entry_code: "ma-pub-1",
          lemma_text: "ᠲᠩᠷᠢ",
          definition_text: "sky",
          part_of_speech: "noun",
          source_id: source.id
        })

      {:ok, entry} = Lexicon.submit_for_review(entry)
      {:ok, published} = Lexicon.approve_entry(entry)
      {:ok, count} = Indexer.index_entry(published.id)
      assert count >= 1

      # Attacker tries to keep status "published" and inject deleted_at while editing
      assert {:ok, reopened} =
               Lexicon.update_entry(published, %{
                 "definition_text" => "sky edited",
                 "status" => "published",
                 "deleted_at" => DateTime.utc_now()
               })

      assert reopened.status == "pending_review"
      assert reopened.deleted_at == nil

      # Stale search_documents must be removed synchronously before Oban runs
      remaining =
        Repo.aggregate(
          from(sd in SearchDocument, where: sd.entry_id == ^published.id),
          :count
        )

      assert remaining == 0
      {:ok, %{data: hits}} = Search.search("ᠲᠩᠷᠢ")
      refute Enum.any?(hits, &(&1.id == published.id))
    end

    test "malformed actor_id does not crash or fail transaction", %{source: source} do
      assert {:ok, entry} =
               Lexicon.create_entry(
                 %{
                   entry_code: "ma-bad-actor",
                   lemma_text: "ᠰᠠᠯᠬᠢ",
                   definition_text: "wind",
                   part_of_speech: "noun",
                   source_id: source.id
                 },
                 actor_id: "not-a-uuid"
               )

      assert entry.created_by == nil
    end
  end

  describe "Admin API mass assignment rejection" do
    test "POST and PATCH /api/v1/admin/entries cannot bypass review workflow", %{
      conn: conn,
      source: source
    } do
      actor_id = Ecto.UUID.generate()

      authed = fn base_conn ->
        base_conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-user-id", actor_id)
        |> put_req_header("x-scopes", "dictionary:manage")
      end

      create_resp =
        conn
        |> authed.()
        |> post(~p"/api/v1/admin/entries", %{
          entry_code: "api-ma-1",
          lemma_text: "ᠣᠳᠤᠨ",
          definition_text: "star",
          part_of_speech: "noun",
          source_id: source.id,
          status: "published",
          is_verified: true
        })

      assert %{
               "data" => %{
                 "id" => id,
                 "status" => "draft",
                 "verified" => false,
                 "published_at" => nil
               }
             } = json_response(create_resp, 201)

      patch_resp =
        build_conn()
        |> authed.()
        |> patch(~p"/api/v1/admin/entries/#{id}", %{
          status: "published",
          is_verified: true,
          deleted_at: DateTime.utc_now() |> DateTime.to_iso8601()
        })

      assert %{
               "data" => %{
                 "status" => "draft",
                 "verified" => false,
                 "published_at" => nil
               }
             } = json_response(patch_resp, 200)

      # Entry remains unpublished and invisible on public API
      pub_resp = get(build_conn(), ~p"/api/v1/entries/#{id}")
      assert %{"error" => %{"code" => "entry_not_found"}} = json_response(pub_resp, 404)
    end
  end
end
