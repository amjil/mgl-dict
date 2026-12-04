defmodule Mdictionary.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      MdictionaryWeb.Telemetry,
      Mdictionary.Repo,
      Mdictionary.RateLimiter,
      {Oban, Application.fetch_env!(:mdictionary, Oban)},
      {DNSCluster, query: Application.get_env(:mdictionary, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Mdictionary.PubSub},
      MdictionaryWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Mdictionary.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    MdictionaryWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
