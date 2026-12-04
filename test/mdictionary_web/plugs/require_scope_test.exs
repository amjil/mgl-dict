defmodule MdictionaryWeb.Plugs.RequireScopeTest do
  use MdictionaryWeb.ConnCase, async: false

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources
  alias MdictionaryWeb.Plugs.RequireScope

  setup do
    prev_open = Application.get_env(:mdictionary, :open_admin)
    prev_trust = Application.get_env(:mdictionary, :trust_header_auth)

    Application.put_env(:mdictionary, :open_admin, false)
    Application.put_env(:mdictionary, :trust_header_auth, true)

    on_exit(fn ->
      restore_env(:open_admin, prev_open)
      restore_env(:trust_header_auth, prev_trust)
    end)

    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "Scope Test Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "scope-test-1",
        lemma_text: "ᠨᠣᠮ",
        definition_text: "book",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, pending_entry} = Lexicon.submit_for_review(entry)

    %{source: source, entry: pending_entry}
  end

  describe "RequireScope plug unit behavior" do
    test "returns 401 Unauthorized when unauthenticated and open_admin is false", %{conn: conn} do
      conn = RequireScope.call(conn, RequireScope.init("dictionary:manage"))

      assert conn.halted
      assert %{"error" => %{"code" => "unauthorized"}} = json_response(conn, 401)
    end

    test "returns 403 Forbidden when authenticated without required scope", %{conn: conn} do
      conn =
        conn
        |> assign(:current_user_id, Ecto.UUID.generate())
        |> assign(:current_scopes, ["dictionary:review"])
        |> RequireScope.call(RequireScope.init("dictionary:manage"))

      assert conn.halted

      assert %{
               "error" => %{
                 "code" => "forbidden",
                 "details" => %{"scope" => "dictionary:manage"}
               }
             } = json_response(conn, 403)
    end

    test "open_admin bypasses only completely unauthenticated requests", %{conn: conn} do
      Application.put_env(:mdictionary, :open_admin, true)

      open_conn = RequireScope.call(conn, RequireScope.init("dictionary:manage"))
      refute open_conn.halted

      # Explicitly authenticated callers with insufficient scopes are still rejected.
      insufficient_conn =
        build_conn()
        |> assign(:current_scopes, ["dictionary:read"])
        |> RequireScope.call(RequireScope.init("dictionary:manage"))

      assert insufficient_conn.halted
      assert %{"error" => %{"code" => "forbidden"}} = json_response(insufficient_conn, 403)
    end
  end

  describe "API admin route scope isolation" do
    test "unauthenticated requests receive 401 on both review and manage endpoints", %{
      conn: conn,
      entry: entry
    } do
      for {method, path} <- [
            {:get, ~p"/api/v1/admin/reviews"},
            {:get, ~p"/api/v1/admin/entries"},
            {:get, ~p"/api/v1/admin/entries/#{entry.id}"},
            {:post, ~p"/api/v1/admin/entries"},
            {:post, ~p"/api/v1/admin/entries/#{entry.id}/approve"},
            {:get, ~p"/api/v1/admin/imports"}
          ] do
        resp = dispatch_api(conn, method, path)
        assert %{"error" => %{"code" => "unauthorized"}} = json_response(resp, 401)
      end
    end

    test "dictionary:review can inspect entries/revisions and approve/reject, but cannot manage",
         %{entry: entry, source: source} do
      review_conn = fn ->
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-user-id", Ecto.UUID.generate())
        |> put_req_header("x-scopes", "dictionary:review")
      end

      assert json_response(get(review_conn.(), ~p"/api/v1/admin/reviews"), 200)["data"]
      assert json_response(get(review_conn.(), ~p"/api/v1/admin/entries"), 200)["data"]

      assert json_response(get(review_conn.(), ~p"/api/v1/admin/entries/#{entry.id}"), 200)[
               "data"
             ]

      assert json_response(
               get(review_conn.(), ~p"/api/v1/admin/entries/#{entry.id}/revisions"),
               200
             )["data"]

      # Blocked management endpoints must return 403
      create_resp =
        post(review_conn.(), ~p"/api/v1/admin/entries", %{
          entry_code: "forbidden-create",
          lemma_text: "ᠠ",
          definition_text: "a",
          part_of_speech: "noun",
          source_id: source.id
        })

      assert %{"error" => %{"code" => "forbidden"}} = json_response(create_resp, 403)

      patch_resp =
        patch(review_conn.(), ~p"/api/v1/admin/entries/#{entry.id}", %{
          definition_text: "hacked"
        })

      assert %{"error" => %{"code" => "forbidden"}} = json_response(patch_resp, 403)

      submit_resp = post(review_conn.(), ~p"/api/v1/admin/entries/#{entry.id}/submit", %{})
      assert %{"error" => %{"code" => "forbidden"}} = json_response(submit_resp, 403)

      imports_resp = get(review_conn.(), ~p"/api/v1/admin/imports")
      assert %{"error" => %{"code" => "forbidden"}} = json_response(imports_resp, 403)

      # Allowed review action succeeds
      approve_resp =
        post(review_conn.(), ~p"/api/v1/admin/entries/#{entry.id}/approve", %{
          comment: "looks good"
        })

      assert %{"data" => %{"status" => "published"}} = json_response(approve_resp, 200)
    end

    test "dictionary:manage can access both management and review endpoints", %{source: source} do
      manage_conn = fn ->
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-user-id", Ecto.UUID.generate())
        |> put_req_header("x-scopes", "dictionary:manage")
      end

      create_resp =
        post(manage_conn.(), ~p"/api/v1/admin/entries", %{
          entry_code: "manage-ok-1",
          lemma_text: "ᠮᠣᠷᠢ",
          definition_text: "horse",
          part_of_speech: "noun",
          source_id: source.id
        })

      assert %{"data" => %{"id" => id, "status" => "draft"}} = json_response(create_resp, 201)

      assert %{"data" => %{"status" => "pending_review"}} =
               json_response(
                 post(manage_conn.(), ~p"/api/v1/admin/entries/#{id}/submit", %{}),
                 200
               )

      assert %{"data" => %{"status" => "rejected"}} =
               json_response(
                 post(manage_conn.(), ~p"/api/v1/admin/entries/#{id}/reject", %{comment: "fix"}),
                 200
               )

      assert json_response(get(manage_conn.(), ~p"/api/v1/admin/imports"), 200)["data"]
    end
  end

  defp dispatch_api(conn, :get, path), do: get(conn, path)

  defp dispatch_api(conn, :post, path) do
    conn
    |> put_req_header("content-type", "application/json")
    |> post(path, %{})
  end

  defp restore_env(key, nil), do: Application.delete_env(:mdictionary, key)
  defp restore_env(key, value), do: Application.put_env(:mdictionary, key, value)
end
