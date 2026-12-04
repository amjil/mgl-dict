defmodule Mdictionary.MglId.DiscoveryTest do
  use ExUnit.Case, async: false

  alias Mdictionary.MglId
  alias Mdictionary.MglId.{Cache, Discovery}

  setup do
    Cache.delete({:discovery, MglId.issuer()})
    on_exit(fn -> Cache.delete({:discovery, MglId.issuer()}) end)
    :ok
  end

  test "accepts discovery endpoints sharing the configured issuer origin" do
    stub_discovery(%{
      "issuer" => "http://mgl-id.test",
      "authorization_endpoint" => "http://mgl-id.test/oauth/authorize",
      "token_endpoint" => "http://mgl-id.test/oauth/token",
      "jwks_uri" => "http://mgl-id.test/.well-known/jwks.json"
    })

    assert {:ok, %{"token_endpoint" => "http://mgl-id.test/oauth/token"}} =
             Discovery.fetch(force: true)
  end

  test "rejects discovery document with off-origin or non-http endpoint URLs" do
    stub_discovery(%{
      "issuer" => "http://mgl-id.test",
      "authorization_endpoint" => "http://mgl-id.test/oauth/authorize",
      "token_endpoint" => "http://169.254.169.254/latest/meta-data",
      "jwks_uri" => "http://mgl-id.test/.well-known/jwks.json"
    })

    assert {:error, {:untrusted_endpoint, "token_endpoint", _}} = Discovery.fetch(force: true)

    stub_discovery(%{
      "issuer" => "http://mgl-id.test",
      "authorization_endpoint" => "javascript:alert(1)",
      "token_endpoint" => "http://mgl-id.test/oauth/token",
      "jwks_uri" => "http://mgl-id.test/.well-known/jwks.json"
    })

    assert {:error, {:untrusted_endpoint, "authorization_endpoint", _}} =
             Discovery.fetch(force: true)
  end

  defp stub_discovery(body) do
    Req.Test.stub(Mdictionary.MglId, fn conn ->
      Req.Test.json(conn, body)
    end)
  end
end
