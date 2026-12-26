# Changelog

All notable changes to `corvo_nfse` are documented here.

## 0.7.0

Follows the public API contract 0.7.0 (`spec/openapi.json`): **workspaces**; all 128 operations are
covered (5 new). No public function was removed or renamed and no arity changed. Release it only after
the API with contract 0.7.0 is live.

### Added

- `CorvoNfse.Resources.Workspaces`: `create/3`, `list/2`, `iterate/2`, `get/2`, `update/3` and `usage/1`.
- The optional `Corvo-Workspace` header: `workspace_id:` on `CorvoNfse.new/1`, `Client.with_workspace/2`,
  `Client.without_workspace/1`,
  and `workspace_id:` in the `opts` of the resource functions that have them. Never sent to
  `/workspaces*`, `/plans*` or `/health*`. Without it, requests are as before. `with_workspace/2` with
  `nil`, and an empty or blank id anywhere, raise `ArgumentError`.
- Types: `Types.Workspace` (with `UsageReport` and `UsageRow`) and `Types.Webhook.Event`; `workspaceId` on
  webhook events and deliveries; `shared` and the `workspace_limit_reached` reason on the quota status;
  the `"shared"` credit transaction source.
- New error codes, as open strings in `error.code`: `ERROR_WORKSPACE_*` and `ERROR_ACCOUNT_DELETION_PENDING`.

### Changed

- `Client.t()` has a new `workspace_id` field (`nil` by default).
- `Types.Webhook.Delivery` and `Types.Billing.QuotaStatus` have new fields (`workspaceId`, `shared`).

## 0.6.0

Follows the public API contract 0.6.0 (`spec/openapi.json`, including what is listed as unreleased
there): all 123 operations are covered (12 new). Additive only: no existing public function changed.
(There is no 0.5.0: the SDK number follows the contract number.)

### Added

- **Office mode:** `Settings.get/1` and `update/2`; `Certificates.list_office/2`, `upload_office/4`,
  `replace_office/5` and `remove_office/2`; `Companies.create_batch/3`; `proxy_status:` on
  `Companies.list/2` and `iterate/2`.
- **MEI yearly limit:** `MeiLimit.get/3` and `set_manual_revenue/3`; `"warnings"` on the issuing,
  calculate and validate answers.
- **NF-e marketplaces:** `NfeMarketplaces.list/2`, `save/3` and `remove/3`; `"indPres"` and
  `"intermediary"` in the NF-e request.
- New fields, documented and in `CorvoNfse.Types.*`: company `certificateId`, `dpsSeries`, `proxyStatus`,
  `proxyCheckedAt`, `proxyLastError`, `openingDate`; certificate `purpose`; invoice `certificate`,
  `authorizedBy`, `warnings`; customer abroad (`id`, `foreign`); `service.foreignTrade` and more
  `customer.address` keys; service tax profile `pisCofinsCst` and `approximateTaxRates`; DPS `series`;
  `simplesApuracao` `"ISS_MUNICIPAL"`; `remembersCustomer`; the extra fields of `Invoices.list/2` with `type: "all"`.
- The coverage test now also checks that every query parameter of the contract can be sent.

### Changed

- `Certificate.companyId` is `nil` for an office certificate.
- `lastNumber` is optional in `DpsSequence.set/3`.
- Every CNPJ field accepts the alphanumeric CNPJ; new error codes are open strings in `error.code`.

## 0.4.0

Follows the public API contract 0.4.0 (`spec/openapi.json`): all 111 operations are covered (17 new).
Additive only: no existing public function changed its meaning.

### Changed

- `Invoices.calculate/2` for products (`"type" => "nfe" | "nfce"`) returns the product calculation (documented); `Companies.nfe_settings/3` takes `check: "sefaz"`.
- `EXTERNAL_ID_AMBIGUOUS`: `error.details` is the list of matching notes (`id`, `type`, `status`, `createdAt`); an object in `details` is no longer passed through.

### Added

- **NF-e (model 55) and NFC-e (model 65)** through the same `Invoices` functions, picked by `"type" => "nfe" | "nfce"`:
  `create/3`, `calculate/2`, `get/2`, `list/2` (`type:`, `origin:`, `external_id:`), `events/3`, `pdf/3` (`layout:` for the NFC-e cupom).
