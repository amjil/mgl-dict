defmodule MdictionaryWeb.Api.V1.Admin.ReviewController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.ReviewTask

  import MdictionaryWeb.Api.AdminParams

  def index(conn, params) do
    status = params |> Map.get("status") |> then(&if(&1 in [nil, ""], do: "pending", else: &1))
    page = params |> Map.get("page", "1") |> parse_positive_int(1)
    per_page = params |> Map.get("per_page", "50") |> parse_positive_int(50)

    with :ok <- validate_status_filter(status, ReviewTask.statuses()) do
      %{tasks: tasks, meta: meta} =
        Lexicon.list_review_tasks_paginated(
          status: status,
          page: page,
          per_page: per_page
        )

      json(conn, %{
        data:
          Enum.map(tasks, fn t ->
            primary = Lexicon.primary_lemma(t.entry)

            %{
              id: t.id,
              status: t.status,
              entry_id: t.entry_id,
              entry_code: t.entry.entry_code,
              lemma: primary && primary.lemma_text,
              review_comment: t.review_comment,
              created_at: t.inserted_at
            }
          end),
        meta: meta
      })
    end
  end
end
