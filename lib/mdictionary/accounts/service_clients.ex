defmodule Mdictionary.Accounts.ServiceClients do
  @moduledoc """
  Service client credential management and Bearer token authentication for `/api/v1/admin/*`.

  Tokens use the format `<client_key>.<secret>`, where `<secret>` is a 256-bit random
  value whose SHA-256 hex digest is stored in `service_clients.secret_hash`.
  """

  import Ecto.Query

  alias Mdictionary.Accounts.ServiceClient
  alias Mdictionary.Repo
  alias Mdictionary.Validators

  @doc """
  Creates a new active service client and returns `{:ok, client, raw_token}`.

  The returned `raw_token` is only shown once; only the SHA-256 hash of the secret is persisted.
  """
  def create_client(attrs) when is_map(attrs) do
    attrs = stringify_keys(attrs)
    client_key = Map.get(attrs, "client_key") || generate_client_key()
    secret = generate_secret()

    changeset =
      %ServiceClient{}
      |> ServiceClient.changeset(
        attrs
        |> Map.put("client_key", client_key)
        |> Map.put("secret_hash", hash_secret(secret))
      )

    case Repo.insert(changeset) do
      {:ok, client} -> {:ok, client, "#{client.client_key}.#{secret}"}
      {:error, changeset} -> {:error, changeset}
    end
  end

  @doc "Lists all service clients ordered by creation time descending."
  def list_clients do
    ServiceClient
    |> order_by([c], desc: c.inserted_at)
    |> Repo.all()
  end

  @doc "Revokes a service client by UUID, immediately invalidating its Bearer token."
  def revoke_client(id) do
    with {:ok, uuid} <- Validators.cast_uuid(id),
         %ServiceClient{} = client <- Repo.get(ServiceClient, uuid) do
      now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

      client
      |> Ecto.Changeset.change(active: false, revoked_at: now)
      |> Repo.update()
    else
      _ -> {:error, :not_found}
    end
  end

  @doc """
  Verifies a raw Bearer token (`<client_key>.<secret>`).

  Returns `{:ok, %ServiceClient{}}` for an active, unrevoked client with a matching secret,
  or `{:error, :invalid_token}`.
  """
  def authenticate_token(token) when is_binary(token) do
    with [client_key, secret] when client_key != "" and secret != "" <-
           String.split(String.trim(token), ".", parts: 2),
         %ServiceClient{active: true, revoked_at: nil} = client <-
           Repo.get_by(ServiceClient, client_key: client_key),
         true <- Plug.Crypto.secure_compare(client.secret_hash, hash_secret(secret)) do
      {:ok, client}
    else
      _ -> {:error, :invalid_token}
    end
  end

  def authenticate_token(_), do: {:error, :invalid_token}

  defp generate_client_key do
    "sc_" <> (:crypto.strong_rand_bytes(12) |> Base.url_encode64(padding: false))
  end

  defp generate_secret do
    :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
  end

  defp hash_secret(secret) do
    :crypto.hash(:sha256, secret) |> Base.encode16(case: :lower)
  end

  defp stringify_keys(attrs) do
    Map.new(attrs, fn
      {k, v} when is_atom(k) -> {Atom.to_string(k), v}
      {k, v} -> {to_string(k), v}
    end)
  end
end
