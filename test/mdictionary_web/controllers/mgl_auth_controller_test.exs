defmodule MdictionaryWeb.MglAuthControllerTest do
  use MdictionaryWeb.ConnCase, async: false

  alias Mdictionary.Accounts.AdminIdentities
  alias Mdictionary.MglIdStub

  @manager_sub "11111111-1111-4111-8111-111111111111"
  @reviewer_sub "22222222-2222-4222-8222-222222222222"

  setup do
    prev_admins = Application.get_env(:mdictionary, :mgl_id_admins)
    prev_open = Application.get_env(:mdictionary, :open_admin)

    Application.put_env(:mdictionary, :mgl_id_admins, %{
      @manager_sub => "manage",
      @reviewer_sub => "review"
    })

    Application.put_env(:mdictionary, :open_admin, false)

    on_exit(fn ->
      Application.put_env(:mdictionary, :mgl_id_admins, prev_admins || %{})
      Application.put_env(:mdictionary, :open_admin, prev_open)
    end)

    :ok
  end

  test "start redirects to Mgl ID with PKCE, state and nonce", %{conn: conn} do
    MglIdStub.install()
    conn = get(conn, ~p"/auth/mgl")
    query = conn |> redirected_to(302) |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

    assert query["response_type"] == "code"
    assert query["client_id"] == "mdictionary-test-client"
    assert query["redirect_uri"] == "http://localhost:4002/oauth/callback"
    assert query["scope"] == "openid profile email"
    assert query["code_challenge_method"] == "S256"
    assert byte_size(query["state"]) >= 32
    assert byte_size(query["nonce"]) >= 32
  end

  test "unauthenticated /admin redirects into the Mgl ID flow", %{conn: conn} do
    assert conn |> get(~p"/admin") |> redirected_to() == "/auth/mgl?return_to=%2Fadmin"
  end

  test "a granted manager gets a stable internal identity UUID and lands on /admin", %{
    conn: conn
  } do
    {_, conn} =
      MglIdStub.sign_in(conn, %{"sub" => @manager_sub, "preferred_username" => "idadmin"})

    assert redirected_to(conn) == "/admin"

    identity = AdminIdentities.get_by_oidc(MglIdStub.issuer(), @manager_sub)
    assert identity
    assert get_session(conn, "current_user_id") == identity.id
    assert get_session(conn, "current_scopes") == ["dictionary:manage"]
    assert get_session(conn, "current_username") == "idadmin"

    # The session is accepted by the existing admin pipeline.
    conn = conn |> recycle() |> get(~p"/admin/entries")
    assert html_response(conn, 200)
  end

  test "maps a non-UUID external OIDC sub to a stable internal UUID across logins", %{
    conn: conn
  } do
    non_uuid_sub = "mgl-user-42"

    Application.put_env(:mdictionary, :mgl_id_admins, %{non_uuid_sub => "manage"})

    {_, conn1} =
      MglIdStub.sign_in(conn, %{"sub" => non_uuid_sub, "preferred_username" => "amjil_ed"})

    uid1 = get_session(conn1, "current_user_id")
    assert {:ok, ^uid1} = Mdictionary.Validators.cast_uuid(uid1)

    {_, conn2} =
      MglIdStub.sign_in(build_conn(), %{
        "sub" => non_uuid_sub,
        "preferred_username" => "amjil_ed_v2"
      })

    assert get_session(conn2, "current_user_id") == uid1
    assert AdminIdentities.get_by_oidc(MglIdStub.issuer(), non_uuid_sub).username == "amjil_ed_v2"
  end

  test "a reviewer can open the review area but not manage routes", %{conn: conn} do
    {_, conn} = MglIdStub.sign_in(conn, %{"sub" => @reviewer_sub})
    assert get_session(conn, "current_scopes") == ["dictionary:review"]

    conn = recycle(conn)
    assert conn |> get(~p"/admin/reviews") |> html_response(200)
    assert conn |> recycle() |> get(~p"/admin/entries") |> redirected_to() == "/admin"
  end

  test "honors a local return_to and ignores off-site ones", %{conn: conn} do
    {_, ok} =
      MglIdStub.sign_in(conn, %{"sub" => @manager_sub}, return_to: "/admin/imports")

    assert redirected_to(ok) == "/admin/imports"

    {_, evil} =
      MglIdStub.sign_in(build_conn(), %{"sub" => @manager_sub},
        return_to: "https://evil.example/"
      )

    assert redirected_to(evil) == "/admin"
  end

  test "a verified but ungranted subject is refused and gets no session", %{conn: conn} do
    {_, conn} = MglIdStub.sign_in(conn, %{"sub" => Ecto.UUID.generate()})

    body = response(conn, 403)
    assert body =~ ~s(data-auth-error="not_granted")
    assert body =~ "ᠡᠷᠬᠡ ᠦᠭᠡᠢ"
    refute get_session(conn, "current_user_id")
    refute get_session(conn, "current_scopes")
  end

  test "a state that was never issued is rejected", %{conn: conn} do
    {_, conn} = MglIdStub.sign_in(conn, %{"sub" => @manager_sub}, state: "forged")

    assert response(conn, 400) =~ ~s(data-auth-error="expired")
    refute get_session(conn, "current_user_id")
  end

  test "a nonce mismatch is rejected", %{conn: conn} do
    {_, conn} = MglIdStub.sign_in(conn, %{"sub" => @manager_sub}, nonce: "other")

    assert response(conn, 401) =~ ~s(data-auth-error="failed")
    refute get_session(conn, "current_user_id")
  end

  test "a denied authorization renders a terminal page, not a redirect loop", %{conn: conn} do
    conn = get(conn, ~p"/oauth/callback?error=access_denied")
    assert response(conn, 401) =~ ~s(data-auth-error="denied")
  end

  test "logout drops the session", %{conn: conn} do
    {_, conn} = MglIdStub.sign_in(conn, %{"sub" => @manager_sub})

    conn = conn |> recycle() |> delete(~p"/auth/logout")
    assert redirected_to(conn) == "/"

    conn = conn |> recycle() |> get(~p"/admin")
    assert redirected_to(conn) == "/auth/mgl?return_to=%2Fadmin"
  end
end
