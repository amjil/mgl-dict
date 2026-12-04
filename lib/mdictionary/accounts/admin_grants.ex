defmodule Mdictionary.Accounts.AdminGrants do
  @moduledoc """
  Maps a verified Mgl ID subject (`sub`) to dictionary admin scopes.

  mgl-id only authenticates people; it does not carry dictionary roles. Which
  subjects may use `/admin`, and with what role, is decided locally:

      config :mdictionary, :mgl_id_admins, %{"<sub>" => "manage", "<sub2>" => "review"}

  or at runtime `MGL_ID_ADMINS="<sub>:manage,<sub2>:review"`.

  Roles:

    * `manage` - `dictionary:manage` (implies review)
    * `review` - `dictionary:review`

  A subject without a grant is rejected; there is no default access.
  """

  @role_scopes %{
    "manage" => ["dictionary:manage"],
    "review" => ["dictionary:review"]
  }

  @doc "Returns `{:ok, scopes}` for a granted subject or `{:error, :not_granted}`."
  def scopes_for(sub) when is_binary(sub) do
    case Map.get(grants(), sub) do
      nil -> {:error, :not_granted}
      role -> role |> List.wrap() |> Enum.flat_map(&role_scopes/1) |> to_result()
    end
  end

  def scopes_for(_), do: {:error, :not_granted}

  @doc "Parses `\"sub:role,sub:role\"` into a `%{sub => role}` map. Unknown roles are dropped."
  def parse(raw) when is_binary(raw) do
    raw
    |> String.split(",", trim: true)
    |> Enum.flat_map(fn pair ->
      case pair |> String.trim() |> String.split(":", parts: 2) do
        [sub, role] when sub != "" ->
          role = String.trim(role)
          if Map.has_key?(@role_scopes, role), do: [{String.trim(sub), role}], else: []

        _ ->
          []
      end
    end)
    |> Map.new()
  end

  def parse(_), do: %{}

  defp grants, do: Application.get_env(:mdictionary, :mgl_id_admins, %{}) |> Map.new()

  defp role_scopes(role), do: Map.get(@role_scopes, to_string(role), [])

  defp to_result([]), do: {:error, :not_granted}
  defp to_result(scopes), do: {:ok, Enum.uniq(scopes)}
end
