defmodule CorvoNfse.Resources.Companies do
  @moduledoc """
  Company management: create, create in batch, list, iterate, get, update and remove.

      CorvoNfse.Resources.Companies.create(client, %{
        "legalName" => "Acme Ltda",
        "taxId" => "12345678000199",
        "taxRegime" => "Simples Nacional"
      })
  """

  alias CorvoNfse.{Client, Error, Transport}
  alias CorvoNfse.Types.{Common, Company}

  @type list_option ::
          {:limit, pos_integer()}
          | {:cursor, String.t()}
          | {:proxy_status, String.t()}
          | Client.workspace_option()

  @doc "Creates a company (`POST /v1/companies`)."
  @spec create(Client.t(), Company.create_params()) :: {:ok, map()} | {:error, Error.t()}
  def create(client, params) when is_map(params) do
    Transport.request(client, :post, "/companies", json: params)
  end

  @doc """
  Registers 1 to 100 companies from their CNPJ in one call
  (`POST /v1/companies/batch`). It needs the office mode on.

  Each item takes `"cnpj"` (required), `"regime"` (else read from the CNPJ
  registry) and `"aliquota"` (required for Simples Nacional). `certificate_id:`
  points every company of the call to that office certificate.

  `{:ok, data}` has `"created"`, `"exists"`, `"errors"` and one `"results"`
  entry per item, in order: a failed row does not fail the call. See
  `t:CorvoNfse.Types.Company.batch_result/0`.
  """
  @spec create_batch(Client.t(), [Company.batch_item()], [
          {:certificate_id, String.t()} | Client.workspace_option()
        ]) ::
          {:ok, Company.batch_result()} | {:error, Error.t()}
  def create_batch(client, items, opts \\ []) when is_list(items) do
    client = Client.scope(client, opts)

    body =
      case Keyword.get(opts, :certificate_id) do
        nil -> %{"items" => items}
        certificate_id -> %{"items" => items, "certificateId" => certificate_id}
      end

    Transport.request(client, :post, "/companies/batch", json: body)
  end

  @doc """
  Lists companies (`GET /v1/companies`) with cursor pagination.

  Returns `{:ok, %{data: [map], pagination: map}}`; `pagination` keeps the
  server's camelCase keys (`limit`, `hasMore`, `nextCursor`) unchanged.

  `proxy_status:` (`"ok"`, `"problem"` or `"unknown"`) filters by the
  power-of-attorney status of the office mode.
  """
  @spec list(Client.t(), [list_option()]) :: {:ok, Common.page()} | {:error, Error.t()}
  def list(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.list(client, "/companies", list_query(opts), :raw)
  end

  @doc """
  Lazily iterates every company across pages.

  The first page is fetched eagerly: `{:error, error}` means it failed and
  nothing was produced; `{:ok, stream}` yields companies one by one. A failure
  in a later page raises the `%CorvoNfse.Error{}` while consuming the stream.
  """
  @spec iterate(Client.t(), [list_option()]) :: {:ok, Enumerable.t()} | {:error, Error.t()}
  def iterate(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.paginate(client, "/companies", list_query(opts), :raw)
  end

  @doc "Reads one company (`GET /v1/companies/:id`)."
  @spec get(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def get(client, id) do
    Transport.request(client, :get, "/companies/#{Transport.segment(id)}")
  end

  @doc "Updates a company (`PATCH /v1/companies/:id`)."
  @spec update(Client.t(), String.t(), Company.update_params()) ::
          {:ok, map()} | {:error, Error.t()}
  def update(client, id, params) when is_map(params) do
    Transport.request(client, :patch, "/companies/#{Transport.segment(id)}", json: params)
  end

  @doc "Deletes a company (`DELETE /v1/companies/:id`); 204 yields `{:ok, nil}`."
  @spec remove(Client.t(), String.t()) :: {:ok, nil} | {:error, Error.t()}
  def remove(client, id) do
    Transport.request(client, :delete, "/companies/#{Transport.segment(id)}")
  end

  @doc """
  Reads the NF-e/NFC-e settings of a company (`GET /v1/companies/:id/nfe-settings`):
  default CSOSN, natOp, series (`defaultSeries`, `nfceDefaultSeries`), `pCredSN`
  and `readiness` (what is still missing to issue).

  ## Options

    * `:check` - `"sefaz"` asks the SEFAZ now and fills `readiness` with the
      live answer.
  """
  @spec nfe_settings(Client.t(), String.t(), keyword()) :: {:ok, map()} | {:error, Error.t()}
  def nfe_settings(client, id, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.request(client, :get, "/companies/#{Transport.segment(id)}/nfe-settings",
      query: [check: Keyword.get(opts, :check)]
    )
  end

  @doc """
  Sets the NF-e/NFC-e settings of a company (`PUT /v1/companies/:id/nfe-settings`).

  Params: `"defaultCsosn"` (`"102"`, `"101"`, `"400"` or `"500"`; 101 needs
  `"pCredSN"`), `"defaultNatOp"`, `"defaultSeries"`, `"nfceDefaultSeries"`,
  `"defaultOrigin"`, `"pCredSN"`, `"crt"` and the PIS/COFINS defaults.
  """
  @spec update_nfe_settings(Client.t(), String.t(), map()) ::
          {:ok, map()} | {:error, Error.t()}
  def update_nfe_settings(client, id, params) when is_map(params) do
    Transport.request(client, :put, "/companies/#{Transport.segment(id)}/nfe-settings",
      json: params
    )
  end

  defp list_query(opts) do
    [
      limit: Keyword.get(opts, :limit),
      cursor: Keyword.get(opts, :cursor),
      proxyStatus: Keyword.get(opts, :proxy_status)
    ]
  end
end
