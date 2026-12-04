defmodule MdictionaryWeb.PageControllerTest do
  use MdictionaryWeb.ConnCase, async: true

  test "GET / renders the public Traditional Mongolian dictionary", %{conn: conn} do
    conn = get(conn, ~p"/")
    html = html_response(conn, 200)
    assert html =~ "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ"
    assert html =~ "pub-search-input"
  end
end
