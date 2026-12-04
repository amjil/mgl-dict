defmodule Mdictionary.MglId.Auth do
  @moduledoc "Orchestrates Mgl ID login after the authorization callback."

  require Logger

  alias Mdictionary.Accounts.{AdminGrants, AdminIdentities}
  alias Mdictionary.MglId
  alias Mdictionary.MglId.{Client, IdToken}

  @doc """
  Exchanges `code`, verifies the ID token against the stored transaction,
  resolves the admin scopes granted to the subject, and maps `(issuer, sub)`
  to a stable internal `AdminIdentity` UUID.

  Returns `{:ok, %{user_id: internal_uuid, username: name, scopes: scopes}}` or
  `{:error, reason}` (`:not_granted` when the subject has no admin role).
  """
  def complete_login(code, txn) when is_binary(code) and is_map(txn) do
    with {:ok, claims} <- authenticate(code, txn),
         {:ok, scopes} <- AdminGrants.scopes_for(claims["sub"]),
         {:ok, identity} <-
           AdminIdentities.upsert_from_oidc(%{
             issuer: MglId.issuer(),
             subject: claims["sub"],
             username: claims["preferred_username"],
             display_name: claims["name"]
           }) do
      Logger.info("auth.mgl.login.succeeded subject=#{subject_hash(claims["sub"])}")

      {:ok,
       %{
         user_id: identity.id,
         username: identity.username || identity.display_name,
         scopes: scopes
       }}
    else
      {:error, :not_granted} = error ->
        Logger.warning("auth.mgl.login.denied reason=not_granted")
        error

      {:error, reason} = error ->
        Logger.warning("auth.mgl.login.failed reason=#{inspect(reason)}")
        error
    end
  end

  defp authenticate(code, txn) do
    with {:ok, token_response} <- Client.exchange_code(code, txn),
         id_token when is_binary(id_token) <- Map.get(token_response, "id_token") do
      IdToken.verify(id_token, nonce: txn["nonce"])
    else
      nil -> {:error, :missing_id_token}
      {:error, _} = error -> error
    end
  end

  defp subject_hash(sub) when is_binary(sub),
    do: :crypto.hash(:sha256, sub) |> Base.encode16(case: :lower) |> binary_part(0, 16)

  defp subject_hash(_), do: nil
end
