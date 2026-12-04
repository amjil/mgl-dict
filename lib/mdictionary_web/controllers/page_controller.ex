defmodule MdictionaryWeb.PageController do
  use MdictionaryWeb, :controller

  def home(conn, _params) do
    redirect(conn, to: ~p"/admin")
  end
end
