defmodule Mdictionary.Workers.IndexEntry do
  @moduledoc "Oban worker that indexes one lexicon entry into search_documents."

  use Oban.Worker,
    queue: :search,
    max_attempts: 5,
    unique: [period: 60, keys: [:entry_id], states: [:available, :scheduled, :retryable]]

  alias Mdictionary.Search.Indexer

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"entry_id" => entry_id}}) do
    case Indexer.index_entry(entry_id) do
      {:ok, _count} -> :ok
      {:error, :not_found} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end
