defmodule MdictionaryWeb.Api.V1.SearchControllerTest do
  use MdictionaryWeb.ConnCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "API Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "api-mori",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)
    {:ok, _} = Indexer.index_entry(published.id)

    %{entry: published}
  end

  test "search returns published exact match", %{conn: conn} do
    conn = get(conn, ~p"/api/v1/search", q: "ᠮᠣᠷᠢ")
    assert %{"data" => [hit | _], "meta" => %{"has_more" => false}} = json_response(conn, 200)
    assert hit["match_type"] == "exact"
    assert hit["lemma"] =~ "ᠮᠣᠷᠢ"
    assert hit["verified"] == true
  end

  test "search rejects invalid match param", %{conn: conn} do
    conn = get(conn, ~p"/api/v1/search", q: "ᠮᠣᠷᠢ", match: "bogus")

    assert %{"error" => %{"code" => "invalid_match"}} = json_response(conn, 400)
  end

  test "search does not return drafts", %{conn: conn, entry: _entry} do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "Draft Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, _draft} =
      Lexicon.create_entry(%{
        entry_code: "api-draft",
        lemma_text: "ᠳᠠᠷᠠᠭᠤᠯ",
        definition_text: "draft only",
        part_of_speech: "noun",
        source_id: source.id
      })

    conn = get(conn, ~p"/api/v1/search", q: "ᠳᠠᠷᠠᠭᠤᠯ")
    assert %{"data" => data} = json_response(conn, 200)
    refute Enum.any?(data, &(&1["lemma"] == "ᠳᠠᠷᠠᠭᠤᠯ"))
  end

  test "entry detail for published entry", %{conn: conn, entry: entry} do
    conn = get(conn, ~p"/api/v1/entries/#{entry.id}")
    assert %{"data" => data} = json_response(conn, 200)
    assert data["id"] == entry.id
    assert data["status"] == "published"
    assert is_list(data["definitions"])
  end

  test "admin create and submit", %{conn: conn} do
    {:ok, source} =
      Sources.create_source(%{
        name: "Admin API Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/v1/admin/entries", %{
        entry_code: "admin-1",
        lemma_text: "ᠤᠰᠤᠨ",
        definition_text: "ᠤᠰᠤᠨ",
        part_of_speech: "noun",
        source_id: source.id
      })

    assert %{"data" => %{"id" => id, "status" => "draft"}} = json_response(conn, 201)

    conn =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/v1/admin/entries/#{id}/submit", %{})

    assert %{"data" => %{"status" => "pending_review"}} = json_response(conn, 200)
  end

  test "admin entry endpoints return unified 404 JSON on invalid or missing UUID", %{conn: conn} do
    for path <- [
          ~p"/api/v1/admin/entries/not-a-uuid",
          ~p"/api/v1/admin/entries/#{Ecto.UUID.generate()}"
        ] do
      resp = get(conn, path)
      assert %{"error" => %{"code" => "entry_not_found"}} = json_response(resp, 404)
    end

    resp =
      conn
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/v1/admin/entries/not-a-uuid/approve", %{})

    assert %{"error" => %{"code" => "entry_not_found"}} = json_response(resp, 404)
  end
end
