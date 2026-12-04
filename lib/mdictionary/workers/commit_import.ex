defmodule Mdictionary.Workers.CommitImport do
  @moduledoc "Oban worker: commit valid import records into lexicon entries."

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
    submit? = Map.get(args, "submit_for_review", false) == true
    final_attempt? = attempt >= max_attempts

    case Imports.commit_batch(batch_id,
           actor_id: actor_id,
           submit_for_review: submit?,
           already_claimed: true,
           fail_on_exception: final_attempt?
         ) do
      {:ok, _batch} -> :ok
      {:error, :not_found} -> :ok
      {:error, :invalid_status} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end
