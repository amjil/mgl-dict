defmodule Mdictionary.Validators do
  @moduledoc """
  Shared input validation helpers: strict 36-character textual UUID casting
  and safe HTTP(S) URL scheme validation.
  """

  import Ecto.Changeset

  @allowed_url_schemes ~w(http https)

  @doc """
  Strictly casts a canonical 36-character textual UUID string.

  Unlike raw `Ecto.UUID.cast/1`, arbitrary 16-byte binaries are rejected.
  """
  def cast_uuid(value) when is_binary(value) do
    trimmed = String.trim(value)

    with 36 <- byte_size(trimmed),
         {:ok, uuid} <- Ecto.UUID.cast(trimmed) do
      {:ok, uuid}
    else
      _ -> :error
    end
  end

  def cast_uuid(_), do: :error

  @doc "Returns the normalized UUID string or `nil` if malformed."
  def normalize_uuid(value) do
    case cast_uuid(value) do
      {:ok, uuid} -> uuid
      :error -> nil
    end
  end

  @doc "Validates that an optional URL field uses an `http://` or `https://` scheme with a host."
  def validate_http_url(changeset, field) when is_atom(field) do
    validate_change(changeset, field, fn ^field, value ->
      trimmed = if is_binary(value), do: String.trim(value), else: ""

      cond do
        trimmed == "" ->
          []

        valid_http_url?(trimmed) ->
          []

        true ->
          [{field, "must be a valid http:// or https:// URL"}]
      end
    end)
  end

  defp valid_http_url?(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host}
      when is_binary(scheme) and is_binary(host) and host != "" ->
        String.downcase(scheme) in @allowed_url_schemes

      _ ->
        false
    end
  end
end
