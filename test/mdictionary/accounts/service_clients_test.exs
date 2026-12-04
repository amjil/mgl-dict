defmodule Mdictionary.Accounts.ServiceClientsTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Accounts.ServiceClients

  test "creates, authenticates, and revokes a service client" do
    {:ok, client, token} =
      ServiceClients.create_client(%{
        name: "Xamt Bot",
        scopes: [" dictionary:review ", "", "dictionary:review"]
      })

    assert client.scopes == ["dictionary:review"]
    assert client.active == true
    assert is_nil(client.revoked_at)
    assert String.starts_with?(token, client.client_key <> ".")

    assert {:ok, authed} = ServiceClients.authenticate_token(token)
    assert authed.id == client.id

    assert {:error, :invalid_token} =
             ServiceClients.authenticate_token(client.client_key <> ".wrong-secret")

    assert {:error, :invalid_token} = ServiceClients.authenticate_token("malformed-no-dot")

    {:ok, revoked} = ServiceClients.revoke_client(client.id)
    assert revoked.active == false
    assert not is_nil(revoked.revoked_at)
    assert {:error, :invalid_token} = ServiceClients.authenticate_token(token)
  end

  test "rejects client_key containing dot separator" do
    assert {:error, changeset} =
             ServiceClients.create_client(%{
               name: "Bad Key",
               client_key: "bad.key",
               scopes: ["dictionary:review"]
             })

    assert errors_on(changeset)[:client_key]
  end
end
