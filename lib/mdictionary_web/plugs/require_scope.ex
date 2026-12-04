defmodule MdictionaryWeb.Plugs.RequireScope do
  @moduledoc """
  Requires a dictionary API scope.

  Returns `401 Unauthorized` when no identity/scopes are present, and `403 Forbidden`
  when an authenticated caller lacks the required scope.

  Open-admin bypass is only available outside `:prod` when `:open_admin` is explicitly
  enabled and the request carries no auth credentials at all.
  """

  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias Mdictionary.Accounts.AuthAdapter

  # Compile-time constant (safe in releases).
  @env Mix.env()

  @impl Plug
  def init(scope) when is_binary(scope) and scope != "", do: scope

  @impl Plug
  def call(conn, scope) do
    case AuthAdapter.authorize(conn, scope) do
      :ok ->
        conn

      {:error, :forbidden} ->
        cond do
          open_admin?(conn) ->
            conn

          not AuthAdapter.authenticated?(conn) ->
            conn
            |> put_status(:unauthorized)
            |> json(%{
              error: %{
                code: "unauthorized",
                message: "Authentication required",
                details: %{}
              }
            })
            |> halt()

          true ->
            conn
            |> put_status(:forbidden)
            |> json(%{
              error: %{
                code: "forbidden",
                message: "Missing required scope: #{scope}",
                details: %{scope: scope}
              }
            })
            |> halt()
        end
    end
  end

  # Never allow open admin in :prod releases regardless of runtime env vars.
  defp open_admin?(conn) do
    @env != :prod and
      Application.get_env(:mdictionary, :open_admin, false) and
      not AuthAdapter.authenticated?(conn)
  end
end
