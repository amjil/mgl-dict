defmodule MdictionaryWeb.AuthScopeTest do
  use MdictionaryWeb.ConnCase, async: true

  alias Mdictionary.Accounts.AuthAdapter
  alias Mdictionary.Lexicon

  describe "API scope enforcement" do
    test "no credentials falls through to open admin in test", %{conn: conn} do
      assert conn |> get(~p"/api/v1/admin/entries") |> json_response(200)
    end

    test "insufficient scopes are forbidden (403) even when open_admin is on", %{conn: conn} do
      conn =
        conn
        |> put_req_header("x-scopes", "dictionary:read")
        |> post(~p"/api/v1/admin/entries", %{entry_code: "x"})

      assert %{"error" => %{"code" => "forbidden"}} = json_response(conn, 403)
    end

    test "review scope can list but not create", %{conn: conn} do
      conn = put_req_header(conn, "x-scopes", " dictionary:review ")
      assert conn |> get(~p"/api/v1/admin/entries") |> json_response(200)

      conn = post(conn, ~p"/api/v1/admin/entries", %{entry_code: "x"})
      assert %{"error" => %{"code" => "forbidden"}} = json_response(conn, 403)
    end

    test "malformed x-user-id is ignored" do
      conn = Plug.Test.conn(:get, "/") |> Plug.Conn.put_req_header("x-user-id", "not-a-uuid")
      assert AuthAdapter.current_user_id(conn) == nil
    end
  end

  describe "admin browser" do
    test "unauthenticated is allowed only via open admin; insufficient session is blocked" do
      conn =
        build_conn()
        |> Plug.Test.init_test_session(%{"current_scopes" => ["other:scope"]})
        |> get("/admin")

      assert html_response(conn, 403) =~ ~s(data-auth-error="forbidden")
    end

    test "review-only session cannot open manage pages" do
      conn =
        build_conn()
        |> Plug.Test.init_test_session(%{"current_scopes" => ["dictionary:review"]})

      assert conn |> get("/admin") |> html_response(200)
      assert conn |> get("/admin/entries") |> redirected_to() == "/admin"
    end
  end

  describe "entry mass assignment" do
    test "create/update cannot set protected workflow fields" do
      {:ok, entry} =
        Lexicon.create_entry(%{
          entry_code: "mass-1",
          status: "published",
          is_verified: true,
          published_at: DateTime.utc_now(),
          lemma_text: "ᠠ",
          definition_text: "a"
        })

      assert entry.status == "draft"
      refute entry.is_verified
      assert is_nil(entry.published_at)

      {:ok, entry} = Lexicon.update_entry(entry, %{status: "published", is_verified: true})
      assert entry.status == "draft"
      refute entry.is_verified
    end
  end
end
