# Seed parts of speech, a licensed source, and sample Traditional Mongolian entries.

alias Mdictionary.Lexicon
alias Mdictionary.Sources

noun = Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})
_verb = Lexicon.ensure_part_of_speech!("verb", %{label_en: "verb", label_mn: "ᠦᠢᠯᠡ ᠦᠭᠡ"})

_adj =
  Lexicon.ensure_part_of_speech!("adjective", %{label_en: "adjective", label_mn: "ᠲᠡᠮᠳᠡᠭ ᠦᠭᠡ"})

for {code, en, mn} <- [
      {"noun", "noun", "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"},
      {"verb", "verb", "ᠦᠢᠯᠡ ᠦᠭᠡ"},
      {"adjective", "adjective", "ᠲᠡᠮᠳᠡᠭ ᠦᠭᠡ"},
      {"adverb", "adverb", "ᠳᠠᠶᠢᠪᠤᠷ ᠦᠭᠡ"},
      {"particle", "particle", "ᠰᠤᠯᠠ ᠦᠭᠡ"},
      {"interjection", "interjection", "ᠠᠶᠠᠯᠭᠤ ᠦᠭᠡ"}
    ] do
  Lexicon.ensure_part_of_speech!(code, %{label_en: en, label_mn: mn})
end

for {code, en, mn} <- [
      {"pl", "plural", "ᠣᠯᠠᠨ ᠲᠣᠭ᠎ᠠ"},
      {"gen", "genitive", "ᠬᠠᠷᠢᠶᠠᠯᠠᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"},
      {"dat", "dative-locative", "ᠥᠭᠬᠦ ᠣᠷᠣᠰᠢᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"},
      {"acc", "accusative", "ᠵᠢᠭᠠᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"},
      {"abl", "ablative", "ᠭᠠᠷᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"},
      {"ins", "instrumental", "ᠦᠢᠯᠡᠳᠬᠦ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"},
      {"com", "comitative", "ᠬᠠᠮᠲᠤᠷᠠᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"},
      {"refl", "reflexive", "ᠡᠵᠡᠨ ᠳᠦ ᠬᠠᠮᠠᠭᠠᠲᠤ"}
    ] do
  Lexicon.ensure_grammatical_tag!(code, %{label_en: en, label_mn: mn})
end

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
