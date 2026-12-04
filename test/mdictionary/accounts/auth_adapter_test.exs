defmodule Mdictionary.Accounts.AuthAdapterTest do
  use ExUnit.Case, async: false

  import Plug.Conn, only: [assign: 3, put_req_header: 3]
  import Plug.Test, only: [conn: 2]

  alias Mdictionary.Accounts.AuthAdapter

  setup do
    prev_trust = Application.get_env(:mdictionary, :trust_header_auth)

    on_exit(fn ->
      if is_nil(prev_trust),
        do: Application.delete_env(:mdictionary, :trust_header_auth),
        else: Application.put_env(:mdictionary, :trust_header_auth, prev_trust)
    end)

    :ok
  end

  describe "trust_header_auth: false (production-safe mode)" do
    setup do
      Application.put_env(:mdictionary, :trust_header_auth, false)
      :ok
    end

    test "ignores spoofed x-user-id and x-scopes headers" do
      conn =
        conn(:get, "/api/v1/admin/entries")
        |> put_req_header("x-user-id", Ecto.UUID.generate())
        |> put_req_header("x-scopes", "dictionary:manage")

      assert AuthAdapter.current_user_id(conn) == nil
      assert AuthAdapter.current_scopes(conn) == []
      assert AuthAdapter.authenticated?(conn) == false
      assert AuthAdapter.authorize(conn, "dictionary:review") == {:error, :forbidden}
    end

    test "reads verified identity and scopes from conn.assigns" do
      user_id = Ecto.UUID.generate()

      conn =
        conn(:get, "/api/v1/admin/entries")
        |> assign(:current_user_id, user_id)
        |> assign(:current_scopes, [" dictionary:review ", "", "dictionary:review"])

      assert AuthAdapter.current_user_id(conn) == user_id
      assert AuthAdapter.current_scopes(conn) == ["dictionary:review"]
      assert AuthAdapter.authenticated?(conn) == true
      assert AuthAdapter.authorize(conn, "dictionary:review") == :ok
      assert AuthAdapter.authorize(conn, "dictionary:manage") == {:error, :forbidden}
    end
  end

  describe "trust_header_auth: true (dev/test fallback)" do
    setup do
      Application.put_env(:mdictionary, :trust_header_auth, true)
      :ok
    end

    test "parses trimmed scopes and valid UUID from headers" do
      user_id = Ecto.UUID.generate()

      conn =
        conn(:get, "/api/v1/admin/reviews")
        |> put_req_header("x-user-id", " #{user_id} ")
        |> put_req_header("x-scopes", "dictionary:read, dictionary:review , ")

      assert AuthAdapter.current_user_id(conn) == user_id
      assert AuthAdapter.current_scopes(conn) == ["dictionary:read", "dictionary:review"]
      assert AuthAdapter.authorize(conn, "dictionary:review") == :ok
    end

    test "rejects malformed x-user-id instead of passing invalid UUID downstream" do
      conn =
        conn(:get, "/api/v1/admin/reviews")
        |> put_req_header("x-user-id", "not-a-valid-uuid")

      assert AuthAdapter.current_user_id(conn) == nil
      assert AuthAdapter.authenticated?(conn) == false
    end

    test "conn.assigns takes precedence over headers" do
      assign_uid = Ecto.UUID.generate()
      header_uid = Ecto.UUID.generate()

      conn =
        conn(:get, "/api/v1/admin/entries")
        |> put_req_header("x-user-id", header_uid)
        |> put_req_header("x-scopes", "dictionary:manage")
        |> assign(:current_user_id, assign_uid)
        |> assign(:current_scopes, ["dictionary:review"])

      assert AuthAdapter.current_user_id(conn) == assign_uid
      assert AuthAdapter.current_scopes(conn) == ["dictionary:review"]
      assert AuthAdapter.authorize(conn, "dictionary:manage") == {:error, :forbidden}
    end
  end

  describe "authorize_scopes/2" do
    test "dictionary:manage grants all scopes" do
      assert AuthAdapter.authorize_scopes(["dictionary:manage"], "dictionary:review") == :ok
      assert AuthAdapter.authorize_scopes(["dictionary:manage"], "dictionary:manage") == :ok
    end

    test "handles non-list and empty inputs safely" do
      assert AuthAdapter.authorize_scopes(nil, "dictionary:review") == {:error, :forbidden}
      assert AuthAdapter.authorize_scopes([], "dictionary:review") == {:error, :forbidden}
    end
  end
end
