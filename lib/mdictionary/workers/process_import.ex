defmodule Mdictionary.Workers.ProcessImport do
  @moduledoc "Oban worker: parse and validate an import batch."

  use Oban.Worker,
    queue: :import,
    max_attempts: 3,
    unique: [period: 60, keys: [:batch_id], states: [:available, :scheduled, :retryable]]

  alias Mdictionary.Imports

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"batch_id" => batch_id} = args,
        attempt: attempt,
        max_attempts: max_attempts
      }) do
    actor_id = Map.get(args, "actor_id")
    final_attempt? = attempt >= max_attempts

    case Imports.process_batch(batch_id,
           actor_id: actor_id,
           allow_validating: attempt > 1,
           fail_on_exception: final_attempt?
         ) do
      {:ok, _batch} -> :ok
      {:error, :not_found} -> :ok
      {:error, :invalid_status} -> :ok
      {:error, {:permanent, reason}} -> {:discard, reason}
      {:error, reason} -> {:error, reason}
    end
  end
end
