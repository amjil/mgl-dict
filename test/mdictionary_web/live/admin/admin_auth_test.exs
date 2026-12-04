defmodule MdictionaryWeb.Admin.AdminAuthTest do
  use MdictionaryWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias MdictionaryWeb.AdminAuth

  setup do
    prev_open = Application.get_env(:mdictionary, :open_admin)
    prev_login = Application.get_env(:mdictionary, :admin_login_url)

    Application.put_env(:mdictionary, :open_admin, false)
    Application.delete_env(:mdictionary, :admin_login_url)

    on_exit(fn ->
      restore_env(:open_admin, prev_open)
      restore_env(:admin_login_url, prev_login)
    end)

    :ok
  end

  describe "HTTP /admin pipeline guard" do
    test "unauthenticated request returns 401 when admin_login_url is not set", %{conn: conn} do
      conn = get(conn, ~p"/admin")
      assert html_response(conn, 401) =~ ~s(data-auth-error="unauthorized")
    end

    test "unauthenticated request redirects when admin_login_url is configured", %{conn: conn} do
      Application.put_env(:mdictionary, :admin_login_url, "/auth/login")

      conn = get(conn, ~p"/admin/entries")
      assert redirected_to(conn) == "/auth/login?return_to=%2Fadmin%2Fentries"
    end

    test "authenticated session lacking dictionary:review gets 403", %{conn: conn} do
      conn =
        conn
        |> init_test_session(%{
          "current_user_id" => Ecto.UUID.generate(),
          "current_scopes" => ["dictionary:read"]
        })
        |> get(~p"/admin")

      assert html_response(conn, 403) =~ ~s(data-auth-error="forbidden")
    end
  end

  describe "LiveView live_session scope isolation" do
    test "dictionary:review can mount dashboard and reviews, but is redirected from manage routes",
         %{conn: conn} do
      user_id = Ecto.UUID.generate()

      review_conn =
        init_test_session(conn, %{
          "current_user_id" => user_id,
          "current_scopes" => ["dictionary:review"]
        })

      {:ok, _lv, dash_html} = live(review_conn, ~p"/admin")
      assert dash_html =~ "ᠲᠣᠯᠢ ᠵᠠᠰᠠᠭᠤᠷᠢ"

      {:ok, _lv, rev_html} = live(review_conn, ~p"/admin/reviews")
      assert rev_html =~ "mn-tabs"
      assert rev_html =~ "ᠰᠢᠨᠵᠢᠯᠭᠡ"

      for restricted_path <- [
            ~p"/admin/entries",
            ~p"/admin/imports",
            ~p"/admin/quality",
            ~p"/admin/sources"
          ] do
        assert {:error, {:redirect, %{to: "/admin", flash: %{"error" => msg}}}} =
                 live(review_conn, restricted_path)

        assert msg =~ "ᠡᠷᠬᠡ ᠬᠦᠷᠦᠯᠴᠡᠬᠦ ᠦᠭᠡᠢ"
      end
    end

    test "dictionary:manage can mount both review and manage live sessions", %{conn: conn} do
      manage_conn =
        init_test_session(conn, %{
          "current_user_id" => Ecto.UUID.generate(),
          "current_scopes" => ["dictionary:manage"]
        })

      {:ok, _lv, rev_html} = live(manage_conn, ~p"/admin/reviews")
      assert rev_html =~ "mn-tabs"

      {:ok, _lv, entries_html} = live(manage_conn, ~p"/admin/entries")
      assert entries_html =~ "ᠦᠭᠡᠰ ᠦᠨ ᠵᠢᠭᠰᠠᠭᠠᠯᠲᠠ"

      {:ok, _lv, imports_html} = live(manage_conn, ~p"/admin/imports")
      assert imports_html =~ "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ"
    end
  end

  describe "AdminAuth.on_mount/4 direct hook tests" do
    test "halts unauthenticated socket and redirects to configured login URL" do
      Application.put_env(
        :mdictionary,
        :admin_login_url,
        "https://id.example.com/oauth/authorize"
      )

      assert {:halt, socket} =
               AdminAuth.on_mount({:require_scope, "dictionary:review"}, %{}, %{}, build_socket())

      assert {:redirect, %{external: "https://id.example.com/oauth/authorize"}} =
               socket.redirected
    end

    test "sanitizes malformed session user_id and normalizes scopes" do
      session = %{
        "current_user_id" => "not-a-uuid",
        "current_scopes" => [" dictionary:manage ", ""]
      }

      assert {:cont, socket} =
               AdminAuth.on_mount(
                 {:require_scope, "dictionary:review"},
                 %{},
                 session,
                 build_socket()
               )

      assert socket.assigns.current_user_id == nil
      assert socket.assigns.current_scopes == ["dictionary:manage"]
    end

    test "grants open_admin fallback only when enabled and session is empty" do
      Application.put_env(:mdictionary, :open_admin, true)

      assert {:cont, socket} =
               AdminAuth.on_mount({:require_scope, "dictionary:manage"}, %{}, %{}, build_socket())

      assert socket.assigns.current_scopes == ["dictionary:manage"]
    end
  end

  defp build_socket do
    %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}}}
  end

  defp restore_env(key, nil), do: Application.delete_env(:mdictionary, key)
  defp restore_env(key, value), do: Application.put_env(:mdictionary, key, value)
end
