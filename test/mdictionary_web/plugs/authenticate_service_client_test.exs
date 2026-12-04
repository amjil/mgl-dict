defmodule MdictionaryWeb.Plugs.AuthenticateServiceClientTest do
  use MdictionaryWeb.ConnCase, async: false

  alias Mdictionary.Accounts.ServiceClients
  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    prev_open = Application.get_env(:mdictionary, :open_admin)
    prev_trust = Application.get_env(:mdictionary, :trust_header_auth)

    Application.put_env(:mdictionary, :open_admin, false)
    Application.put_env(:mdictionary, :trust_header_auth, false)

    on_exit(fn ->
      restore_env(:open_admin, prev_open)
      restore_env(:trust_header_auth, prev_trust)
    end)

    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "Bearer Auth Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    {:ok, review_client, review_token} =
      ServiceClients.create_client(%{name: "Reviewer", scopes: ["dictionary:review"]})

    {:ok, manage_client, manage_token} =
      ServiceClients.create_client(%{name: "Manager", scopes: ["dictionary:manage"]})

    %{
      source: source,
      review_client: review_client,
      review_token: review_token,
      manage_client: manage_client,
      manage_token: manage_token
    }
  end

  test "authenticates review and manage Bearer tokens with header auth disabled", %{
    source: source,
    review_token: review_token,
    manage_client: manage_client,
    manage_token: manage_token
  } do
    # Unauthenticated request returns 401
    unauth = get(build_conn(), ~p"/api/v1/admin/entries")
    assert %{"error" => %{"code" => "unauthorized"}} = json_response(unauth, 401)

    # Review token can read entries, but cannot create
    ok_list =
      build_conn()
      |> put_req_header("authorization", "Bearer #{review_token}")
      |> get(~p"/api/v1/admin/entries")

    assert %{"data" => _} = json_response(ok_list, 200)

    forbidden_create =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer #{review_token}")
      |> post(~p"/api/v1/admin/entries", %{
        entry_code: "sc-denied-1",
        lemma_text: "ᠠ",
        definition_text: "a",
        part_of_speech: "noun",
        source_id: source.id
      })

    assert %{"error" => %{"code" => "forbidden"}} = json_response(forbidden_create, 403)

    # Manage token creates an entry and records service client UUID as created_by
    created =
      build_conn()
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer #{manage_token}")
      |> post(~p"/api/v1/admin/entries", %{
        entry_code: "sc-created-1",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "horse",
        part_of_speech: "noun",
        source_id: source.id
      })

    assert %{"data" => %{"id" => entry_id}} = json_response(created, 201)
    assert Lexicon.get_entry!(entry_id).created_by == manage_client.id
  end

  test "rejects invalid or revoked Bearer token with 401 even when open_admin is enabled", %{
    manage_client: manage_client,
    manage_token: manage_token
  } do
    Application.put_env(:mdictionary, :open_admin, true)

    bad =
      build_conn()
      |> put_req_header("authorization", "Bearer invalid.token")
      |> get(~p"/api/v1/admin/entries")

    assert %{"error" => %{"code" => "invalid_token"}} = json_response(bad, 401)

    {:ok, _} = ServiceClients.revoke_client(manage_client.id)

    revoked =
      build_conn()
      |> put_req_header("authorization", "Bearer #{manage_token}")
      |> get(~p"/api/v1/admin/entries")

    assert %{"error" => %{"code" => "invalid_token"}} = json_response(revoked, 401)
  end

  defp restore_env(key, nil), do: Application.delete_env(:mdictionary, key)
  defp restore_env(key, value), do: Application.put_env(:mdictionary, key, value)
end
