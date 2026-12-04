defmodule MdictionaryWeb.Api.V1.Admin.ImportControllerTest do
  use MdictionaryWeb.ConnCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources
  alias Mdictionary.Workers.{CommitImport, ProcessImport}

  setup do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "API Import Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    %{source: source}
  end

  test "create validate and commit import asynchronously via API with pagination", %{
    conn: conn,
    source: source
  } do
    content =
      Jason.encode!([
        %{
          entry_code: "api-imp-1",
          lemma_text: "ᠡᠮᠦᠨ᠎ᠡ",
          definition_text: "front",
          part_of_speech: "noun"
        }
      ])

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/v1/admin/imports", %{
        content: content,
        format: "json",
        source_id: source.id,
        name: "api-batch"
      })

    assert %{
             "data" => %{
               "id" => id,
               "status" => "pending"
             }
           } = json_response(conn, 201)

    assert_enqueued(worker: ProcessImport, args: %{"batch_id" => id})
    assert :ok = perform_job(ProcessImport, %{"batch_id" => id})

    conn = get(build_conn(), ~p"/api/v1/admin/imports/#{id}", page: 1, per_page: 10)

    assert %{
             "data" => %{
               "status" => "preview_ready",
               "stats" => %{"valid" => 1},
               "records" => [%{"status" => "valid"}]
             },
             "meta" => %{"page" => 1, "per_page" => 10, "total" => 1, "has_more" => false}
           } = json_response(conn, 200)

    conn =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/v1/admin/imports/#{id}/commit", %{submit_for_review: true})

    assert %{"data" => %{"status" => "importing"}} = json_response(conn, 202)
    assert_enqueued(worker: CommitImport, args: %{"batch_id" => id, "submit_for_review" => true})

    # Second concurrent commit attempt returns 409 Conflict
    dup_conn =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/v1/admin/imports/#{id}/commit", %{submit_for_review: true})

    assert %{"error" => %{"code" => "invalid_status"}} = json_response(dup_conn, 409)

    assert :ok =
             perform_job(CommitImport, %{"batch_id" => id, "submit_for_review" => true})

    conn = get(build_conn(), ~p"/api/v1/admin/imports/#{id}")

    assert %{
             "data" => %{
               "status" => "completed",
               "stats" => %{"imported" => 1},
               "records" => [record]
             }
           } = json_response(conn, 200)

    assert record["status"] == "imported"
    assert record["entry_id"]
  end

  test "show returns 404 for malformed UUID", %{conn: conn} do
    conn = get(conn, ~p"/api/v1/admin/imports/not-a-uuid")
    assert %{"error" => %{"code" => "entry_not_found"}} = json_response(conn, 404)
  end

  test "list imports", %{conn: conn} do
    conn = get(conn, ~p"/api/v1/admin/imports")
    assert %{"data" => data} = json_response(conn, 200)
    assert is_list(data)
  end
end
