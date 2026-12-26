defmodule CorvoNfse.WorkspacesTest do
  use ExUnit.Case, async: true

  import Mox
  import CorvoNfse.TestHelpers

  alias CorvoNfse.{Client, Error}

  alias CorvoNfse.Resources.{
    Companies,
    Health,
    Imports,
    IntegrationOperations,
    InvoicePackage,
    Invoices,
    Plans,
    Workspaces
  }

  alias CorvoNfse.Resources.Webhooks.Deliveries

  setup :verify_on_exit!

  @a "11111111-1111-4111-8111-111111111111"
  @b "22222222-2222-4222-8222-222222222222"

  defp workspace_header(request) do
    for {"corvo-workspace", value} <- request.headers, do: value
  end

  defp header(request, name) do
    for {^name, value} <- request.headers, do: value
  end

  defp page(items, cursor) do
    json_response(%{
      "data" => items,
      "pagination" => %{"limit" => 1, "hasMore" => cursor != nil, "nextCursor" => cursor}
    })
  end

  defp ok(data \\ %{}, opts \\ []), do: json_response(%{"data" => data}, opts)

  describe "Workspaces" do
    test "create/3 posts the params and returns the workspace" do
      workspace = %{"id" => @a, "name" => "Padaria Exemplo"}
      expect_request(ok(workspace, status: 201))

      params = %{"name" => "Padaria Exemplo", "externalId" => "c-42", "monthlyLimit" => 100}
      assert {:ok, ^workspace} = Workspaces.create(client(), params)

      request = assert_request()
      assert request.method == :post
      assert request.url == base_url() <> "/v1/workspaces"
      assert Jason.decode!(request.body) == params
      assert header(request, "content-type") == ["application/json"]
      assert header(request, "x-api-key") == [api_key()]
      assert header(request, "idempotency-key") == []
    end

    test "create/3 sends the optional Idempotency-Key" do
      expect_request(ok())
      assert {:ok, _} = Workspaces.create(client(), %{"name" => "Loja"}, idempotency_key: "k1")
      assert header(assert_request(), "idempotency-key") == ["k1"]
    end

    test "list/2 sends externalId, cursor and limit" do
      expect_request(page([%{"id" => @a}], nil))

      assert {:ok, %{data: [%{"id" => @a}]}} =
               Workspaces.list(client(), external_id: "c 42", cursor: "x", limit: 5)

      request = assert_request()
      assert request.method == :get
      assert request.body == nil
      uri = URI.parse(request.url)
      assert uri.path == "/v1/workspaces"

      assert URI.decode_query(uri.query) ==
               %{"externalId" => "c 42", "cursor" => "x", "limit" => "5"}
    end

    test "iterate/2 follows the cursor" do
      expect_requests([page([%{"id" => @a}], "next"), page([%{"id" => @b}], nil)])

      assert {:ok, stream} = Workspaces.iterate(client(workspace_id: @a), limit: 1)
      assert Enum.map(stream, & &1["id"]) == [@a, @b]

      [first, second] = pop_requests()
      assert first.url == base_url() <> "/v1/workspaces?limit=1"
      assert second.url == base_url() <> "/v1/workspaces?limit=1&cursor=next"
      assert workspace_header(first) == []
      assert workspace_header(second) == []
    end

    test "get/2, update/3 and usage/1 use the contract routes" do
      expect_requests([ok(), ok(), ok()])

      assert {:ok, _} = Workspaces.get(client(), "a/b")
      assert {:ok, _} = Workspaces.update(client(), @a, %{"name" => "Novo"})
      assert {:ok, _} = Workspaces.usage(client())

      [get, update, usage] = pop_requests()
      assert {get.method, get.url, get.body} == {:get, base_url() <> "/v1/workspaces/a%2Fb", nil}
      assert {update.method, update.url} == {:patch, base_url() <> "/v1/workspaces/" <> @a}
      assert Jason.decode!(update.body) == %{"name" => "Novo"}
      assert {usage.method, usage.url} == {:get, base_url() <> "/v1/workspaces/usage"}
      assert usage.body == nil
    end

    test "update/3 sends monthlyLimit null for nil and omits an absent one" do
      expect_requests([ok(), ok()])

      assert {:ok, _} = Workspaces.update(client(), @a, %{"monthlyLimit" => nil})
      assert {:ok, _} = Workspaces.update(client(), @a, %{"name" => "Novo"})

      [removes, keeps] = pop_requests()
      assert IO.iodata_to_binary(removes.body) == ~s({"monthlyLimit":null})
      assert IO.iodata_to_binary(keeps.body) == ~s({"name":"Novo"})
    end

    test "no function ever sends Corvo-Workspace, even with a client default" do
      expect_requests(List.duplicate(page([], nil), 6))
      scoped = client(workspace_id: @a)

      Workspaces.create(scoped, %{"name" => "Loja"})
      Workspaces.list(scoped)
      Workspaces.iterate(scoped)
      Workspaces.get(scoped, @b)
      Workspaces.update(scoped, @b, %{})
      Workspaces.usage(scoped)

      requests = pop_requests()
      assert length(requests) == 6
      assert Enum.all?(requests, &(workspace_header(&1) == []))
    end

    test "WORKSPACE errors reach the caller like any API error" do
      for {status, code} <- [
            {403, "ERROR_WORKSPACE_PLAN_REQUIRED"},
            {404, "ERROR_WORKSPACE_NOT_FOUND"},
            {409, "ERROR_WORKSPACE_EXTERNAL_ID_TAKEN"}
          ] do
        expect_request(
          json_response(%{"code" => code, "message" => "m", "requestId" => "r"}, status: status)
        )

        assert {:error, %Error{status: ^status, code: ^code, request_id: "r"}} =
                 Workspaces.create(client(), %{"name" => "Loja"})
      end
    end
  end

  describe "Corvo-Workspace" do
    test "is absent by default" do
      expect_request(ok())
      assert {:ok, _} = Invoices.get(client(), "i1")
      assert workspace_header(assert_request()) == []
    end

    test "comes from the client, with_workspace/2 overrides it and without_workspace/1 removes it" do
      expect_requests([ok(), ok(), ok(), ok()])
      scoped = client(workspace_id: @a)

      Invoices.get(scoped, "i1")
      Invoices.get(Client.with_workspace(scoped, @b), "i1")
      Invoices.get(Client.without_workspace(scoped), "i1")
      # the original client is unchanged
      Invoices.get(scoped, "i1")

      assert Enum.map(pop_requests(), &workspace_header/1) == [[@a], [@b], [], [@a]]
    end

    test "the workspace_id option wins over the client, nil keeps the client's" do
      expect_requests([ok(), ok(), ok()])
      scoped = client(workspace_id: @a)

      Invoices.create(scoped, %{}, workspace_id: @b, idempotency_key: "k")
      Invoices.create(scoped, %{}, workspace_id: nil)
      Invoices.create(client(), %{}, workspace_id: @b)

      requests = pop_requests()
      assert Enum.map(requests, &workspace_header/1) == [[@b], [@a], [@b]]
      assert header(hd(requests), "idempotency-key") == ["k"]
    end

    test "with_workspace/2 raises for nil" do
      assert_raise ArgumentError, ~r/without_workspace/, fn ->
        Client.with_workspace(client(workspace_id: @a), nil)
      end

      assert_no_request()
    end

    test "new/1 accepts a nil or absent workspace_id" do
      assert client(workspace_id: nil).workspace_id == nil
      assert client().workspace_id == nil
    end

    test "without_workspace/1 still accepts a per-call id and binding again" do
      expect_requests([ok(), ok()])
      unbound = Client.without_workspace(client(workspace_id: @a))

      Invoices.create(unbound, %{}, workspace_id: @b)
      Invoices.get(Client.with_workspace(unbound, @b), "i1")

      assert Enum.map(pop_requests(), &workspace_header/1) == [[@b], [@b]]
    end

    test "an empty, blank or non-string id raises instead of dropping the header" do
      for bad <- ["", "   ", "\t\n", 1, :abc] do
        assert_raise ArgumentError, fn -> client(workspace_id: bad) end
        assert_raise ArgumentError, fn -> Client.with_workspace(client(), bad) end
        assert_raise ArgumentError, fn -> Invoices.list(client(), workspace_id: bad) end
        assert_raise ArgumentError, fn -> Invoices.iterate(client(), workspace_id: bad) end
        assert_raise ArgumentError, fn -> Invoices.pdf(client(), "i1", workspace_id: bad) end
      end

      assert_no_request()
    end

    test "is not sent to the plans and health routes" do
      expect_requests(List.duplicate(page([], nil), 5))
      scoped = client(workspace_id: @a)

      Plans.list(scoped)
      Plans.get(scoped, "solo")
      Plans.quote(scoped, 10)
      Health.live(scoped)
      Health.ready(scoped)

      requests = pop_requests()
      assert length(requests) == 5
      assert Enum.all?(requests, &(workspace_header(&1) == []))
    end

    test "streams keep the per-call workspace on every page" do
      expect_requests([
        page([%{"id" => "1"}], "n"),
        page([%{"id" => "2"}], nil),
        page([%{"id" => "3"}], "n"),
        page([%{"id" => "4"}], nil)
      ])

      assert {:ok, invoices} = Invoices.iterate(client(), workspace_id: @b)
      assert Enum.count(invoices) == 2
      assert {:ok, companies} = Companies.iterate(client(workspace_id: @a))
      assert Enum.count(companies) == 2

      assert Enum.map(pop_requests(), &workspace_header/1) == [[@b], [@b], [@a], [@a]]
    end

    test "downloads keep it" do
      file = {:ok, %{status: 200, headers: [], body: "bytes"}}
      expect_requests([file, file, file, file, file])
      scoped = client(workspace_id: @a)

      Invoices.pdf(client(), "i1", workspace_id: @a)
      Invoices.xml(scoped, "i1")
      InvoicePackage.download(client(), "c1", "2026-12", workspace_id: @a)
      Imports.download_template(scoped)
      Imports.download_errors(scoped, "m1")

      requests = pop_requests()
      assert length(requests) == 5
      assert Enum.all?(requests, &(workspace_header(&1) == [@a]))
    end

    test "a repeated call after a 429 and the retry operations keep it" do
      limited = json_response(%{"code" => "ERROR_RATE_LIMIT"}, status: 429)
      expect_requests([limited, ok(), ok(), ok()])
      scoped = client(workspace_id: @a)

      assert {:error, %Error{status: 429}} = Invoices.get(scoped, "i1")
      assert {:ok, _} = Invoices.get(scoped, "i1")
      assert {:ok, _} = IntegrationOperations.retry(scoped, "o1")
      assert {:ok, _} = Deliveries.retry(scoped, "d1")

      assert Enum.map(pop_requests(), &workspace_header/1) == List.duplicate([@a], 4)
    end

    test "a resource of another workspace is a plain 404" do
      expect_request(json_response(%{"code" => "ERROR_WORKSPACE_NOT_FOUND"}, status: 404))

      assert {:error, %Error{status: 404, code: "ERROR_WORKSPACE_NOT_FOUND"}} =
               Invoices.get(client(workspace_id: @b), "i1")
    end
  end
end
