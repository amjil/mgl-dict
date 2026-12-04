defmodule Mdictionary.Accounts.AdminGrantsTest do
  use ExUnit.Case, async: false

  alias Mdictionary.Accounts.AdminGrants

  setup do
    previous = Application.get_env(:mdictionary, :mgl_id_admins)
    on_exit(fn -> Application.put_env(:mdictionary, :mgl_id_admins, previous || %{}) end)
    Application.put_env(:mdictionary, :mgl_id_admins, %{"sub-m" => "manage", "sub-r" => "review"})
    :ok
  end

  test "maps roles to scopes" do
    assert AdminGrants.scopes_for("sub-m") == {:ok, ["dictionary:manage"]}
    assert AdminGrants.scopes_for("sub-r") == {:ok, ["dictionary:review"]}
  end

  test "unknown or invalid subjects are denied" do
    assert AdminGrants.scopes_for("nobody") == {:error, :not_granted}
    assert AdminGrants.scopes_for(nil) == {:error, :not_granted}
  end

  test "an unknown role grants nothing" do
    Application.put_env(:mdictionary, :mgl_id_admins, %{"sub-x" => "root"})
    assert AdminGrants.scopes_for("sub-x") == {:error, :not_granted}
  end

  test "parse/1 reads sub:role pairs and drops invalid ones" do
    assert AdminGrants.parse(" a:manage, b:review ,c:root,bad,:manage") ==
             %{"a" => "manage", "b" => "review"}

    assert AdminGrants.parse(nil) == %{}
  end
end
