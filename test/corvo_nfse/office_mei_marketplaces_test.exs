defmodule CorvoNfse.OfficeMeiMarketplacesTest do
  @moduledoc "Operations added with the contract 0.6.0. All data is fictitious."

  use ExUnit.Case, async: true

  import Mox
  import CorvoNfse.TestHelpers

  alias CorvoNfse.Resources.{
    Certificates,
    Companies,
    Customers,
    MeiLimit,
    NfeMarketplaces,
    Settings
  }

  setup :verify_on_exit!

  defp data(data, status \\ 200), do: json_response(%{"data" => data}, status: status)

  defp api_error(status, code) do
    json_response(%{"statusCode" => status, "code" => code, "message" => "refused"},
      status: status
    )
  end

  defp assert_call(method, path, query \\ %{}) do
    request = assert_request()
    uri = URI.parse(request.url)

    assert request.method == method
    assert uri.path == "/v1" <> path
    assert URI.decode_query(uri.query || "") == query

    request
  end

  defp json_body(request), do: Jason.decode!(request.body)

  defp assert_error(result, status, code) do
    assert {:error, %CorvoNfse.Error{status: ^status, code: ^code}} = result
    assert_request()
  end

  describe "Settings" do
    test "get/1" do
      expect_request(data(%{"proxyMode" => false, "defaultDpsSeries" => nil}))

      assert {:ok, %{"proxyMode" => false, "defaultDpsSeries" => nil}} = Settings.get(client())
      assert assert_call(:get, "/settings").body == nil
    end

    test "get/1 error" do
      expect_request(api_error(403, "ERROR_FORBIDDEN"))
      assert_error(Settings.get(client()), 403, "ERROR_FORBIDDEN")
    end

    test "update/2 sends null to go back to the default series" do
      expect_request(data(%{"proxyMode" => true}))

      assert {:ok, %{"proxyMode" => true}} =
               Settings.update(client(), %{"proxyMode" => true, "defaultDpsSeries" => nil})

      assert json_body(assert_call(:patch, "/settings")) ==
               %{"proxyMode" => true, "defaultDpsSeries" => nil}
    end

    test "update/2 error" do
      expect_request(api_error(409, "ERROR_PROXY_MODE_IN_USE"))
      result = Settings.update(client(), %{"proxyMode" => false})
      assert_error(result, 409, "ERROR_PROXY_MODE_IN_USE")
    end
  end

  describe "office certificates" do
    test "list_office/2 keeps the pagination" do
      pagination = %{"limit" => 2, "hasMore" => false, "nextCursor" => nil}

      expect_request(
        json_response(%{
          "data" => [%{"id" => "k1", "purpose" => "proxy"}],
          "pagination" => pagination
        })
      )

      assert {:ok, %{data: [%{"id" => "k1"}], pagination: ^pagination}} =
               Certificates.list_office(client(), limit: 2, cursor: "abc")

      assert_call(:get, "/certificates", %{"limit" => "2", "cursor" => "abc"})
    end

    test "list_office/2 error" do
      expect_request(api_error(403, "ERROR_FORBIDDEN"))
      assert_error(Certificates.list_office(client()), 403, "ERROR_FORBIDDEN")
    end

    test "upload_office/4 sends the file and the password" do
      expect_request(data(%{"id" => "k1", "companiesCount" => 0}, 201))

      assert {:ok, %{"id" => "k1"}} =
               Certificates.upload_office(client(), {:binary, "p12-bytes"}, "fake-password",
                 file_name: "office.p12"
               )

      request = assert_call(:post, "/certificates")
      body = IO.iodata_to_binary(request.body)

      assert {"content-type", "multipart/form-data; boundary=" <> _} =
               List.keyfind(request.headers, "content-type", 0)

      assert body =~ ~s(name="file"; filename="office.p12")
      assert body =~ "p12-bytes"
      assert body =~ ~s(name="password"\r\n\r\nfake-password)
    end

    test "upload_office/4 error" do
      expect_request(api_error(409, "ERROR_CERTIFICATE_ALREADY_EXISTS"))
      result = Certificates.upload_office(client(), {:binary, "p12"}, "fake-password")
      assert_error(result, 409, "ERROR_CERTIFICATE_ALREADY_EXISTS")
    end

    test "replace_office/5" do
      expect_request(data(%{"id" => "k2", "movedCompanies" => 3, "holderChanged" => true}))

      assert {:ok, %{"movedCompanies" => 3, "holderChanged" => true}} =
               Certificates.replace_office(client(), "k/1", {:binary, "new"}, "fake-password")

      request = assert_call(:post, "/certificates/k%2F1/replace")
      assert IO.iodata_to_binary(request.body) =~ ~s(filename="certificate.p12")
    end

    test "replace_office/5 error" do
      expect_request(api_error(404, "ERROR_CERTIFICATE_NOT_FOUND"))
      result = Certificates.replace_office(client(), "k1", {:binary, "new"}, "fake-password")
      assert_error(result, 404, "ERROR_CERTIFICATE_NOT_FOUND")
    end

    test "remove_office/2" do
      expect_request(empty_response())

      assert {:ok, nil} = Certificates.remove_office(client(), "k1")
      assert_call(:delete, "/certificates/k1")
    end

    test "remove_office/2 error" do
      expect_request(api_error(409, "ERROR_CERTIFICATE_IN_USE"))
      result = Certificates.remove_office(client(), "k1")
      assert_error(result, 409, "ERROR_CERTIFICATE_IN_USE")
    end
  end

  describe "companies" do
    test "create_batch/3 returns one answer per row, with unknown codes as they come" do
      summary = %{
        "created" => 1,
        "exists" => 0,
        "errors" => 1,
        "results" => [
          %{"cnpj" => "11222333000181", "status" => "created", "companyId" => "c1"},
          %{"cnpj" => "12ABC34501DE35", "status" => "error", "code" => "SOMETHING_NEW"}
        ]
      }

      items = [%{"cnpj" => "11222333000181", "aliquota" => "6.54"}, %{"cnpj" => "12ABC34501DE35"}]
      expect_request(data(summary))

      assert {:ok, ^summary} = Companies.create_batch(client(), items, certificate_id: "k1")

      assert json_body(assert_call(:post, "/companies/batch")) ==
               %{"items" => items, "certificateId" => "k1"}
    end

    test "create_batch/3 omits certificateId when there is none" do
      expect_request(data(%{"results" => []}))

      assert {:ok, _} = Companies.create_batch(client(), [%{"cnpj" => "11222333000181"}])

      assert json_body(assert_call(:post, "/companies/batch")) ==
               %{"items" => [%{"cnpj" => "11222333000181"}]}
    end

    test "create_batch/3 error" do
      expect_request(api_error(422, "ERROR_BATCH_TOO_LARGE"))
      result = Companies.create_batch(client(), [])
      assert_error(result, 422, "ERROR_BATCH_TOO_LARGE")
    end

    test "list/2 and iterate/2 filter by proxy_status on every page" do
      page = fn id, cursor ->
        json_response(%{
          "data" => [%{"id" => id, "proxyStatus" => "problem"}],
          "pagination" => %{"limit" => 1, "hasMore" => cursor != nil, "nextCursor" => cursor}
        })
      end

      expect_requests([page.("c1", "next"), page.("c2", nil)])

      assert {:ok, stream} = Companies.iterate(client(), proxy_status: "problem")
      assert Enum.map(stream, & &1["id"]) == ["c1", "c2"]

      assert [first, second] = pop_requests()
      assert URI.decode_query(URI.parse(first.url).query) == %{"proxyStatus" => "problem"}

      assert URI.decode_query(URI.parse(second.url).query) ==
               %{"proxyStatus" => "problem", "cursor" => "next"}
    end

    test "update/3 sends certificateId null to detach" do
      expect_request(data(%{"id" => "c1", "certificateId" => nil}))

      assert {:ok, %{"certificateId" => nil}} =
               Companies.update(client(), "c1", %{"certificateId" => nil})

      assert json_body(assert_call(:patch, "/companies/c1")) == %{"certificateId" => nil}
    end
  end

  describe "MeiLimit" do
    test "get/3" do
      expect_request(data(%{"applicable" => true, "year" => 2026, "status" => "near"}))

      assert {:ok, %{"status" => "near"}} = MeiLimit.get(client(), "c1", year: 2026)
      assert_call(:get, "/companies/c1/mei-limit", %{"year" => "2026"})
    end

    test "get/3 without year sends no query" do
      expect_request(data(%{"applicable" => false, "year" => 2026}))

      assert {:ok, %{"applicable" => false}} = MeiLimit.get(client(), "c1")
      assert_call(:get, "/companies/c1/mei-limit")
    end

    test "get/3 error" do
      expect_request(api_error(404, "ERROR_COMPANY_NOT_FOUND"))
      assert_error(MeiLimit.get(client(), "c1"), 404, "ERROR_COMPANY_NOT_FOUND")
    end

    test "set_manual_revenue/3" do
      expect_request(data(%{"revenue" => %{"manual" => 12_500.5}}))
      params = %{"year" => 2026, "amount" => 12_500.5}

      assert {:ok, %{"revenue" => %{"manual" => 12_500.5}}} =
               MeiLimit.set_manual_revenue(client(), "c1", params)

      request = assert_call(:put, "/companies/c1/mei-limit/manual-revenue")
      assert json_body(request) == params
    end

    test "set_manual_revenue/3 error" do
      expect_request(api_error(400, "ERROR_VALIDATION"))
      result = MeiLimit.set_manual_revenue(client(), "c1", %{})
      assert_error(result, 400, "ERROR_VALIDATION")
    end
  end

  describe "NfeMarketplaces" do
    test "list/2" do
      expect_request(data([%{"id" => "m1", "name" => "Loja Exemplo"}]))

      assert {:ok, [%{"id" => "m1"}]} = NfeMarketplaces.list(client(), "c1")
      assert_call(:get, "/companies/c1/nfe-marketplaces")
    end

    test "list/2 error" do
      expect_request(api_error(403, "ERROR_FORBIDDEN"))
      assert_error(NfeMarketplaces.list(client(), "c1"), 403, "ERROR_FORBIDDEN")
    end

    test "save/3" do
      expect_request(data(%{"id" => "m1"}, 201))

      params = %{
        "name" => "Loja Exemplo",
        "cnpj" => "11.222.333/0001-81",
        "storeId" => "minha-loja"
      }

      assert {:ok, %{"id" => "m1"}} = NfeMarketplaces.save(client(), "c1", params)
      assert json_body(assert_call(:post, "/companies/c1/nfe-marketplaces")) == params
    end

    test "save/3 error" do
      expect_request(api_error(409, "ERROR_MARKETPLACES_LIMIT"))
      result = NfeMarketplaces.save(client(), "c1", %{})
      assert_error(result, 409, "ERROR_MARKETPLACES_LIMIT")
    end

    test "remove/3" do
      expect_request(data(%{"deleted" => true}))

      assert {:ok, %{"deleted" => true}} = NfeMarketplaces.remove(client(), "c1", "m1")
      assert_call(:delete, "/companies/c1/nfe-marketplaces/m1")
    end

    test "remove/3 error" do
      expect_request(api_error(404, "ERROR_MARKETPLACE_NOT_FOUND"))
      result = NfeMarketplaces.remove(client(), "c1", "m1")
      assert_error(result, 404, "ERROR_MARKETPLACE_NOT_FOUND")
    end
  end

  test "a customer abroad is addressed by its id" do
    id = "00000000-0000-4000-8000-000000000001"
    expect_request(data(%{"id" => id, "taxId" => nil, "foreign" => %{"country" => "US"}}))

    assert {:ok, %{"taxId" => nil, "foreign" => %{"country" => "US"}}} =
             Customers.get(client(), id)

    assert_call(:get, "/customers/" <> id)
  end
end
