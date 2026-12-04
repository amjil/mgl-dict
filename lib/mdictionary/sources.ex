defmodule Mdictionary.Sources do
  @moduledoc """
  Lexicon sources and license tracking.
  """

  import Ecto.Query

  alias Mdictionary.Repo
  alias Mdictionary.Sources.LexiconSource

  def list_sources do
    LexiconSource
    |> order_by([s], asc: s.name)
    |> Repo.all()
  end

  def get_source!(id), do: Repo.get!(LexiconSource, id)

  def get_source(id) do
    with {:ok, uuid} <- Mdictionary.Validators.cast_uuid(id) do
      Repo.get(LexiconSource, uuid)
    else
      :error -> nil
    end
  end

  def create_source(attrs \\ %{}) do
    %LexiconSource{}
    |> LexiconSource.changeset(attrs)
    |> Repo.insert()
  end

  def update_source(%LexiconSource{} = source, attrs) do
    source
    |> LexiconSource.changeset(attrs)
    |> Repo.update()
  end

  def change_source(%LexiconSource{} = source, attrs \\ %{}) do
    LexiconSource.changeset(source, attrs)
  end

  def publishable_source?(source_id) when is_binary(source_id) do
    case get_source(source_id) do
      nil -> false
      source -> LexiconSource.publishable?(source)
    end
  end

  def publishable_source?(_), do: false
end
