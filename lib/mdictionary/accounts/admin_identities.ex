defmodule Mdictionary.Accounts.AdminIdentities do
  @moduledoc """
  Maps external OIDC `(issuer, subject)` identities to stable internal UUIDs
  used by `created_by`, `updated_by`, `reviewed_by`, and `audit_logs.actor_id`.
  """

  import Ecto.Query

  alias Mdictionary.Accounts.AdminIdentity
  alias Mdictionary.Repo
  alias Mdictionary.Validators

  @doc """
  Atomically finds or creates an `AdminIdentity` for `{issuer, subject}` and
  updates profile fields and `last_login_at`.
  """
  def upsert_from_oidc(attrs) when is_map(attrs) do
    issuer = normalize_issuer(Map.get(attrs, :issuer) || Map.get(attrs, "issuer"))
    subject = blank_nil(Map.get(attrs, :subject) || Map.get(attrs, "subject"))
    username = blank_nil(Map.get(attrs, :username) || Map.get(attrs, "username"))
    display_name = blank_nil(Map.get(attrs, :display_name) || Map.get(attrs, "display_name"))
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    changeset =
      AdminIdentity.changeset(%AdminIdentity{}, %{
        issuer: issuer,
        subject: subject,
        username: username,
        display_name: display_name,
        last_login_at: now
      })

    Repo.insert(changeset,
      on_conflict: [
        set: [
          username: username,
          display_name: display_name,
          last_login_at: now,
          updated_at: now
        ]
      ],
      conflict_target: [:issuer, :subject],
      returning: true
    )
  end

  @doc "Fetches an admin identity by external `{issuer, subject}` pair."
  def get_by_oidc(issuer, subject) when is_binary(issuer) and is_binary(subject) do
    Repo.get_by(AdminIdentity, issuer: normalize_issuer(issuer), subject: String.trim(subject))
  end

  def get_by_oidc(_, _), do: nil

  @doc """
  Batch-resolves a list of internal actor UUIDs to `%{uuid => label}` for audit displays.
  """
  def actor_labels(actor_ids) when is_list(actor_ids) do
    uuids =
      actor_ids
      |> Enum.map(&Validators.normalize_uuid/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    case uuids do
      [] ->
        %{}

      _ ->
        from(i in AdminIdentity,
          where: i.id in ^uuids,
          select: {i.id, i.username, i.display_name}
        )
        |> Repo.all()
        |> Enum.reduce(%{}, fn {id, username, display_name}, acc ->
          case blank_nil(username) || blank_nil(display_name) do
            nil -> acc
            label -> Map.put(acc, id, label)
          end
        end)
    end
  end

  def actor_labels(_), do: %{}

  defp normalize_issuer(val) when is_binary(val) do
    val |> String.trim() |> String.trim_trailing("/") |> blank_nil()
  end

  defp normalize_issuer(_), do: nil

  defp blank_nil(val) when is_binary(val) do
    case String.trim(val) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp blank_nil(_), do: nil
end
