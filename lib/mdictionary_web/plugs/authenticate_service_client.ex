defmodule MdictionaryWeb.Plugs.AuthenticateServiceClient do
  @moduledoc """
  Authenticates `Authorization: Bearer <client_key>.<secret>` headers against `service_clients`.

  - If no `Authorization` header is present, passes `conn` through untouched so
    `RequireScope` can enforce `401 Unauthorized` (or dev/test fallback).
  - If an `Authorization` header is present but invalid, malformed, or revoked,
    halts immediately with `401 Unauthorized` (never falls through to `open_admin`).
  """

  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias Mdictionary.Accounts.ServiceClients

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    case get_req_header(conn, "authorization") do
      [] ->
        conn

      [header | _] ->
        with {:ok, token} <- extract_bearer(header),
             {:ok, client} <- ServiceClients.authenticate_token(token) do
          conn
          |> assign(:current_service_client, client)
          |> assign(:current_user_id, client.id)
          |> assign(:current_scopes, client.scopes)
        else
          _ ->
            conn
            |> put_status(:unauthorized)
            |> json(%{
              error: %{
                code: "invalid_token",
                message: "Invalid or revoked bearer token",
                details: %{}
              }
            })
            |> halt()
        end
    end
  end

  defp extract_bearer(header) when is_binary(header) do
    case String.split(String.trim(header), ~r/\s+/, parts: 2) do
      [scheme, token] when token != "" ->
        if String.downcase(scheme) == "bearer", do: {:ok, token}, else: :error

      _ ->
        :error
    end
  end
end
