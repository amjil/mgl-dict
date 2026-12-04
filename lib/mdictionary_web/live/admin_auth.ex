defmodule MdictionaryWeb.AdminAuth do
  @moduledoc """
  Authentication and scope authorization for `/admin` browser routes and LiveViews.

  Provides both:
  - A Plug (`require_admin_scope/2`) for initial HTTP requests before LiveView mount.
  - A LiveView `on_mount/4` hook (`{:require_scope, scope}`) enforced on every
    mount and live navigation inside `live_session`.

  Expects upstream authentication (e.g. mgl-id OAuth2 callback) to store
  `"current_user_id"` (UUID string) and `"current_scopes"` (list of scope strings)
  in the signed Phoenix session.
  """

  import Plug.Conn

  alias Mdictionary.Accounts.AuthAdapter

  # Compile-time constant (safe in releases).
  @env Mix.env()

  ## HTTP Plug (runs in router pipeline before LiveView dead render)

  def fetch_admin_session(conn, _opts) do
    user_id = conn |> get_session("current_user_id") |> AuthAdapter.cast_uuid()
    scopes = conn |> get_session("current_scopes") |> AuthAdapter.normalize_scopes()

    conn
    |> assign(:current_user_id, user_id)
    |> assign(:current_scopes, scopes)
  end

  def require_admin_scope(conn, required_scope) when is_binary(required_scope) do
    user_id = conn.assigns[:current_user_id]
    scopes = conn.assigns[:current_scopes] || []

    case evaluate_access(user_id, scopes, required_scope) do
      {:ok, _resolved_user_id, _resolved_scopes} ->
        conn

      {:error, :unauthorized} ->
        handle_http_unauthorized(conn)

      {:error, :forbidden} ->
        conn
        |> render_status_page(403, :forbidden, "ᠵᠠᠰᠠᠭᠤᠷᠢ ᠳᠤ ᠨᠡᠪᠲᠡᠷᠡᠬᠦ ᠡᠷᠬᠡ ᠬᠦᠷᠦᠯᠴᠡᠬᠦ ᠦᠭᠡᠢ")
        |> halt()
    end
  end

  ## LiveView on_mount hook

  def on_mount({:require_scope, required_scope}, _params, session, socket)
      when is_binary(required_scope) do
    user_id = session |> Map.get("current_user_id") |> AuthAdapter.cast_uuid()
    scopes = session |> Map.get("current_scopes") |> AuthAdapter.normalize_scopes()

    case evaluate_access(user_id, scopes, required_scope) do
      {:ok, resolved_user_id, resolved_scopes} ->
        {:cont,
         Phoenix.Component.assign(socket,
           current_user_id: resolved_user_id,
           current_scopes: resolved_scopes
         )}

      {:error, :unauthorized} ->
        {:halt, redirect_live_unauthorized(socket)}

      {:error, :forbidden} ->
        {:halt,
         socket
         |> Phoenix.LiveView.put_flash(:error, "ᠡᠷᠬᠡ ᠬᠦᠷᠦᠯᠴᠡᠬᠦ ᠦᠭᠡᠢ")
         |> Phoenix.LiveView.redirect(to: "/admin")}
    end
  end

  ## Shared policy

  defp evaluate_access(user_id, scopes, required_scope) do
    cond do
      AuthAdapter.authorize_scopes(scopes, required_scope) == :ok ->
        {:ok, user_id, scopes}

      open_admin?(user_id, scopes) ->
        {:ok, nil, ["dictionary:manage"]}

      is_nil(user_id) and scopes == [] ->
        {:error, :unauthorized}

      true ->
        {:error, :forbidden}
    end
  end

  # Never allow open admin in :prod releases.
  defp open_admin?(nil, []) do
    @env != :prod and Application.get_env(:mdictionary, :open_admin, false)
  end

  defp open_admin?(_, _), do: false

  defp handle_http_unauthorized(conn) do
    case Application.get_env(:mdictionary, :admin_login_url) do
      url when is_binary(url) and url != "" ->
        conn
        |> Phoenix.Controller.redirect(to_redirect_opt(with_return_to(url, conn)))
        |> halt()

      _ ->
        conn
        |> render_status_page(401, :unauthorized, "ᠵᠠᠰᠠᠭᠤᠷᠢ ᠳᠤ ᠨᠡᠪᠲᠡᠷᠡᠬᠦ ᠬᠡᠷᠡᠭᠲᠡᠢ")
        |> halt()
    end
  end

  @doc "Renders a standalone vertical-lr Traditional Mongolian auth/status page."
  def render_status_page(conn, status, code, message, opts \\ []) do
    show_login? = Keyword.get(opts, :show_login?, false)
    safe_msg = message |> Plug.HTML.html_escape()
    safe_code = code |> to_string() |> Plug.HTML.html_escape()

    login_link =
      if show_login? do
        ~s(<a href="/auth/mgl" class="mn-btn mn-btn-primary">Mgl ID ᠢᠶᠡᠷ ᠨᠡᠪᠲᠡᠷᠡᠬᠦ</a>)
      else
        ""
      end

    body = """
    <!DOCTYPE html>
    <html lang="mn-Mong">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ</title>
        <link rel="stylesheet" href="/assets/css/app.css" />
      </head>
      <body class="mn-auth-body">
        <main class="mn-surface mn-auth-surface" data-auth-error="#{safe_code}">
          <section class="mn-panel mn-auth-card">
            <div class="pub-brand-mark" aria-hidden="true">ᠮ</div>
            <h1 class="mn-h1">ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ</h1>
            <p class="mn-auth-msg">#{safe_msg}</p>
            <div class="mn-admin-actions">
              #{login_link}
              <a href="/" class="mn-btn">ᠲᠣᠯᠢ ᠳᠤ ᠪᠤᠴᠠᠬᠤ</a>
            </div>
          </section>
        </main>
      </body>
    </html>
    """

    conn
    |> put_resp_content_type("text/html")
    |> send_resp(status, body)
  end

  defp redirect_live_unauthorized(socket) do
    case Application.get_env(:mdictionary, :admin_login_url) do
      url when is_binary(url) and url != "" ->
        Phoenix.LiveView.redirect(socket, to_redirect_opt(url))

      _ ->
        socket
        |> Phoenix.LiveView.put_flash(:error, "ᠨᠡᠪᠲᠡᠷᠡᠬᠦ ᠬᠡᠷᠡᠭᠲᠡᠢ")
        |> Phoenix.LiveView.redirect(to: "/")
    end
  end

  # For internal login paths (e.g. "/auth/mgl"), carry the originally requested page along
  # so the admin lands back on it after signing in.
  defp with_return_to("/" <> _ = url, conn) do
    return_path =
      case conn.query_string do
        "" -> conn.request_path
        query -> conn.request_path <> "?" <> query
      end

    separator = if String.contains?(url, "?"), do: "&", else: "?"
    url <> separator <> "return_to=" <> URI.encode_www_form(return_path)
  end

  defp with_return_to(url, _conn), do: url

  defp to_redirect_opt("http://" <> _ = url), do: [external: url]
  defp to_redirect_opt("https://" <> _ = url), do: [external: url]
  defp to_redirect_opt(path), do: [to: path]
end
