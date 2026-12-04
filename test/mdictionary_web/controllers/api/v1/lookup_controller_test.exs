defmodule MdictionaryWeb.Api.V1.LookupControllerTest do
  use MdictionaryWeb.ConnCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Lookup API Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "api-lk-nom",
        lemma_text: "ᠨᠣᠮ",
        definition_text: "ᠨᠣᠮ ᠪᠢᠴᠢᠭ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, entry} = Lexicon.approve_entry(entry)
    {:ok, _} = Indexer.index_entry(entry.id)

    %{entry: entry}
  end

  test "POST /api/v1/lookup returns unified lookup payload", %{conn: conn, entry: entry} do
    resp =
      conn
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/v1/lookup", %{q: "ᠨᠣᠮ", limit: 5})

    assert %{
             "status" => "matched",
             "match_type" => "exact",
             "query" => %{"original" => "ᠨᠣᠮ", "cleaned" => "ᠨᠣᠮ", "script" => "Mong"},
             "results" => [
               %{
                 "entry_id" => id,
                 "headword" => "ᠨᠣᠮ",
                 "part_of_speech" => "noun",
                 "definitions" => [%{"text" => "ᠨᠣᠮ ᠪᠢᠴᠢᠭ"}]
               }
             ],
             "meta" => %{"total" => 1, "has_more" => false}
           } = json_response(resp, 200)

    assert id == entry.id
  end

  test "GET /api/v1/lookup supports query params and returns not_found cleanly", %{conn: conn} do
    ok_resp = get(conn, ~p"/api/v1/lookup", q: "ᠨᠣᠮ", include_examples: "false")

    assert %{"status" => "matched", "results" => [%{"examples" => []}]} =
             json_response(ok_resp, 200)

    miss_resp = get(build_conn(), ~p"/api/v1/lookup", q: "ᠲᠡᠮᠦᠷ")

    assert %{"status" => "not_found", "results" => [], "meta" => %{"total" => 0}} =
             json_response(miss_resp, 200)
  end

  test "returns 400 on invalid query or unsupported script", %{conn: conn} do
    empty_resp = get(conn, ~p"/api/v1/lookup", q: "᠂᠃")
    assert %{"error" => %{"code" => "invalid_query"}} = json_response(empty_resp, 400)

    bad_script = get(build_conn(), ~p"/api/v1/lookup", q: "ᠨᠣᠮ", script: "invalid")
    assert %{"error" => %{"code" => "invalid_script"}} = json_response(bad_script, 400)
  end
end
