defmodule Mdictionary.Audit do
  @moduledoc "Admin operation audit trail."

  import Ecto.Query

  alias Mdictionary.Audit.AuditLog
  alias Mdictionary.Repo

  def log(action, opts \\ []) when is_binary(action) do
    attrs = %{
      action: action,
      actor_id: Keyword.get(opts, :actor_id),
      actor_type: Keyword.get(opts, :actor_type, "user"),
      resource_type: Keyword.get(opts, :resource_type),
      resource_id: Keyword.get(opts, :resource_id),
      metadata: Keyword.get(opts, :metadata, %{})
    }

    %AuditLog{}
    |> AuditLog.changeset(attrs)
    |> Repo.insert()
  end

  def list_logs(opts \\ []) do
    limit = Keyword.get(opts, :limit, 100)

    AuditLog
    |> order_by([l], desc: l.inserted_at)
    |> limit(^limit)
    |> Repo.all()
  end

  def list_logs_paginated(opts \\ []) do
    page = max(Keyword.get(opts, :page, 1), 1)
    per_page = opts |> Keyword.get(:per_page, 30) |> min(100) |> max(1)
    action = Keyword.get(opts, :action)
    offset = (page - 1) * per_page

    base =
      AuditLog
      |> then(fn q ->
        if is_binary(action) and action != "",
          do: where(q, [l], l.action == ^action),
          else: q
      end)

    total = Repo.aggregate(base, :count)

    rows =
      base
      |> order_by([l], desc: l.inserted_at, asc: l.id)
      |> limit(^(per_page + 1))
      |> offset(^offset)
      |> Repo.all()

    has_more = length(rows) > per_page
    logs = Enum.take(rows, per_page)

    %{
      logs: logs,
      meta: %{
        page: page,
        per_page: per_page,
        total: total,
        total_pages: max(ceil(total / per_page), 1),
        has_more: has_more
      }
    }
  end

  def list_for_resource(resource_type, resource_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 50)

    AuditLog
    |> where([l], l.resource_type == ^resource_type and l.resource_id == ^resource_id)
    |> order_by([l], desc: l.inserted_at)
    |> limit(^limit)
    |> Repo.all()
  end
end
