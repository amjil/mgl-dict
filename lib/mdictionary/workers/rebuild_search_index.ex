defmodule Mdictionary.Workers.RebuildSearchIndex do
  @moduledoc "Oban singleton worker that rebuilds all `search_documents`."

  # `fields: [:worker, :queue]` ignores args so concurrent requests from
  # different actors still collapse into one full rebuild.
  use Oban.Worker,
    queue: :search,
    max_attempts: 3,
    unique: [
      period: 120,
      fields: [:worker, :queue],
      states: [:available, :scheduled, :executing, :retryable]
    ]

  alias Mdictionary.Audit
  alias Mdictionary.Search.Indexer

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    actor_id = Map.get(args, "actor_id")

    case Indexer.rebuild_all() do
      {:ok, total_docs} ->
        _ =
          Audit.log("search.index_rebuilt",
            actor_id: actor_id,
            resource_type: "search_index",
            metadata: %{documents: total_docs}
          )

        Phoenix.PubSub.broadcast(
          Mdictionary.PubSub,
          Indexer.topic(),
          {:search_index_rebuilt, Indexer.stats()}
        )

        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
