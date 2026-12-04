defmodule MdictionaryWeb.Router do
  use MdictionaryWeb, :router

  import MdictionaryWeb.AdminAuth, only: [fetch_admin_session: 2, require_admin_scope: 2]

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {MdictionaryWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :admin_browser do
    plug :fetch_admin_session
    plug :require_admin_scope, "dictionary:review"
  end

  pipeline :api do
    plug MdictionaryWeb.Plugs.Cors
    plug :accepts, ["json"]
    plug MdictionaryWeb.Plugs.RateLimit, bucket: "public_api"
  end

  pipeline :api_admin do
    plug :accepts, ["json"]
    plug MdictionaryWeb.Plugs.AuthenticateServiceClient
    plug MdictionaryWeb.Plugs.RequireScope, "dictionary:manage"
  end

  pipeline :api_review do
    plug :accepts, ["json"]
    plug MdictionaryWeb.Plugs.AuthenticateServiceClient
    plug MdictionaryWeb.Plugs.RequireScope, "dictionary:review"
  end

  scope "/", MdictionaryWeb do
    pipe_through :browser

    live_session :public do
      live "/", Public.DictionaryLive, :index
      live "/entries/:id", Public.DictionaryLive, :show
    end

    # Admin sign-in with Mgl ID (OIDC Authorization Code + PKCE)
    get "/auth/mgl", MglAuthController, :start
    get "/oauth/callback", MglAuthController, :callback
    delete "/auth/logout", MglAuthController, :logout
  end

  scope "/admin", MdictionaryWeb do
    pipe_through [:browser, :admin_browser]

    live_session :admin_review,
      on_mount: [{MdictionaryWeb.AdminAuth, {:require_scope, "dictionary:review"}}] do
      live "/", Admin.DashboardLive
      live "/reviews", Admin.ReviewLive
    end

    live_session :admin_manage,
      on_mount: [{MdictionaryWeb.AdminAuth, {:require_scope, "dictionary:manage"}}] do
      live "/entries", Admin.EntryIndexLive
      live "/entries/new", Admin.EntryFormLive
      live "/entries/:id", Admin.EntryFormLive
      live "/imports", Admin.ImportIndexLive
      live "/imports/:id", Admin.ImportShowLive
      live "/sources", Admin.SourceIndexLive
      live "/quality", Admin.QualityLive
    end
  end

  scope "/api/v1", MdictionaryWeb.Api.V1 do
    pipe_through :api

    get "/lookup", LookupController, :lookup
    post "/lookup", LookupController, :lookup
    options "/lookup", LookupController, :options

    get "/search", SearchController, :index
    get "/morphology/lookup", MorphologyController, :lookup
    get "/entries/:id", EntryController, :show
    get "/entries/:id/relations", EntryController, :relations
  end

  # Review endpoints: accessible to both `dictionary:review` and `dictionary:manage`
  scope "/api/v1/admin", MdictionaryWeb.Api.V1.Admin do
    pipe_through :api_review

    get "/reviews", ReviewController, :index
    get "/entries", EntryController, :index
    get "/entries/:id", EntryController, :show
    get "/entries/:id/revisions", EntryController, :revisions
    post "/entries/:id/approve", EntryController, :approve
    post "/entries/:id/reject", EntryController, :reject
  end

  # Management endpoints: strictly require `dictionary:manage`
  scope "/api/v1/admin", MdictionaryWeb.Api.V1.Admin do
    pipe_through :api_admin

    post "/entries", EntryController, :create
    patch "/entries/:id", EntryController, :update
    post "/entries/:id/submit", EntryController, :submit

    get "/imports", ImportController, :index
    post "/imports", ImportController, :create
    get "/imports/:id", ImportController, :show
    post "/imports/:id/commit", ImportController, :commit
  end

  if Application.compile_env(:mdictionary, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: MdictionaryWeb.Telemetry
    end
  end
end
