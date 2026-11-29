defmodule CorvoNfse.NfeTest do
  @moduledoc "Request/response behavior of the NF-e and NFC-e operations of API contract 0.4.0."

  use ExUnit.Case, async: true

  import Mox
  import CorvoNfse.TestHelpers

  alias CorvoNfse.Error

  alias CorvoNfse.Resources.{
    Companies,
    DpsSequence,
    IntegrationOperations,
    Invoices,
    Schedules,
    ServiceFavorites
  }

  alias CorvoNfse.Resources.Webhooks.Deliveries

  setup :verify_on_exit!

  @base "http://localhost:4000/v1"
  @id "11111111-1111-1111-1111-111111111111"
  @page %{"limit" => 2, "hasMore" => false, "nextCursor" => nil}

  defp json_body(request), do: Jason.decode!(request.body)

  defp header(request, name) do
    case List.keyfind(request.headers, name, 0) do
      {_name, value} -> value
      nil -> nil
    end
  end

  defp query(request), do: request.url |> URI.parse() |> Map.get(:query) |> URI.decode_query()

  @nfe %{
    "type" => "nfe",
    "companyId" => @id,
    "recipient" => %{
      "taxId" => "52998224725",
      "name" => "Maria da Silva",
      "indIeDest" => 9,
      "address" => %{
        "street" => "Rua das Flores",
        "number" => "10",
        "district" => "Centro",
        "zip" => "01001000",
        "cityCode" => "3550308",
        "city" => "São Paulo",
        "state" => "SP"
      }
    },
    "items" => [
      %{
        "code" => "SKU1",
        "description" => "Camiseta",
        "unit" => "UN",
        "quantity" => 2,
        "unitPrice" => 10,
        "ncm" => "61091000",
        "cfop" => "5102",
        "tax" => %{"csosn" => "101", "pCredSN" => 2.5}
      }
    ],
    "payments" => [%{"tPag" => "17", "amount" => 20}]
  }

  describe "issuing an NF-e or an NFC-e" do
    test "create/3 sends the type, the idempotency key and returns the accepted note" do
      expect_request(
        json_response(%{"data" => %{"type" => "nfe", "id" => "n1", "status" => "queued"}},
          status: 202
        )
      )

      assert {:ok, %{"type" => "nfe", "id" => "n1", "status" => "queued"}} =
               Invoices.create(client(), @nfe, idempotency_key: "pedido-1042")

      request = assert_request()
      assert request.method == :post
      assert request.url == @base <> "/invoices"
      assert header(request, "idempotency-key") == "pedido-1042"
      assert %{"type" => "nfe", "items" => [%{"ncm" => "61091000"}]} = json_body(request)
    end

    test "an NFC-e issued off-line answers 201 with contingency_pending" do
      expect_request(
        json_response(
          %{"data" => %{"type" => "nfce", "id" => "n2", "status" => "contingency_pending"}},
          status: 201
        )
      )

      params = %{
        "type" => "nfce",
        "companyId" => @id,
        "contingency" => "offline",
        "items" => [],
        "payments" => []
      }

      assert {:ok, %{"status" => "contingency_pending"}} =
               Invoices.create(client(), params, idempotency_key: "venda-9")

      assert %{"contingency" => "offline"} = json_body(assert_request())
    end

    test "calculate/2 takes the product params and returns warnings as data" do
      expect_request(
        json_response(%{
          "data" => %{
            "status" => "ready",
            "warnings" => [%{"code" => "NCM_UNKNOWN", "message" => "NCM sem alíquota"}]
          }
        })
      )

      assert {:ok, %{"warnings" => [%{"code" => "NCM_UNKNOWN"}]}} =
               Invoices.calculate(client(), %{
                 "type" => "nfce",
                 "companyId" => @id,
                 "items" => []
               })

      assert %{"type" => "nfce"} = json_body(assert_request())
    end

    test "validate/3 is a dry-run and includeXml is opt-in" do
      expect_requests([
        json_response(%{
          "data" => %{"valid" => true, "accessKeyPreview" => String.duplicate("1", 44)}
        }),
        json_response(%{"data" => %{"valid" => true, "xml" => "<NFe/>"}})
      ])

      assert {:ok, %{"valid" => true}} = Invoices.validate(client(), @nfe)
      first = assert_request()
      assert first.url == @base <> "/invoices/validate"
      assert json_body(first)["type"] == "nfe"

      assert {:ok, %{"xml" => "<NFe/>"}} = Invoices.validate(client(), @nfe, include_xml: true)
      assert [_first, second] = [first | pop_requests()]
      assert String.ends_with?(second.url, "/invoices/validate?includeXml=true")
    end

    test "validate/3 returns the 422 with the failing fields as an error" do
      expect_request(
        json_response(
          %{
            "code" => "NFE_VALIDATION_FAILED",
            "message" => "invalid",
            "details" => [%{"path" => "items[0].ncm", "message" => "NCM inválido"}]
          },
          status: 422
        )
      )

      assert {:error, %Error{status: 422, code: "NFE_VALIDATION_FAILED"}} =
               Invoices.validate(client(), @nfe)
    end

    test "resubmit/3 sends PUT with the new body" do
      expect_request(
        json_response(%{"data" => %{"type" => "nfe", "status" => "queued"}}, status: 202)
      )

      assert {:ok, %{"status" => "queued"}} = Invoices.resubmit(client(), "i1", @nfe)

      request = assert_request()
      assert request.method == :put
      assert request.url == @base <> "/invoices/i1"
    end

    test "sync/2 and discard/2 post to the invoice" do
      expect_requests([
        json_response(%{"data" => %{"status" => "authorized"}}),
        json_response(%{"data" => %{"status" => "discarded"}})
      ])

      assert {:ok, %{"status" => "authorized"}} = Invoices.sync(client(), "i1")
      assert {:ok, %{"status" => "discarded"}} = Invoices.discard(client(), "i1")

      assert [sync, discard] = pop_requests()
      assert sync.url == @base <> "/invoices/i1/sync"
      assert discard.url == @base <> "/invoices/i1/discard"
      assert sync.method == :post and discard.method == :post
    end
  end

  describe "lookup and lists by type" do
    test "get_by_external_id/2 escapes the reference" do
      expect_request(json_response(%{"data" => %{"id" => "n1", "type" => "nfe"}}))

      assert {:ok, %{"id" => "n1"}} = Invoices.get_by_external_id(client(), "pedido 1/2")

      assert assert_request().url == @base <> "/invoices/external/pedido%201%2F2"
    end

    test "get_by_external_id/2 returns EXTERNAL_ID_AMBIGUOUS with the matches" do
      matches = [
        %{
          "id" => "a",
          "type" => "nfe",
          "status" => "authorized",
          "createdAt" => "2026-11-01T10:00:00Z"
        },
        %{
          "id" => "b",
          "type" => "nfse",
          "status" => "issued",
          "createdAt" => "2026-11-02T10:00:00Z"
        }
      ]

      expect_request(
        json_response(
          %{
            "code" => "EXTERNAL_ID_AMBIGUOUS",
            "message" => "more than one",
            "details" => matches
          },
          status: 409
        )
      )

      assert {:error, %Error{status: 409, code: "EXTERNAL_ID_AMBIGUOUS"} = error} =
               Invoices.get_by_external_id(client(), "dup")

      assert error.details == matches
    end

    test "get_by_external_id/2 returns the 404 as an error" do
      expect_request(
        json_response(%{"code" => "INVOICE_NOT_FOUND", "message" => "x"},
          status: 404
        )
      )

      assert {:error, %Error{status: 404}} = Invoices.get_by_external_id(client(), "none")
    end

    test "list/2 sends type, origin and externalId" do
      expect_request(json_response(%{"data" => [], "pagination" => @page}))

      assert {:ok, %{data: []}} =
               Invoices.list(client(), type: "nfce", origin: "api", external_id: "x1")

      assert %{"type" => "nfce", "origin" => "api", "externalId" => "x1"} =
               query(assert_request())
    end

    test "pdf/3 sends the NFC-e layout" do
      expect_request(
        {:ok, %{status: 200, headers: [{"content-type", "application/pdf"}], body: "pdf"}}
      )

      assert {:ok, %{body: "pdf"}} = Invoices.pdf(client(), "i1", layout: "a4")
      assert %{"layout" => "a4"} = query(assert_request())
    end
  end

  describe "cancel, correction letter and inutilization" do
    test "cancel_document/3 sends the justification" do
      expect_request(json_response(%{"data" => %{"status" => "cancelling"}}, status: 202))

      assert {:ok, %{"status" => "cancelling"}} =
               Invoices.cancel_document(client(), "i1", "Pedido cancelado pelo cliente")

      request = assert_request()
      assert request.url == @base <> "/invoices/i1/cancel"
      assert json_body(request) == %{"justification" => "Pedido cancelado pelo cliente"}
    end

    test "correct/3 sends the correction letter" do
      expect_request(
        json_response(
          %{"data" => %{"type" => "correction", "sequence" => 1, "status" => "pending"}},
          status: 202
        )
      )

      assert {:ok, %{"sequence" => 1}} =
               Invoices.correct(client(), "i1", "Corrigir o endereço de entrega")

      request = assert_request()
      assert request.url == @base <> "/invoices/i1/corrections"
      assert json_body(request) == %{"correction" => "Corrigir o endereço de entrega"}
    end

    test "correct/3 on an NFC-e is a 422 error" do
      expect_request(
        json_response(
          %{"code" => "INVOICE_OPERATION_NOT_SUPPORTED", "message" => "x"},
          status: 422
        )
      )

      assert {:error, %Error{status: 422, code: "INVOICE_OPERATION_NOT_SUPPORTED"}} =
               Invoices.correct(client(), "i1", "Corrigir o endereço de entrega")
    end

    test "create_inutilization/3 sends the range and the idempotency key" do
      expect_request(json_response(%{"data" => %{"status" => "pending"}}, status: 202))

      params = %{
        "type" => "nfe",
        "companyId" => @id,
        "series" => 1,
        "start" => 10,
        "end" => 12,
        "justification" => "Numeração pulada por falha do sistema emissor"
      }

      assert {:ok, %{"status" => "pending"}} =
               Invoices.create_inutilization(client(), params, idempotency_key: "inut-1")

      request = assert_request()
      assert request.url == @base <> "/invoices/inutilizations"
      assert header(request, "idempotency-key") == "inut-1"
      assert json_body(request)["start"] == 10
    end

    test "list_inutilizations/2 and iterate_inutilizations/2 page with the type" do
      expect_requests([
        json_response(%{
          "data" => [%{"id" => "u1"}],
          "pagination" => %{"limit" => 1, "hasMore" => true, "nextCursor" => "c2"}
        }),
        json_response(%{"data" => [%{"id" => "u2"}], "pagination" => @page})
      ])

      assert {:ok, stream} =
               Invoices.iterate_inutilizations(client(), type: "nfe", status: "pending")

      assert [%{"id" => "u1"}, %{"id" => "u2"}] = Enum.to_list(stream)

      assert [first, second] = pop_requests()
      assert %{"type" => "nfe", "status" => "pending"} = query(first)
      assert %{"cursor" => "c2", "type" => "nfe"} = query(second)
    end

    test "number_gaps/3 lists the skipped numbers" do
      gaps = [%{"companyId" => @id, "series" => 1, "start" => 4, "end" => 4}]
      expect_request(json_response(%{"data" => gaps}))

      assert {:ok, ^gaps} = Invoices.number_gaps(client(), "nfce", company_id: @id)

      request = assert_request()
      assert String.starts_with?(request.url, @base <> "/invoices/number-gaps?")
      assert %{"type" => "nfce", "companyId" => @id} = query(request)
    end
  end

  describe "company settings and DPS numbering" do
    test "nfe_settings/2 reads and update_nfe_settings/3 sets" do
      expect_requests([
        json_response(%{
          "data" => %{"defaultCsosn" => "102", "missing" => ["state_registration"]}
        }),
        json_response(%{"data" => %{"defaultCsosn" => "101", "pCredSN" => 2.5}})
      ])

      assert {:ok, %{"missing" => ["state_registration"]}} = Companies.nfe_settings(client(), @id)

      assert {:ok, %{"defaultCsosn" => "101"}} =
               Companies.update_nfe_settings(client(), @id, %{
                 "defaultCsosn" => "101",
                 "pCredSN" => 2.5
               })

      assert [get, put] = pop_requests()
      assert get.method == :get and get.url == @base <> "/companies/#{@id}/nfe-settings"
      assert put.method == :put and put.url == @base <> "/companies/#{@id}/nfe-settings"
      assert json_body(put) == %{"defaultCsosn" => "101", "pCredSN" => 2.5}
    end

    test "nfe_settings/3 sends check=sefaz" do
      expect_request(json_response(%{"data" => %{"missing" => []}}))

      assert {:ok, _} = Companies.nfe_settings(client(), @id, check: "sefaz")
      assert assert_request().url == @base <> "/companies/#{@id}/nfe-settings?check=sefaz"
    end

    test "DpsSequence.check/2 and confirm/3" do
      expect_requests([
        json_response(%{
          "data" => %{"nextNumber" => 5, "usedNumbers" => [5], "suggestedNext" => 6}
        }),
        json_response(%{"data" => %{"series" => "00001", "lastNumber" => 9}})
      ])

      assert {:ok, %{"suggestedNext" => 6}} = DpsSequence.check(client(), @id)

      assert {:ok, %{"lastNumber" => 9}} =
               DpsSequence.confirm(client(), @id, %{"lastNumber" => 9})

      assert [check, confirm] = pop_requests()
      assert check.method == :post and String.ends_with?(check.url, "/dps-sequence/check")
      assert String.ends_with?(confirm.url, "/dps-sequence/confirm")
      assert json_body(confirm) == %{"lastNumber" => 9}
    end
  end

  describe "products, schedules, webhooks and sales" do
    test "ServiceFavorites.list/3 filters by kind and create/3 passes kind" do
      expect_requests([
        json_response(%{"data" => [%{"id" => "p1"}]}),
        json_response(%{"data" => %{"id" => "p1"}}, status: 201)
      ])

      assert {:ok, [%{"id" => "p1"}]} = ServiceFavorites.list(client(), @id, kind: "product")

      assert {:ok, _} =
               ServiceFavorites.create(client(), @id, %{
                 "kind" => "product",
                 "description" => "Camiseta",
                 "ncm" => "61091000",
                 "unitPrice" => 10
               })

      assert [list, create] = pop_requests()
      assert %{"kind" => "product"} = query(list)
      assert json_body(create)["kind"] == "product"
    end

    test "Schedules take the type filter" do
      expect_requests([
        json_response(%{"data" => [], "pagination" => @page}),
        json_response(%{"data" => [], "pagination" => @page})
      ])

      assert {:ok, _} = Schedules.list(client(), type: "nfe")
      assert {:ok, _} = Schedules.list_runs(client(), "s1", type: "nfe")

      assert [list, runs] = pop_requests()
      assert %{"type" => "nfe"} = query(list)
      assert %{"type" => "nfe"} = query(runs)
    end

    test "Deliveries.list/2 filters by document, event and status" do
      expect_request(json_response(%{"data" => [], "pagination" => @page}))

      assert {:ok, _} =
               Deliveries.list(client(),
                 document_id: "d1",
                 event_type: "nfe.document.authorized",
                 status: "failed"
               )

      assert %{
               "document_id" => "d1",
               "event_type" => "nfe.document.authorized",
               "status" => "failed"
             } = query(assert_request())
    end

    test "IntegrationOperations pending sales, ignore and resolve" do
      expect_requests([
        json_response(%{"data" => [%{"id" => "o1"}]}),
        json_response(%{"data" => %{"id" => "o1"}}),
        json_response(%{"data" => %{"id" => "o1"}}),
        json_response(%{"data" => %{"id" => "o1"}})
      ])

      assert {:ok, [%{"id" => "o1"}]} =
               IntegrationOperations.list_pending(client(), environment: "test", limit: 5)

      assert {:ok, _} = IntegrationOperations.get(client(), "o1")
      assert {:ok, _} = IntegrationOperations.ignore(client(), "o1", %{"reason" => "not a sale"})

      assert {:ok, _} =
               IntegrationOperations.resolve(client(), "o1", %{"sendEmail" => false})

      assert [list, get, ignore, resolve] = pop_requests()
      assert %{"environment" => "test", "limit" => "5"} = query(list)
      assert get.url == @base <> "/integrations/operations/o1"
      assert ignore.url == @base <> "/integrations/operations/o1/ignore"
      assert json_body(ignore) == %{"reason" => "not a sale"}
      assert resolve.url == @base <> "/integrations/operations/o1/resolve"
    end
  end
end
