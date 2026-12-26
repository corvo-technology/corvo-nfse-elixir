# corvo-nfse

Elixir SDK for the [Corvo](https://corvo.tech) NFS-e API. Register companies, calculate taxes, issue Brazilian service invoices (NFS-e), follow them by webhook and download the PDF and XML, from Elixir 1.16+.

- **Result-style, never raises.** Every API, network or timeout failure comes back as `{:error, %CorvoNfse.Error{}}` with `status`, `code`, `message`, `details`, `request_id` and `retry_after`.
- **Pagination built in.** `list/2` returns one page; `iterate/2` returns a `Stream` that follows `hasMore` and `nextCursor`.
- **Safe retries.** Issuing an invoice and sending an email accept an idempotency key.
- **Webhook verification in one call.** HMAC-SHA256 against the raw body, constant-time.
- The wire format is passed through unchanged: responses are plain maps with string keys, exactly as the server sent them. Library only, no CLI.

Covers the 128 operations of the public API contract 0.7.0 (NFS-e, NF-e, NFC-e and workspaces) (<https://corvo.tech/openapi.json>). Full API reference: <https://corvo.tech/en/docs>.

## Installation

```elixir
def deps do
  [
    {:corvo_nfse, "~> 0.7.0"}
  ]
end
```

## Quickstart

Start with a `corvo_test_...` key: invoices issued with it have no fiscal value.

```elixir
client = CorvoNfse.new(api_key: "corvo_test_...")  # or set CORVO_API_KEY

{:ok, page} = CorvoNfse.Resources.Companies.list(client, limit: 10)
page.data        #=> [%{"id" => "...", "legalName" => "..."}]
page.pagination  #=> %{"limit" => 10, "hasMore" => true, "nextCursor" => "eyJ..."}
```

`CorvoNfse.new/1` is the only call that raises (`ArgumentError`): it fails fast when no API key is configured or the base URL is invalid.

### Register a company

```elixir
{:ok, company} =
  CorvoNfse.Resources.Companies.create(client, %{
    "legalName" => "Empresa Exemplo Ltda",
    "taxId" => "11222333000181",
    "taxRegime" => "Simples Nacional",   # "MEI" | "Simples Nacional" (the only regimes Corvo serves)
    "simplesRate" => "6.54",              # required for Simples Nacional: effective DAS rate (%), ignored for MEI
    "municipalityCode" => "3550308",      # IBGE code, 7 digits
    "defaultServiceCode" => "010101"      # optional: used when an invoice omits service.code
  })
```

In `live`, also upload the A1 certificate with `CorvoNfse.Resources.Certificates.upload/4`. The company is ready when `company["status"] == "ready"` and `company["setupGaps"] == []`.

### Estimate the taxes before issuing

Nothing is issued, stored or charged.

```elixir
{:ok, estimate} =
  CorvoNfse.Resources.Invoices.calculate(client, %{
    "companyTaxId" => "11222333000181",
    "service" => %{"description" => "Consultoria"},
    "amount" => 1500,
    "competenceDate" => "2026-10-16"
  })

# estimate["status"] is "ready" or "blocked": a fiscal gap is data, not an error.
```

### Issue an invoice

Issuing is asynchronous: a successful call means the request was accepted, not that the invoice is authorized. Follow the status with `Invoices.get/2` or webhooks.

```elixir
{:ok, invoice} =
  CorvoNfse.Resources.Invoices.create(
    client,
    %{
      "companyTaxId" => "11222333000181",   # or "companyId"
      # "customer" is optional; when sent, "taxId" (CPF or CNPJ) is required.
      "customer" => %{"taxId" => "52998224725", "name" => "Cliente", "email" => "cliente@example.com"},
      "service" => %{"description" => "Consultoria"},  # code and city default to the company's
      "amount" => 150.5,
      "competenceDate" => "2026-10-16",
      "options" => %{"email" => %{"send" => true}}
    },
    idempotency_key: "order-42"   # the same key never issues twice
  )
```

Use `"options" => %{"type" => "SCHEDULE"}` with a future `competenceDate` (from tomorrow on) to schedule the issuance. In that case `{:ok, data}` is a **schedule** (snake_case fields), not an invoice: the note only exists when the schedule runs (09:00 America/Sao_Paulo, Monday to Friday). `"RECURRING"` repeats it, with `"recurrence" => %{"frequency" => "MONTHLY", "endsOn" => "2027-12-01"}`. See [Schedules](#schedules).

To declare a deduction from the ISS base, send `"deduction"` (greater than 0 and less than `amount` minus `discount`). The invoice is still issued for the full `amount`, and you are responsible for the declared value.

### Issue up to 50 invoices at once

`create_batch/2` takes 1 to 50 items (they can belong to different companies). Items are checked one by one: valid ones are saved together, invalid ones come back `"rejected"` and are not saved. Send an `"idempotencyKey"` per item, so repeating the batch after a timeout returns the saved ones with `"replayed"`.

```elixir
{:ok, batch} =
  CorvoNfse.Resources.Invoices.create_batch(client, [
    %{"companyTaxId" => "11222333000181", "idempotencyKey" => "sheet-row-2",
      "service" => %{"description" => "Consultoria"}, "amount" => 150.5, "competenceDate" => "2026-10-16"},
    %{"companyTaxId" => "11222333000181", "idempotencyKey" => "sheet-row-3",
      "service" => %{"description" => "Manutenção"}, "amount" => 300, "competenceDate" => "2026-10-16"}
  ])

for %{"status" => "rejected"} = result <- batch["results"] do
  IO.puts("#{result["index"]} #{result["error"]["code"]} #{result["error"]["message"]}")
end
```

The route allows 10 batches per minute per tenant (`429` with `Retry-After`).

### Cancel an invoice

```elixir
{:ok, invoice} =
  CorvoNfse.Resources.Invoices.cancel(client, "inv_1", "issue_error",
    description: "Wrong amount on the invoice"
  )
# reason: "issue_error" | "service_not_provided" | "other"
```

- `queued`: cancelled at once, `"status"` is `"cancelled"` with `"cancelledAt"` set.
- `authorized`: `"status"` is `"cancelling"` while the cancellation is processed at the Sefin. The issuance credit is not refunded.
- `processing`: stays `"processing"` with `"cancellationRequestedAt"` set and is cancelled once authorized.

The description (15 to 255 characters) is required for an authorized or processing invoice and optional for a queued one. Read the invoice again (or listen to the `nfse.invoice.cancelled` and `nfse.invoice.cancellation_rejected` webhooks) to see the outcome: `cancelled`, or back to `authorized` with `lastErrorCode` when the cancellation was rejected.

### NF-e and NFC-e

NF-e (goods, model 55) and NFC-e (sale to the consumer, model 65) use the same `Invoices` functions as the NFS-e: the `"type"` key (`"nfe"` or `"nfce"`) picks the document. Both are open to every account in the test environment (`corvo_test_` key); in production the API answers `NFE_PRODUCTION_DISABLED` until it is turned on. Corvo does not calculate taxes: you inform CFOP, NCM and CSOSN. Fill the company first with `Companies.update_nfe_settings/3`.

```elixir
alias CorvoNfse.Resources.{Companies, Invoices}

{:ok, _} = Companies.update_nfe_settings(client, company_id, %{"defaultCsosn" => "102", "defaultSeries" => 1})

nfe = %{
  "type" => "nfe",
  "companyId" => company_id,
  "recipient" => %{
    "taxId" => "52998224725", "name" => "Maria da Silva", "indIeDest" => 9,
    "address" => %{"street" => "Rua das Flores", "number" => "10", "district" => "Centro",
                   "zip" => "01001000", "cityCode" => "3550308", "city" => "São Paulo", "state" => "SP"}
  },
  "items" => [
    %{"code" => "SKU1", "description" => "Camiseta", "unit" => "UN", "quantity" => 2, "unitPrice" => 10,
      "ncm" => "61091000", "cfop" => "5102"}
  ],
  "payments" => [%{"tPag" => "17", "amount" => 20}]
}

# estimate the item taxes (a fiscal gap is data, not an error)
{:ok, estimate} = Invoices.calculate(client, nfe)
estimate["warnings"]          #=> [%{"code" => "...", "message" => "..."}]

# dry-run: checks everything, sends and charges nothing (422 lists each field in details)
{:ok, %{"accessKeyPreview" => _key}} = Invoices.validate(client, nfe)

# issue: needs an idempotency key; the answer is %{"type" => "nfe", "id" => ..., "status" => "queued"}
{:ok, %{"id" => id}} = Invoices.create(client, nfe, idempotency_key: "pedido-1042")

{:ok, note} = Invoices.get(client, id)       # note["status"]: "authorized" when done, note["type"] == "nfe"

# cancel an authorized note (justification of 15 to 255 characters)
{:ok, _} = Invoices.cancel_document(client, id, "Pedido cancelado pelo cliente antes da entrega")

# correction letter (CC-e), NF-e only (the NFC-e has none)
{:ok, _} = Invoices.correct(client, id, "Corrigir o endereço de entrega para Rua das Flores, 20")
```

An NFC-e is the same call with `"type" => "nfce"` (the `"recipient"` is optional, `"payments"` and `"items"` are as above) and, to issue off-line, `"contingency" => "offline"`. A rejected note is fixed with `Invoices.resubmit/3` (same number) or given up with `discard/2`; `sync/2` asks the SEFAZ about a note by its key. Skipped numbers: `Invoices.number_gaps/3`, and `Invoices.create_inutilization/3` voids a range (it cannot be undone). The webhook events are `nfe.document.*`, `nfce.document.*`, `nfe.inutilization.*` and the contingency ones (see `CorvoNfse.Types.Webhook.events/0`).

Look up a note by your own reference, of any type (`EXTERNAL_ID_AMBIGUOUS` with `error.details`, a list of `%{"id", "type", "status", "createdAt"}` when more than one has it, `404` when none):

```elixir
{:ok, invoice} = Invoices.get_by_external_id(client, "pedido-1042")
{:ok, page} = Invoices.list(client, type: "nfce", external_id: "pedido-1042")   # type: "nfse" | "nfe" | "nfce" | "all"
```

Saved products (`ServiceFavorites.create/3` with `"kind" => "product"`, `list(client, company_id, kind: "product")`) and saved customers (`Customers.update/3` accepts `"address"`, `"indIeDest"` and `"stateRegistration"`) avoid typing the same data again; `Schedules` takes `type: "nfe"` for scheduled NF-e.

### Sell on a marketplace (NF-e intermediary)

Save the platform once, then name it in the NF-e. `nfe` is the request of [NF-e and NFC-e](#nf-e-and-nfc-e).

```elixir
alias CorvoNfse.Resources.{Invoices, NfeMarketplaces}

{:ok, shop} =
  NfeMarketplaces.save(client, company_id, %{
    "name" => "Loja Exemplo",
    "cnpj" => "11.222.333/0001-81",   # of the platform
    "storeId" => "minha-loja"         # your store id there
  })

nfe = Map.merge(nfe, %{
  "indPres" => 2,   # optional: 2 is the default with an intermediary
  "intermediary" => %{"cnpj" => shop["cnpj"], "id" => shop["storeId"]}
})

{:ok, _} = Invoices.create(client, nfe, idempotency_key: "pedido-1043")
{:ok, shops} = NfeMarketplaces.list(client, company_id)
{:ok, _} = NfeMarketplaces.remove(client, company_id, shop["id"])
```

### MEI yearly limit

```elixir
alias CorvoNfse.Resources.MeiLimit

{:ok, limit} = MeiLimit.get(client, company_id, year: 2026)
limit["status"]   #=> "ok" | "near" | "exceeded" | "tolerance_exceeded"

# what was billed outside Corvo; replaces the previous value
{:ok, _} = MeiLimit.set_manual_revenue(client, company_id, %{"year" => 2026, "amount" => 12_500.50})
```

A note that passes the limit is still issued; the answer carries `"warnings"` (`MEI_LIMIT_EXCEEDED` or `MEI_LIMIT_TOLERANCE_EXCEEDED`).

### Workspaces (one for each of your clients)

A workspace keeps its own companies, notes, customers and webhooks, and uses your plan. It needs a `full_access` key and an **active paid plan**, with a test key too.

```elixir
alias CorvoNfse.Client
alias CorvoNfse.Resources.{Companies, Invoices, Workspaces}

# 1. create a workspace for a client (no API key is created, keep using yours)
{:ok, workspace} =
  Workspaces.create(client, %{"name" => "Padaria Exemplo", "externalId" => "cliente-42", "monthlyLimit" => 100})

# 2. store its id with your client record
workspace_id = workspace["id"]

# 3. issue an invoice for it: register the company in the workspace (and its certificate), then issue
padaria = Client.with_workspace(client, workspace_id)
{:ok, company} =
  Companies.create(padaria, %{
    "legalName" => "Padaria Exemplo Ltda",
    "taxId" => "11222333000181",
    "taxRegime" => "MEI",
    "municipalityCode" => "3550308"
  })

{:ok, invoice} =
  Invoices.create(padaria, %{
    "companyId" => company["id"],
    "customer" => %{"taxId" => "52998224725", "name" => "Cliente Exemplo"},
    "service" => %{"description" => "Consultoria"},
    "amount" => 150.5,
    "competenceDate" => "2026-12-25"
  }, idempotency_key: "pedido-1001")

# 4. read the usage of the plan and of each workspace
{:ok, usage} = Workspaces.usage(client)
for row <- usage["workspaces"], do: IO.puts("#{row["name"]}: #{row["used"]}")
```

The workspace can be chosen on the client (`CorvoNfse.new(workspace_id: id)`), with `Client.with_workspace/2` (a new client struct, also for a single call) or with `workspace_id:` in the `opts` of the functions that take them. Without it the workspace of the key is used; `Client.without_workspace/1` goes back to it from a bound client. An empty or blank id, or `Client.with_workspace(client, nil)`, raises `ArgumentError` before any request, so an unfilled variable never acts on another workspace (`workspace_id: nil` in `opts` keeps the client's). Asking in one workspace for something of another answers **404**; errors such as `ERROR_WORKSPACE_PLAN_REQUIRED` come back in `error.code`. To change one, `Workspaces.update/3`: an absent key is unchanged, `%{"monthlyLimit" => nil}` removes the limit. Webhook events carry `"workspaceId"`.

### Office mode (an accountant issues for many companies)

Off by default, and only where the installation offers it (`"proxyModeAvailable"`). One office certificate, plus the power of attorney each company grants.

```elixir
alias CorvoNfse.Resources.{Certificates, Companies, Settings}

{:ok, _} = Settings.update(client, %{"proxyMode" => true})
{:ok, cert} = Certificates.upload_office(client, {:file, "escritorio.p12"}, password)

{:ok, batch} =
  Companies.create_batch(
    client,
    [%{"cnpj" => "11222333000181", "aliquota" => "6.54"}],   # up to 100 rows
    certificate_id: cert["id"]
  )

batch["results"]   # one per row: "created", "exists" or "error" with a "code"

# companies whose power of attorney the government refused
{:ok, page} = Companies.list(client, proxy_status: "problem")

# at renewal every company moves to the new certificate
{:ok, %{"movedCompanies" => _, "holderChanged" => _}} =
  Certificates.replace_office(client, cert["id"], {:file, "novo.p12"}, password)
```

`Companies.update(client, id, %{"certificateId" => nil})` detaches a company from the office certificate; `Certificates.remove_office/2` only works when no company uses it.

### Export a service

With a customer outside Brazil, `service.foreignTrade` is required:

```elixir
{:ok, _} =
  CorvoNfse.Resources.Invoices.create(client, %{
    "companyTaxId" => "11222333000181",
    "customer" => %{
      "name" => "Example Inc",
      "foreign" => %{
        "country" => "US", "postalCode" => "10001", "city" => "New York", "region" => "NY",
        "street" => "Example Street", "number" => "100", "district" => "Midtown",
        "noTaxIdReason" => "not_required"
      }
    },
    "service" => %{
      "description" => "Software development",
      "foreignTrade" => %{
        "serviceMode" => "1", "relationship" => "0", "currency" => "220",
        "amountInCurrency" => 300.0, "supportMechanismProvider" => "01",
        "supportMechanismTaker" => "01", "temporaryGoodsMovement" => "1"
      }
    },
    "amount" => 1500,
    "competenceDate" => "2026-10-16"
  })
```

Saved customers abroad have `"taxId" => nil`; read them by `"id"`: `Customers.get(client, id)`.

### Look up a CNPJ and manage customers

```elixir
{:ok, cnpj} = CorvoNfse.Resources.Cnpj.lookup(client, "11222333000181")
cnpj["legalName"]

{:ok, page} = CorvoNfse.Resources.Customers.search(client, search: "ada", limit: 20)
{:ok, customer} = CorvoNfse.Resources.Customers.get(client, "52998224725")
{:ok, _} = CorvoNfse.Resources.Customers.update(client, "52998224725", %{"email" => "novo@example.com"})
{:ok, _} = CorvoNfse.Resources.Customers.remove(client, "52998224725")

{:ok, _favorite} =
  CorvoNfse.Resources.ServiceFavorites.create(client, company_id, %{
    "label" => "Consultoria", "serviceCode" => "010101", "description" => "Consultoria em TI"
  })
```

### Substitute an invoice, send the e-mail elsewhere, review

```elixir
{:ok, substitute} =
  CorvoNfse.Resources.Invoices.substitute(client, "inv_1", %{"description" => "Descricao corrigida"},
    idempotency_key: "sub-1"
  )

{:ok, _} = CorvoNfse.Resources.Invoices.send_email(client, "inv_1", email: "outro@example.com")
{:ok, _} = CorvoNfse.Resources.Invoices.review(client, "retry", ["inv_7"])  # invoices in manual_review
```

### Accountant package

```elixir
{:ok, _} = CorvoNfse.Resources.AccountantPackage.update(client, company_id, %{"accountantEmail" => "contador@example.com"})
{:ok, _} = CorvoNfse.Resources.AccountantPackage.send(client, company_id, "2026-10")
{:ok, %{body: zip}} = CorvoNfse.Resources.InvoicePackage.download(client, company_id, "2026-10")
```

### Schedules

```elixir
{:ok, page} = CorvoNfse.Resources.Schedules.list(client, status: "active")
{:ok, _} = CorvoNfse.Resources.Schedules.pause(client, "sch_1")
{:ok, runs} = CorvoNfse.Resources.Schedules.list_runs(client, "sch_1")
```

### Import a spreadsheet

```elixir
{:ok, %{body: template}} = CorvoNfse.Resources.Imports.download_template(client)
{:ok, job} = CorvoNfse.Resources.Imports.start(client, {:file, "notas.csv"}, company_id: company_id)
# poll Imports.get/2 until job["status"] == "ready", fix rows with update_row/4, then:
{:ok, _} = CorvoNfse.Resources.Imports.emit(client, job["id"], send_email: true)
```

### Plans and credits

Plan slugs are `free`, `solo`, `equipe`, `empresa` and `escala` (plus `self-hosted`); treat them as open strings and read the allowance from `monthlyCreditAllowance`.

```elixir
{:ok, %{"balance" => balance, "planRemaining" => plan, "avulsoBalance" => loose}} =
  CorvoNfse.Resources.Credits.balance(client)   # balance = plan notes left + loose notes

{:ok, %{"totalCents" => total}} = CorvoNfse.Resources.Credits.preview_purchase(client, 10)
```

### Webhook environments

A webhook created with a `corvo_test_` key only receives test events and cannot reach live webhooks; use a `corvo_live_` key to manage live ones. Destinations that resolve to private networks are refused.

### Handling errors

```elixir
case CorvoNfse.Resources.Companies.get(client, "comp_missing") do
  {:ok, company} ->
    company

  {:error, %CorvoNfse.Error{status: 404, code: code, request_id: request_id}} ->
    Logger.warning("not found code=#{code} request_id=#{request_id}")
end
```

`CorvoNfse.Error` fields: `status`, `code` (the API's `ERROR_*` code, or `http_<status>`, `network_error`, `timeout`, `invalid_json`), `message`, `details`, `request_id`, `retry_after` (seconds, on `429`).

### Pagination and streaming

```elixir
{:ok, stream} = CorvoNfse.Resources.Invoices.iterate(client, status: "authorized", limit: 50)

stream
|> Stream.take(200)
|> Enum.each(&index/1)
```

`iterate` fetches the first page eagerly: a failure there returns `{:error, %CorvoNfse.Error{}}` and nothing was streamed. If a page after the first fails while you consume the stream, the stream raises the `%CorvoNfse.Error{}`.

### Download the PDF or XML

The invoice must be `authorized` and have its documents ready.

```elixir
{:ok, %{body: pdf, mime_type: "application/pdf", file_name: file_name}} =
  CorvoNfse.Resources.Invoices.pdf(client, "inv_1")

File.write!(file_name, pdf)
```

### Verify webhooks

```elixir
[signature] = Plug.Conn.get_req_header(conn, "x-corvo-signature")
{:ok, raw_body, _conn} = Plug.Conn.read_body(conn)  # the raw bytes, not the parsed JSON

if CorvoNfse.Webhooks.verify_signature(raw_body, signature, secret) do
  # verified; deduplicate by the event id, the same event can arrive twice
end
```

`CorvoNfse.Types.Webhook.events/0` lists the 12 events you can subscribe to. The `webhook.test` event is only sent by `Webhooks.test/2`.

## Resources

| Resource | Operations |
|---|---|
| `CorvoNfse.Resources.Companies` | `create`, `create_batch`, `list`, `iterate`, `get`, `update`, `remove`, `nfe_settings`, `update_nfe_settings` |
| `CorvoNfse.Resources.Certificates` | `upload`, `list`, `remove`, `upload_office`, `list_office`, `replace_office`, `remove_office` |
| `CorvoNfse.Resources.Workspaces` | `create`, `list`, `iterate`, `get`, `update`, `usage` |
| `CorvoNfse.Resources.Settings` | `get`, `update` |
| `CorvoNfse.Resources.MeiLimit` | `get`, `set_manual_revenue` |
| `CorvoNfse.Resources.NfeMarketplaces` | `list`, `save`, `remove` |
| `CorvoNfse.Resources.Invoices` | `create`, `create_batch`, `calculate`, `validate`, `get`, `get_by_external_id`, `list`, `iterate`, `resubmit`, `sync`, `discard`, `events`, `pdf`, `xml`, `download_url`, `send_email`, `cancel`, `cancel_document`, `correct`, `substitute`, `overview`, `review`, `list_inutilizations`, `iterate_inutilizations`, `create_inutilization`, `number_gaps` |
| `CorvoNfse.Resources.InvoicePackage` | `summary`, `download` |
| `CorvoNfse.Resources.Customers` | `search`, `iterate`, `get`, `update`, `remove` |
| `CorvoNfse.Resources.Cnpj` | `lookup` |
| `CorvoNfse.Resources.ServiceFavorites` | `list`, `create`, `remove` |
| `CorvoNfse.Resources.AccountantPackage` | `get`, `update`, `send`, `list_sends` |
| `CorvoNfse.Resources.Schedules` | `list`, `iterate`, `get`, `update`, `pause`, `resume`, `cancel`, `list_runs`, `iterate_runs` |
| `CorvoNfse.Resources.Imports` | `start`, `list`, `get`, `emit`, `list_rows`, `iterate_rows`, `update_row`, `discard`, `download_template`, `download_errors` |
| `CorvoNfse.Resources.FiscalProfiles` | `list`, `upsert`, `approve` |
| `CorvoNfse.Resources.ServiceTaxProfiles` | `list`, `create`, `update`, `remove`, `approve` |
| `CorvoNfse.Resources.DpsSequence` | `get`, `set`, `check`, `confirm` |
| `CorvoNfse.Resources.FiscalPortal` | `status` |
| `CorvoNfse.Resources.Integrations` | `list_providers` |
| `CorvoNfse.Resources.IntegrationConnections` | `create`, `list`, `get`, `validate`, `update_credentials`, `activate`, `pause`, `disconnect`, `list_rules`, `replace_rules`, `list_events`, `list_operations` |
| `CorvoNfse.Resources.IntegrationOperations` | `complete_customer`, `retry`, `list_pending`, `get`, `ignore`, `resolve` |
| `CorvoNfse.Resources.Webhooks` | `list`, `create`, `remove`, `test` |
| `CorvoNfse.Resources.Webhooks.Deliveries` | `list`, `iterate`, `stats`, `retry` |
| `CorvoNfse.Resources.Credits` | `balance`, `plans`, `history`, `iterate_history`, `preview_purchase` |
| `CorvoNfse.Resources.Billing` | `plan`, `usage` |
| `CorvoNfse.Resources.Health` | `live` (and `ready`, which is not part of the contract) |
| `CorvoNfse.Resources.Plans` | `list`, `get` (public price catalog, no API key), `quote` |

Changing plans and the billing portal exist only in the dashboard, so they are not in the SDK. `CorvoNfse.Types.*` documents every wire type with `defstruct` and `@type`.

## Configuration

`CorvoNfse.new/1` options (with environment fallbacks):

| Option | Environment | Default |
|---|---|---|
| `:api_key` | `CORVO_API_KEY` | required |
| `:base_url` | `CORVO_BASE_URL` | `https://api.corvo.tech` |
| `:prefix` | `CORVO_API_PREFIX` | `"v1"` |
| `:receive_timeout` | none | 30_000 ms |
| `:allow_insecure_http` | none | `false` (`http://` only for loopback and private hosts) |

Auth is the `X-API-Key` header. Keys are `corvo_test_...` or `corvo_live_...` and belong to one account and environment; the key decides the environment.

## Development

```bash
mix deps.get
mix test      # the live contract test is excluded without env
mix format --check-formatted
mix credo --strict
```

`spec/openapi.json` is the vendored API contract (from `docs/openapi/openapi.json` in corvo-nfse). `test/corvo_nfse/openapi_coverage_test.exs` maps every `operationId` to an SDK function and checks its HTTP method, path, query and body against the contract: when the API changes, replace the file and the test names what is missing.

The contract test runs only when `CORVO_API_KEY` and `CORVO_BASE_URL` point to a reachable instance.

## License

MIT, see [LICENSE](LICENSE).
