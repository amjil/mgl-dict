defmodule Mdictionary.Repo do
  use Ecto.Repo,
    otp_app: :mdictionary,
    adapter: Ecto.Adapters.Postgres
end
