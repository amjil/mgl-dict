defmodule Mdictionary.Repo.Migrations.AddLexiconP2EtymologyFields do
  use Ecto.Migration

  def change do
    alter table(:etymologies) do
      add :origin_language_code, :string, size: 16
      add :origin_text, :text
    end
  end
end
