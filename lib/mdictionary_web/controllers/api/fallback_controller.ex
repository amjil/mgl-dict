defmodule MdictionaryWeb.Api.FallbackController do
  use MdictionaryWeb, :controller

  def call(conn, {:error, %Ecto.Changeset{} = changeset}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{
      error: %{
        code: "validation_error",
        message: "Validation failed",
        details: translate_errors(changeset)
      }
    })
  end

  def call(conn, {:error, :not_found}) do
    conn
    |> put_status(:not_found)
    |> json(%{
      error: %{code: "entry_not_found", message: "Entry not found", details: %{}}
    })
  end

  def call(conn, {:error, :invalid_status}) do
    conn
    |> put_status(:conflict)
    |> json(%{
      error: %{
        code: "invalid_status",
        message: "Resource is not in a valid status for this action",
        details: %{}
      }
    })
  end

  def call(conn, {:error, :missing_or_invalid_source}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{
      error: %{
        code: "missing_or_invalid_source",
        message: "Publish requires a source with a clear license",
        details: %{}
      }
    })
  end

  def call(conn, {:error, {:quality_failed, issues}}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{
      error: %{
        code: "quality_failed",
        message: "Entry failed quality checks",
        details: %{issues: issues}
      }
    })
  end

  def call(conn, {:error, :unsupported_format}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{
        code: "unsupported_format",
        message: "Supported formats: csv, json, jsonl",
        details: %{}
      }
    })
  end

  def call(conn, {:error, :empty_file}) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: %{code: "empty_file", message: "Import file is empty", details: %{}}})
  end

  def call(conn, {:error, :file_too_large}) do
    conn
    |> put_status(:request_entity_too_large)
    |> json(%{
      error: %{code: "file_too_large", message: "Import file exceeds 5MB", details: %{}}
    })
  end

  def call(conn, {:error, :missing_source}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{
      error: %{code: "missing_source", message: "Source is required", details: %{}}
    })
  end

  def call(conn, {:error, :empty}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{code: "invalid_query", message: "Query text is empty", details: %{}}
    })
  end

  def call(conn, {:error, :too_long}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{code: "invalid_query", message: "Query text is too long", details: %{}}
    })
  end

  def call(conn, {:error, :invalid_match}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{
        code: "invalid_match",
        message: "Supported match modes: auto, exact, prefix",
        details: %{}
      }
    })
  end

  def call(conn, {:error, :invalid_cursor}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{code: "invalid_cursor", message: "Invalid pagination cursor", details: %{}}
    })
  end

  def call(conn, {:error, :forbidden}) do
    conn
    |> put_status(:forbidden)
    |> json(%{error: %{code: "forbidden", message: "Forbidden", details: %{}}})
  end

  def call(conn, {:error, :invalid_status_filter}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{
        code: "invalid_status_filter",
        message: "Unknown status filter",
        details: %{}
      }
    })
  end

  def call(conn, {:error, :invalid_control}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{
        code: "invalid_query",
        message: "Query contains invalid control characters",
        details: %{}
      }
    })
  end

  def call(conn, {:error, :invalid_script}) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{
        code: "invalid_script",
        message: "Supported scripts: auto, Mong, Cyrl, Latn",
        details: %{}
      }
    })
  end

  def call(conn, {:error, reason}) when is_atom(reason) do
    conn
    |> put_status(:bad_request)
    |> json(%{
      error: %{code: Atom.to_string(reason), message: "Request failed", details: %{}}
    })
  end

  defp translate_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
