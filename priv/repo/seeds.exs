# Seed parts of speech, a licensed source, and sample Traditional Mongolian entries.

alias Mdictionary.Lexicon
alias Mdictionary.Sources

noun = Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})
_verb = Lexicon.ensure_part_of_speech!("verb", %{label_en: "verb", label_mn: "ᠦᠢᠯᠡ ᠦᠭᠡ"})

_adj =
  Lexicon.ensure_part_of_speech!("adjective", %{label_en: "adjective", label_mn: "ᠲᠡᠮᠳᠡᠭ ᠦᠭᠡ"})

{:ok, source} =
  case Sources.list_sources() do
    [existing | _] ->
      {:ok, existing}

    [] ->
      Sources.create_source(%{
        name: "MDictionary Seed Lexicon",
        source_type: "internal",
        author: "Amjil",
        license_code: "CC-BY-4.0",
        license_url: "https://creativecommons.org/licenses/by/4.0/",
        commercial_use_allowed: true,
        modification_allowed: true,
        redistribution_allowed: true,
        attribution_required: true
      })
  end

samples = [
  %{
    entry_code: "seed-nom",
    lemma_text: "ᠨᠣᠮ",
    definition_text: "ᠨᠣᠮ ᠪᠢᠴᠢᠭ ᠪᠤᠶᠤ ᠮᠡᠳᠡᠯᠭᠡ",
    part_of_speech: "noun"
  },
  %{
    entry_code: "seed-mori",
    lemma_text: "ᠮᠣᠷᠢ",
    definition_text: "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ",
    part_of_speech: "noun"
  },
  %{
    entry_code: "seed-usun",
    lemma_text: "ᠤᠰᠤᠨ",
    definition_text: "ᠤᠰᠤᠨ ᠦᠨᠳᠦᠰᠦᠨ",
    part_of_speech: "noun"
  }
]

for sample <- samples do
  unless Mdictionary.Repo.get_by(Mdictionary.Lexicon.Entry, entry_code: sample.entry_code) do
    {:ok, entry} =
      Lexicon.create_entry(Map.put(sample, :source_id, source.id))

    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, entry} = Lexicon.approve_entry(entry)
    _ = Mdictionary.Search.Indexer.index_entry(entry.id)
  end
end

{:ok, indexed} = Mdictionary.Search.Indexer.rebuild_all()

IO.puts(
  "Seeded POS=#{noun.code}, source=#{source.name}, sample published entries ready (search docs=#{indexed})."
)