- New `Invoices` functions: `validate/3` (dry-run), `resubmit/3` (`PUT`, fix a rejected note), `sync/2`, `discard/2`, `cancel_document/3`
  (justification), `correct/3` (correction letter, NF-e only), `get_by_external_id/2`, `list_inutilizations/2`,
  `iterate_inutilizations/2`, `create_inutilization/3` and `number_gaps/3`.
- `Companies.nfe_settings/2` and `Companies.update_nfe_settings/3`.
- `DpsSequence.check/2` and `DpsSequence.confirm/3` (check the numbering with the government).
- `IntegrationOperations.list_pending/2`, `get/2`, `ignore/3` and `resolve/3`.
- `ServiceFavorites.list/3` with `kind:` (`"product"` for the saved products); `create/3` takes `"kind" => "product"`.
- `type:` filter (`"nfse"` or `"nfe"`) on `Schedules.list/2` and `list_runs/3`; `invoice_id:`, `document_id:`, `event_type:` and
  `status:` filters on `Webhooks.Deliveries.list/2`.
- 30 new webhook events (`nfe.document.*`, `nfe.inutilization.*`, `nfe.contingency.*`, `nfce.document.*`,
  `nfce.inutilization.*`, `nfce.contingency.deadline_near`); `Types.Webhook.events/0` now lists the 42 events of the contract.
- `CorvoNfse.Types.Nfe` documents the NF-e/NFC-e request and response shapes (items, recipient, payments, warnings).

### Changed

- `CorvoNfse.Error` `details` can also be a map (e.g. `EXTERNAL_ID_AMBIGUOUS` has `%{"matches" => [...]}`); it was dropped before.
- `Webhook.events/0` returns 42 events instead of 12 (the 12 NFS-e ones are still there).

### Not breaking

- `Invoices.cancel/4` stays the NFS-e cancel (reason + description); use `cancel_document/3` for NF-e and NFC-e.

## 0.3.0

Follows the public API contract 0.3.0 (`spec/openapi.json`): all 94 operations are covered, and
`test/corvo_nfse/openapi_coverage_test.exs` fails when the contract has an operation the SDK lacks.
(The version jumps from 0.2.0 to 0.3.0 so the SDK number follows the contract number.)

### Contract corrections

- New public operations `plans_list` (`GET /plans`) and `plans_get` (`GET /plans/{slug}`): no API
  key needed; `Plans.list/2` and `Plans.get/3` accept `cycle:` (`monthly` or `annual`) and return `PlanPrice`.
- `InvoicePackage.summary/3`: `total` is a decimal string (`"1234.50"`), not a number.
- Nullable fields: company `tradeName`, `address*`, `municipalReg`, `defaultServiceCode` and tax rates;
  invoice `emailStatus`, `lastEmailStatus`, `cancellationReason`, `portalFlag`; `Invoices.calculate/2`
  `classification`, `applicability`, `calculation`. `nfseNumber`, `dpsNumber` and `DpsSequence.lastNumber` are int64.
- `Invoices.create_batch/3`: `results[].error.details` is a list of issues or an object.
- `Invoices.send_email/3` and `Imports.emit/3` send no body when there are no params.
- `Companies.update/3`: `taxId` is no longer accepted (the CNPJ is immutable).
- `Billing.plan/1`: `stripe_subscription` is a boolean; `pix_subscription` is an object or `null`.

### Breaking

- **Plan slugs** `developer`, `growth`, `scale` and `volume` are gone. They are now `free`,
  `solo`, `equipe`, `empresa` and `escala` (plus `self-hosted`). Treat the slug as an open string.
- **`Invoices.create/3` with `"options" => %{"type" => "SCHEDULE"}`** no longer answers with an invoice:
  `{:ok, data}` is a schedule (snake_case fields). `"RECURRING"` (with `"recurrence"`) is new and
  answers the same way. Follow the schedule with `Schedules`.
- **`Credits.balance/1`**: `overageUnits` and `overageAmountCents` were removed; `planRemaining` and
  `avulsoBalance` were added, and `balance` now includes the loose notes.
- **`Billing.plan/1`**: `usage.overage_units` and `usage.overage_amount_cents` were removed;
  `usage.avulso_balance`, `subscription.stripe_portal_available`, `stripe_subscription` and
  `pix_subscription` were added. A workspace without a plan answers `404` with `NO_PLAN_ASSIGNED`.
