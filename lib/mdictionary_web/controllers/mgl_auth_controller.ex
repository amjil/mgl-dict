defmodule MdictionaryWeb.MglAuthController do
  @moduledoc """
  Admin sign-in with Mgl ID (OIDC Authorization Code + PKCE).

  On success the signed session receives `"current_user_id"` (the Mgl ID `sub`),
  `"current_scopes"` (from `Mdictionary.Accounts.AdminGrants`) and `"current_username"`,
  which `MdictionaryWeb.AdminAuth` already consumes.

  Failures render a terminal page instead of redirecting back into `/admin`, so a
  signed-in-but-not-granted user can never bounce between `/admin` and `/auth/mgl`.
  """
  use MdictionaryWeb, :controller

  require Logger

  alias Mdictionary.MglId
  alias Mdictionary.MglId.{Auth, Client, Transactions}

  @default_return "/admin"

  @doc "Starts the login: stores a transaction in the session and redirects to Mgl ID."
  def start(conn, params) do
    return_to = safe_path(params["return_to"])

    if MglId.enabled?() do
      case Client.authorize_url(return_to: return_to) do
        {:ok, url, txn} ->
          conn
          |> Transactions.put(txn)
          |> redirect(external: url)

        {:error, reason} ->
          Logger.warning("mgl_id authorize failed reason=#{inspect(reason)}")
          error_page(conn, 503, "Mgl ID is unavailable. Please try again later.")
      end
    else
      error_page(conn, 503, "Mgl ID sign-in is not configured.")
    end
  end

  @doc "Handles the redirect back from Mgl ID."
  def callback(conn, %{"error" => error} = params) do
    {conn, _return_to} = take_return_to(conn, params["state"])
    Logger.info("mgl_id callback error=#{inspect(error)}")
    error_page(conn, 401, "Sign-in with Mgl ID was cancelled or denied.")
  end

  def callback(conn, %{"code" => code, "state" => state})
      when is_binary(code) and is_binary(state) do
    if MglId.enabled?() do
      {conn, result} = Transactions.take(conn, state)

      case result do
        {:ok, txn} -> finish(conn, code, txn)
        {:error, _} -> error_page(conn, 400, "Your sign-in session expired. Please try again.")
      end
    else
      error_page(conn, 503, "Mgl ID sign-in is not configured.")
    end
  end

  def callback(conn, _params), do: error_page(conn, 400, "Invalid sign-in response.")

  @doc "Ends the local admin session."
  def logout(conn, _params) do
    conn
    |> configure_session(drop: true)
    |> redirect(to: "/")
  end

  defp finish(conn, code, txn) do
    return_to = safe_path(txn["return_to"])

    case Auth.complete_login(code, txn) do
      {:ok, %{user_id: user_id, username: username, scopes: scopes}} ->
        conn
        |> configure_session(renew: true)
        |> clear_session()
        |> put_session("current_user_id", user_id)
        |> put_session("current_scopes", scopes)
        |> put_session("current_username", username)
        |> redirect(to: return_to)

      {:error, :not_granted} ->
        error_page(conn, 403, "This account is not allowed to use the dictionary admin.")

      {:error, _reason} ->
        error_page(conn, 401, "Sign-in with Mgl ID failed. Please try again.")
    end
  end

  defp take_return_to(conn, state) do
    case Transactions.take(conn, state) do
      {conn, {:ok, txn}} -> {conn, safe_path(txn["return_to"])}
      {conn, _} -> {conn, @default_return}
    end
  end

  defp error_page(conn, status, message) do
    body = """
    <!doctype html>
    <html lang="en">
      <head><meta charset="utf-8"><title>Sign-in</title></head>
      <body style="font-family: system-ui, sans-serif; max-width: 32rem; margin: 4rem auto; padding: 0 1rem;">
        <p>#{Plug.HTML.html_escape(message)}</p>
        <p><a href="/auth/mgl">Sign in with Mgl ID</a> · <a href="/">ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ</a></p>
      </body>
    </html>
    """

    conn
    |> put_resp_content_type("text/html")
    |> send_resp(status, body)
  end

  # Only same-site absolute paths; anything else falls back to the admin home.
  @max_return 2_000

  defp safe_path(path) when is_binary(path) do
    trimmed = String.trim(path)

    if byte_size(trimmed) <= @max_return and local_path?(trimmed) and
         local_path?(decode(trimmed)) do
      trimmed
    else
      @default_return
    end
  end

  defp safe_path(_), do: @default_return

  defp local_path?(path) do
    uri = URI.parse(path)

    is_nil(uri.scheme) and is_nil(uri.host) and String.starts_with?(path, "/") and
      not String.starts_with?(path, "//") and
      not String.contains?(path, ["\\", "\r", "\n", "\t", "\0"]) and
      not Enum.any?(String.split(path, "/"), &(hd(String.split(&1, "?")) == ".."))
  end

  defp decode(path) do
    URI.decode(path)
  rescue
    ArgumentError -> path
  end
end
