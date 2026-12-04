defmodule Mdictionary.Workers.CleanupImportFiles do
  @moduledoc "Scheduled Oban worker that deletes expired uploaded import files from disk."

  use Oban.Worker,
    queue: :import,
    max_attempts: 3,
    unique: [
      period: 3600,
      fields: [:worker, :queue],
      states: [:available, :scheduled, :executing, :retryable]
    ]

  alias Mdictionary.Imports

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    default_days = Application.get_env(:mdictionary, :import_file_retention_days, 7)

    retention_days =
      case Map.get(args, "retention_days") do
        n when is_integer(n) and n >= 0 -> n
        _ -> default_days
      end

    {:ok, _stats} = Imports.cleanup_expired_files(retention_days: retention_days)
    :ok
  end
end