- **Credits purchase preview** is now `Credits.preview_purchase/2` (`GET /credits/purchase/preview?units=N`);
  the old `POST` only answered `410`.
- **Webhook events**: 12 types (`nfse.invoice.taker_rejected` is new). A test key can no longer reach
  live webhooks (webhooks are tied to the key's environment), and URLs that resolve to private
  networks are refused.
- Invoice fields follow the contract: `documentsReadyAt`, `documentsStatus`, `emailStatus`, `stage`,
  `lastEmailStatus` (not `documentsReady`/`lastEmail`); new `substitutesInvoiceId`,
  `substitutionDescription` and `portalFlag`.

### Added

- New resources: `Customers` (`search`, `iterate`, `get`, `update`, `remove`), `Cnpj.lookup/2`,
  `ServiceFavorites`, `AccountantPackage` (`get`, `update`, `send`, `list_sends`), `InvoicePackage`
  (`summary`, ZIP `download`), `Schedules` (`list`, `iterate`, `get`, `update`, `pause`, `resume`,
  `cancel`, `list_runs`, `iterate_runs`), `Imports` (multipart `start`, `list`, `get`, `emit`,
  `list_rows`, `iterate_rows`, `update_row`, `discard`, `download_template`, `download_errors`),
  `FiscalProfiles`, `ServiceTaxProfiles`, `DpsSequence`, `FiscalPortal.status/1`, `Integrations`,
  `IntegrationConnections` and `IntegrationOperations`.
- `Invoices.substitute/4`, `Invoices.overview/2`, `Invoices.review/3`, the `customer_tax_id:` list filter
  and the `email:` option of `Invoices.send_email/3`.
- `Credits.preview_purchase/2`.
- `CorvoNfse.Multipart` (shared multipart builder), `Types.Schedule`, `Types.Credits.PurchasePreview`.
- A `User-Agent: corvo-nfse-elixir/<version>` header on every request.
- Requests accept `PUT`.

### Changed

- CI checks formatting and also runs Elixir 1.18.
- Plan docs and the `Types` docs follow the new contract.

## 0.1.1

### Fixed

- Resources and list items are read straight from `data`: `Invoices.create/3`, `Invoices.get/2`
  and the invoice, event, plan and history lists no longer return `nil` items (the SDK looked for a
  `props` wrapper the API does not send).
- Type docs follow the API: optional customer and `service.code`, `discount`, `options.type`,
  `sendMunicipalReg`, `defaultServiceCode`, `scheduledFor`, `monthlyCreditAllowance`, the real
  credit transaction fields and `reason` on the quota status.
- `Types.Webhook.events/0` lists `nfse.invoice.fiscal_discrepancy` and no longer `webhook.test`, which
  cannot be subscribed.

### Added

- `Invoices.calculate/2` (pre-emission tax estimate) and `CorvoNfse.Resources.Plans` (public catalog).

## Unreleased

### Added

- `Invoices.create_batch/2` (`POST /v1/invoices/batches`, 1 to 50 items, per-item `idempotencyKey`).
- `Invoices.cancel/4` (`POST /v1/invoices/:id/cancel`), the `cancelling`/`cancelled` statuses and the
  `cancellation*` fields on the invoice.
- `deduction` on invoice params; `discount` and `deduction` on the invoice.
- `simplesRate` and `simplesIssRate` on company params.
- `Types.Webhook.events/0` lists 11 events (adds `nfse.invoice.cancelled` and
  `nfse.invoice.cancellation_rejected`).

### Changed

- Only `MEI` and `Simples Nacional` are documented as tax regimes (the API rejects the others).

### Contract changes

Cross-SDK contract changes (new/removed operations, envelope or error-code
changes) are synced from `corvo-nfse-node`, which is the source of truth. This
section records them per release; see the shared design spec for the process.

### Added

- Initial release: 28 API-key operations plus 2 public health checks.
- Envelope unwrapping (`data` / `none`), `204 -> nil`.
- Result-style `{:ok, data} | {:error, %CorvoNfse.Error{}}`.
- `iterate` streams with eager first page (`{:error, ...}` on first-page
  failure).
- `CorvoNfse.Webhooks.verify_signature/3` (HMAC-SHA256, constant-time).
