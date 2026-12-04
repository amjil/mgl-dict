defmodule Mdictionary.AdminBackendTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Audit
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Workers.RebuildSearchIndex

  test "Audit.list_logs_paginated filters by action and paginates" do
    for _ <- 1..3, do: Audit.log("entry.approved")
    Audit.log("entry.rejected")

    %{logs: [_], meta: meta} = Audit.list_logs_paginated(action: "entry.approved", per_page: 1)
    assert meta.total == 3
    assert meta.total_pages == 3
    assert meta.has_more

    %{logs: logs, meta: last} =
      Audit.list_logs_paginated(action: "entry.approved", per_page: 1, page: 3)

    assert length(logs) == 1
    refute last.has_more
  end

  test "Indexer.enqueue_rebuild_all is a singleton across actors" do
    {:ok, first} = Indexer.enqueue_rebuild_all(actor_id: Ecto.UUID.generate())
    {:ok, second} = Indexer.enqueue_rebuild_all(actor_id: Ecto.UUID.generate())

    assert second.conflict?
    assert first.id == second.id
    assert_enqueued(worker: RebuildSearchIndex)
  end

  test "Indexer.stats returns zero counts on an empty index" do
    assert %{indexed_entries: 0, document_count: 0} = Indexer.stats()
  end
end
