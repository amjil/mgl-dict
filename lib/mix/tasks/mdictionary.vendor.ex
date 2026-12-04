defmodule Mix.Tasks.Mdictionary.Vendor do
  @moduledoc """
  Copies sibling front-end packages into `assets/vendor` and fonts into `priv/static/fonts`.

  Packages:

    * `mgl-common-ui` — JS/CSS from `mgl-common-ui.js`
    * `mgl-web-ime` — JS/CSS/font from `mgl-web-ime.js`

  Source resolution (first match):

    1. env var `MGL_COMMON_UI_PATH` / `MGL_WEB_IME_PATH`
    2. `:mdictionary` application config `:mgl_common_ui_path` / `:mgl_web_ime_path`
    3. sibling checkout at `../../js/<package>.js` relative to this app

  If a source is missing, the existing vendor copy is kept so CI/deploy
  does not depend on sibling checkouts.
  """
  use Mix.Task

  @shortdoc "Vendor sibling JS packages (mgl-common-ui, mgl-web-ime) into assets/vendor"

  @packages ~w(mgl-common-ui mgl-web-ime)

  @impl Mix.Task
  def run(args) do
    selected =
      case args do
        [] -> @packages
        names -> Enum.map(names, &normalize_name/1)
      end

    Enum.each(selected, &vendor_package!/1)
  end

  defp normalize_name(name) when name in @packages, do: name

  defp normalize_name(name) do
    Mix.raise(
      "Unknown vendor package #{inspect(name)}. Expected one of: #{Enum.join(@packages, ", ")}"
    )
  end

  defp vendor_package!("mgl-common-ui") do
    dest = Path.expand("assets/vendor/mgl-common-ui")
    src = resolve_source(:mgl_common_ui_path, "MGL_COMMON_UI_PATH", "mgl-common-ui.js")

    with_source(src, dest, "mgl-common-ui", fn root ->
      File.rm_rf!(dest)
      File.mkdir_p!(dest)
      copy_tree!(Path.join(root, "src"), dest)
      File.cp!(Path.join(root, "styles/mgl-common-ui.css"), Path.join(dest, "mgl-common-ui.css"))
      Mix.shell().info("Vendored mgl-common-ui from #{root}")
    end)
  end

  defp vendor_package!("mgl-web-ime") do
    dest = Path.expand("assets/vendor/mgl-web-ime")
    src = resolve_source(:mgl_web_ime_path, "MGL_WEB_IME_PATH", "mgl-web-ime.js")

    with_source(src, dest, "mgl-web-ime", fn root ->
      File.rm_rf!(dest)
      File.mkdir_p!(dest)
      copy_tree!(Path.join(root, "src"), dest)

      css =
        ~w(ime.css desktop.css mobile.css)
        |> Enum.map_join("\n", fn name ->
          File.read!(Path.join([root, "styles", name]))
        end)

      File.write!(Path.join(dest, "mgl-web-ime.css"), css)

      font_src = Path.join(root, "fonts/OyunQaganTig.ttf")

      if File.regular?(font_src) do
        font_dir = Path.expand("priv/static/fonts")
        File.mkdir_p!(font_dir)
        File.cp!(font_src, Path.join(font_dir, "OyunQaganTig.ttf"))
      end

      Mix.shell().info("Vendored mgl-web-ime from #{root}")
    end)
  end

  defp with_source(src, dest, label, fun) do
    cond do
      is_binary(src) and File.dir?(src) ->
        fun.(src)

      exists?(dest) ->
        Mix.shell().info("Keeping #{dest} (#{label} source not found)")

      true ->
        Mix.raise("""
        #{label} not found. Set MGL_COMMON_UI_PATH / MGL_WEB_IME_PATH or clone it next to this app
        (expected under projects/js/<package>.js).
        """)
    end
  end

  defp resolve_source(config_key, env_key, sibling_name) do
    # mdictionary_server lives under projects/elixir/mgl-dict/
    System.get_env(env_key) ||
      Application.get_env(:mdictionary, config_key) ||
      Path.expand("../../../js/#{sibling_name}", Path.dirname(Mix.Project.project_file()))
  end

  defp exists?(path) do
    case File.ls(path) do
      {:ok, [_ | _]} -> true
      {:ok, []} -> false
      {:error, _} -> File.regular?(path)
    end
  end

  defp copy_tree!(from, to) do
    Path.wildcard(Path.join(from, "**/*"))
    |> Enum.filter(&File.regular?/1)
    |> Enum.each(fn file ->
      rel = Path.relative_to(file, from)
      target = Path.join(to, rel)
      File.mkdir_p!(Path.dirname(target))
      File.cp!(file, target)
    end)
  end
end
