defmodule CorvoNfse.Resources.Invoices do
  @moduledoc """
  Invoice lifecycle for the three document types: NFS-e (the default), NF-e
  (model 55, `"type" => "nfe"`) and NFC-e (model 65, `"type" => "nfce"`).

  Create, create in batch, read (by id or by your own `externalId`), list,
  iterate, events, downloads, email, cancellation, substitution, overview and
  manual review (NFS-e), plus the NF-e/NFC-e routes: `validate/3` (dry-run),
  `resubmit/3`, `sync/2`, `discard/2`, `correct/3` (correction letter, NF-e
  only), `cancel_document/3`, `list_inutilizations/2`, `create_inutilization/3`
  and `number_gaps/3`.

  Resources come straight in the response `data`, so `{:ok, invoice}` is the
  invoice map itself (camelCase wire keys, unchanged).
  """

  alias CorvoNfse.{Client, Error, Transport}
  alias CorvoNfse.Types.{Common, Invoice}

  @type list_option ::
          {:company_id, String.t()}
          | {:status, Invoice.status()}
          | {:from, String.t()}
          | {:to, String.t()}
          | {:external_id, String.t()}
          | {:customer_tax_id, String.t()}
          | {:type, String.t()}
          | {:origin, String.t()}
          | {:limit, pos_integer()}
          | {:cursor, String.t()}
          | Client.workspace_option()

  @type inutilization_list_option ::
          {:type, String.t()}
          | {:company_id, String.t()}
          | {:status, String.t()}
          | {:limit, pos_integer()}
          | {:cursor, String.t()}
          | Client.workspace_option()

  @type option ::
          {:idempotency_key, String.t()}
          | {:limit, pos_integer()}
          | {:cursor, String.t()}
          | Client.workspace_option()

  @doc """
  Creates an invoice (`POST /v1/invoices`).

  Pass `idempotency_key:` to send the `Idempotency-Key` header. The response
  is `202 Accepted`.

  With `"type" => "nfe"` or `"nfce"` it issues an NF-e or an NFC-e (see
  `CorvoNfse.Types.Nfe`): the answer is `%{"type" => ..., "id" => ..., "status" => ...}`
  (`202`, or `201` for an NFC-e issued off-line); `idempotency_key:` is required.

  For an NFS-e, `{:ok, data}` is an invoice (`"status" => "queued"`) for
  `"options" => %{"type" => "IMMEDIATE"}` (the default). With `"SCHEDULE"` or
  `"RECURRING"` (the latter also takes `"options" => %{"recurrence" =>
  %{"frequency" => "WEEKLY" | "BIWEEKLY" | "MONTHLY", "endsOn" => ...}}`) it is
  a **schedule** instead (snake_case fields: `"kind"`, `"next_run_on"`, ...);
  the note only exists when the schedule runs. Follow it with
  `CorvoNfse.Resources.Schedules`.
  """
  @spec create(Client.t(), Invoice.create_params(), [
          {:idempotency_key, String.t()} | Client.workspace_option()
        ]) ::
          {:ok, Invoice.created()} | {:error, Error.t()}
  def create(client, params, opts \\ []) when is_map(params) do
    client = Client.scope(client, opts)

    Transport.request(client, :post, "/invoices",
      json: params,
      idempotency_key: Keyword.get(opts, :idempotency_key)
    )
  end

  @doc """
  Creates 1 to 50 invoices in one call (`POST /v1/invoices/batches`), for one
  company or several.

  Each item takes the keys of `create/3` plus an optional `"idempotencyKey"`
  (up to 255 characters); the `Idempotency-Key` header is not used by this
  route. Items are checked one by one: valid ones are saved together, invalid
  ones come back `"rejected"` and are not saved. Match each result's `"index"`
  to the item you sent, fix only the rejected ones and send them again.
  """
  @spec create_batch(Client.t(), [Invoice.batch_item()]) ::
          {:ok, Invoice.batch_summary()} | {:error, Error.t()}
  def create_batch(client, invoices) when is_list(invoices) do
    Transport.request(client, :post, "/invoices/batches", json: %{"invoices" => invoices})
  end

  @doc """
  Estimates the taxes of an invoice without issuing, storing or charging
  anything (`POST /v1/invoices/calculate`).

  Takes the same params as `create/3` (for an NFS-e) or, with
  `"type" => "nfe"` / `"nfce"`, the product params (`"items"`, `"companyId"`,
  ...) to estimate the item taxes: the answer is then a product calculation
  (`"items"` with `"nItem"`, `"vProd"`, `"vTotTrib"`, `"icmsSn"`,
  `"approximateTaxes"`, `"ibsCbs"` and `"warnings"`, plus `"totals"` and
  `"warnings"`), not the NFS-e shape. For an NFS-e a fiscal gap is not an error: the
  result has `"status" => "blocked"` with `"blocking"` and `"pendingFields"`.
  Money values are decimal strings.
  """
  @spec calculate(Client.t(), Invoice.create_params()) :: {:ok, map()} | {:error, Error.t()}
  def calculate(client, params) when is_map(params) do
    Transport.request(client, :post, "/invoices/calculate", json: params)
  end

  @doc """
  Reads an invoice (`GET /v1/invoices/:id`). The answer of an NF-e or an NFC-e
  carries `"type" => "nfe" | "nfce"`; an NFS-e has no `"type"`.
  """
  @spec get(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def get(client, id) do
    Transport.request(client, :get, "/invoices/#{Transport.segment(id)}")
  end

  @doc """
  Finds an invoice by your own reference (`GET /v1/invoices/external/:externalId`).

  Answers like `get/2`, for any type. An `externalId` is not unique: when more
  than one note has it, the error is `409` with the code `EXTERNAL_ID_AMBIGUOUS`
  and `error.details` listing the matches (`%{"id", "type", "status", "createdAt"}` each); with none, `404`.
  """
  @spec get_by_external_id(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def get_by_external_id(client, external_id) do
    Transport.request(client, :get, "/invoices/external/#{Transport.segment(external_id)}")
  end

  @doc """
  Lists invoices (`GET /v1/invoices`) with cursor pagination.

  `type:` is `"nfse"` (default), `"nfe"`, `"nfce"` or `"all"` (every type in
  one summary shape); `origin:` is `"dashboard"`, `"api"`, `"integration"`,
  `"schedule"` or `"import"`. `external_id:` works for every type. With
  `type: "all"`, only `company_id:`, `status:`, `external_id:` and `origin:`
  (`"integration"`, `"schedule"` or `"import"`) apply, and each item also has
  `"customerName"`, `"description"`, `"itemCount"`, `"scheduledFor"`,
  `"portalFlag"`, `"errorCode"` and `"errorMessage"` (all nullable).

  Filters use snake_case options (`company_id:`, `external_id:`) and are sent
  on the wire as `companyId`, `externalId`, etc.
  """
  @spec list(Client.t(), [list_option()]) :: {:ok, Common.page()} | {:error, Error.t()}
  def list(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.list(client, "/invoices", list_query(opts), :raw)
  end

  @doc """
  Lazily iterates every invoice across pages.

  The first page is fetched eagerly: `{:error, error}` means it failed and
  nothing was produced; `{:ok, stream}` yields invoices one by one. A failure
  in a later page raises the `%CorvoNfse.Error{}` while consuming the stream.
  """
  @spec iterate(Client.t(), [list_option()]) :: {:ok, Enumerable.t()} | {:error, Error.t()}
  def iterate(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.paginate(client, "/invoices", list_query(opts), :raw)
  end

  @doc "Lists an invoice's events (`GET /v1/invoices/:id/events`)."
  @spec events(Client.t(), String.t(), [option()]) :: {:ok, Common.page()} | {:error, Error.t()}
  def events(client, id, opts \\ []) do
    client = Client.scope(client, opts)

    query = [limit: Keyword.get(opts, :limit), cursor: Keyword.get(opts, :cursor)]

    Transport.list(client, "/invoices/#{Transport.segment(id)}/events", query, :raw)
  end

  @doc """
  Downloads the invoice PDF (`GET /v1/invoices/:id/pdf`) as raw bytes.

  `layout:` (`"80mm"` default, or `"a4"`) is the paper of an NFC-e cupom; NFS-e
  and NF-e ignore it.
  """
  @spec pdf(Client.t(), String.t(), [{:layout, String.t()} | Client.workspace_option()]) ::
          {:ok, Invoice.download()} | {:error, Error.t()}
  def pdf(client, id, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.request_raw(client, :get, "/invoices/#{Transport.segment(id)}/pdf",
      query: [layout: Keyword.get(opts, :layout)]
    )
  end

  @doc "Downloads the invoice XML (`GET /v1/invoices/:id/xml`) as raw bytes."
  @spec xml(Client.t(), String.t()) :: {:ok, Invoice.download()} | {:error, Error.t()}
  def xml(client, id) do
    Transport.request_raw(client, :get, "/invoices/#{Transport.segment(id)}/xml")
  end

  @doc """
  Creates a short-lived signed download URL
  (`POST /v1/invoices/:id/download-url`).

  `format` is `:pdf` or `:xml` (sent as `"pdf"`/`"xml"`).
  """
  @spec download_url(Client.t(), String.t(), Invoice.download_format()) ::
          {:ok, map()} | {:error, Error.t()}
  def download_url(client, id, format) do
    Transport.request(client, :post, "/invoices/#{Transport.segment(id)}/download-url",
      json: %{format: format}
    )
  end

  @doc """
  Cancels an invoice (`POST /v1/invoices/:id/cancel`).

  `reason` is `"issue_error"`, `"service_not_provided"` or `"other"`. The
  `description:` option (15 to 255 characters) is required to cancel an
  authorized or processing invoice and optional for a queued one.

  A queued invoice is cancelled at once (`"status" => "cancelled"`); an
  authorized one moves to `"cancelling"` while the cancellation is processed,
  and a processing one stays `"processing"` with `"cancellationRequestedAt"`
  set. Call `get/2` later: `"cancelled"` when done, or back to `"authorized"`
  with `"lastErrorCode"` when the cancellation was rejected.
  """
  @spec cancel(Client.t(), String.t(), Invoice.cancellation_reason(), [
          {:description, String.t()} | Client.workspace_option()
        ]) ::
          {:ok, map()} | {:error, Error.t()}
  def cancel(client, id, reason, opts \\ []) do
    client = Client.scope(client, opts)

    body =
      case Keyword.get(opts, :description) do
        nil -> %{"reason" => reason}
        description -> %{"reason" => reason, "description" => description}
      end

    Transport.request(client, :post, "/invoices/#{Transport.segment(id)}/cancel", json: body)
  end

  @doc """
  Triggers the fiscal document email (`POST /v1/invoices/:id/email`).

  Pass `idempotency_key:` to send the `Idempotency-Key` header, and `email:`
  to send to another address than the customer's. The response is
  `202 Accepted`.
  """
  @spec send_email(Client.t(), String.t(), [
          {:idempotency_key, String.t()} | {:email, String.t()} | Client.workspace_option()
        ]) ::
          {:ok, map()} | {:error, Error.t()}
  def send_email(client, id, opts \\ []) do
    client = Client.scope(client, opts)

    json =
      case Keyword.get(opts, :email) do
        nil -> []
        email -> [json: %{"email" => email}]
      end

    Transport.request(
      client,
      :post,
      "/invoices/#{Transport.segment(id)}/email",
      [idempotency_key: Keyword.get(opts, :idempotency_key)] ++ json
    )
  end

  @doc """
  Substitutes an authorized invoice with a corrected one
  (`POST /v1/invoices/:id/substitute`, answers `202` with the new invoice).

  `params` takes `"description"` (why, required) and, to change them,
  `"service" => %{"description" => ...}`, `"purchaseOrder"` and `"notes"`.
  Pass `idempotency_key:` to send the `Idempotency-Key` header. A non-substitutable
  invoice fails with `ERROR_INVOICE_NOT_SUBSTITUTABLE`.
  """
  @spec substitute(Client.t(), String.t(), map(), [
          {:idempotency_key, String.t()} | Client.workspace_option()
        ]) ::
          {:ok, map()} | {:error, Error.t()}
  def substitute(client, id, params, opts \\ []) when is_map(params) do
    client = Client.scope(client, opts)

    Transport.request(client, :post, "/invoices/#{Transport.segment(id)}/substitute",
      json: params,
      idempotency_key: Keyword.get(opts, :idempotency_key)
    )
  end

  @doc """
  Counts and totals of the tenant's invoices (`GET /v1/invoices/overview`).

  `period:` is `"7d"` (default) or `"30d"`.
  """
  @spec overview(Client.t(), [{:period, String.t()} | Client.workspace_option()]) ::
          {:ok, map()} | {:error, Error.t()}
  def overview(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.request(client, :get, "/invoices/overview",
      query: [period: Keyword.get(opts, :period)]
    )
  end

  @doc """
  Resolves invoices stuck in `manual_review` (`POST /v1/invoices/review`,
  up to 100, answers `202`).

  `action` is `"retry"` or `"discard"`.
  """
  @spec review(Client.t(), String.t(), [String.t()]) :: {:ok, map()} | {:error, Error.t()}
  def review(client, action, invoice_ids) when is_list(invoice_ids) do
    Transport.request(client, :post, "/invoices/review",
      json: %{"action" => action, "invoiceIds" => invoice_ids}
    )
  end

  @doc """
  Dry-run of an NF-e or NFC-e (`POST /v1/invoices/validate`): runs the company
  checks and every validator, and sends, saves and charges nothing.

  `params` is the body of `create/3` with `"type" => "nfe"` or `"nfce"`.
  `{:ok, %{"valid" => true, "accessKeyPreview" => key}}`, or a `422` error with
  every problem in `details`. `include_xml: true` also returns the preview `"xml"`.
  """
  @spec validate(Client.t(), map(), [{:include_xml, boolean()} | Client.workspace_option()]) ::
          {:ok, map()} | {:error, Error.t()}
  def validate(client, params, opts \\ []) when is_map(params) do
    client = Client.scope(client, opts)

    query =
      if Keyword.get(opts, :include_xml), do: [includeXml: "true"], else: []

    Transport.request(client, :post, "/invoices/validate", json: params, query: query)
  end

  @doc """
  Fixes a rejected NF-e or NFC-e and sends it again (`PUT /v1/invoices/:id`).

  The body is the same as `create/3` with `"type" => "nfe"` (or `"nfce"`); the
  number is kept and a new access key is drawn. Answers `202` (`"queued"`), or
  `200` with `"replayed" => true` when the same body was already sent. Any
  other state fails with `NFE_INVALID_STATE`.
  """
  @spec resubmit(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def resubmit(client, id, params) when is_map(params) do
    Transport.request(client, :put, "/invoices/#{Transport.segment(id)}", json: params)
  end

  @doc """
  Asks the SEFAZ about an NF-e by its access key (`POST /v1/invoices/:id/sync`),
  for a note stuck in `manual_review` or `reconciliation_required`.
  """
  @spec sync(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def sync(client, id) do
    Transport.request(client, :post, "/invoices/#{Transport.segment(id)}/sync")
  end

  @doc """
  Gives up a rejected NF-e or NFC-e (`POST /v1/invoices/:id/discard`). It is
  final; the number of a discarded note needs an inutilization.
  """
  @spec discard(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def discard(client, id) do
    Transport.request(client, :post, "/invoices/#{Transport.segment(id)}/discard")
  end

  @doc """
  Cancels an authorized NF-e or NFC-e (`POST /v1/invoices/:id/cancel`).

  `justification` has 15 to 255 characters (`JUSTIFICATION_LENGTH`). Answers
  `202` with `"cancelling"`; the webhook `nfe.document.cancelled` (or
  `nfce.document.cancelled`) tells when the SEFAZ registers it. An NFC-e is
  meant to be cancelled within 30 minutes of the authorization. For an NFS-e
  use `cancel/4`.
  """
  @spec cancel_document(Client.t(), String.t(), String.t()) ::
          {:ok, map()} | {:error, Error.t()}
  def cancel_document(client, id, justification) do
    Transport.request(client, :post, "/invoices/#{Transport.segment(id)}/cancel",
      json: %{"justification" => justification}
    )
  end

  @doc """
  Sends a correction letter (CC-e) for an authorized NF-e
  (`POST /v1/invoices/:id/corrections`, answers `202`).

  `correction` has 15 to 1000 characters (`CORRECTION_LENGTH`); up to 20 letters
  per note (`CORRECTION_LIMIT_REACHED`). The NFC-e has no correction letter
  (`INVOICE_OPERATION_NOT_SUPPORTED`). The result is in `events/3` and in the
  webhook `nfe.document.corrected`.
  """
  @spec correct(Client.t(), String.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def correct(client, id, correction) do
    Transport.request(client, :post, "/invoices/#{Transport.segment(id)}/corrections",
      json: %{"correction" => correction}
    )
  end

  @doc """
  Lists the inutilizations of NF-e or NFC-e numbers
  (`GET /v1/invoices/inutilizations`) with cursor pagination.

  `type:` (`"nfe"` or `"nfce"`) is required; `company_id:` and `status:`
  (`"pending"`, `"homologada"` or `"rejected"`) filter.
  """
  @spec list_inutilizations(Client.t(), [inutilization_list_option()]) ::
          {:ok, Common.page()} | {:error, Error.t()}
  def list_inutilizations(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.list(client, "/invoices/inutilizations", inutilization_query(opts), :raw)
  end

  @doc "Lazily iterates every inutilization across pages (see `list_inutilizations/2`)."
  @spec iterate_inutilizations(Client.t(), [inutilization_list_option()]) ::
          {:ok, Enumerable.t()} | {:error, Error.t()}
  def iterate_inutilizations(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.paginate(client, "/invoices/inutilizations", inutilization_query(opts), :raw)
  end

  @doc """
  Voids a range of numbers that will never be used
  (`POST /v1/invoices/inutilizations`, answers `202` with the request in `pending`).

  `params`: `"type"` (`"nfe"` or `"nfce"`), `"companyId"`, `"series"`, `"start"`,
  `"end"` (1 to 999999999, start before end) and `"justification"` (15 to 255
  characters). It cannot be undone. Pass `idempotency_key:` to send the
  `Idempotency-Key` header.
  """
  @spec create_inutilization(Client.t(), map(), [
          {:idempotency_key, String.t()} | Client.workspace_option()
        ]) ::
          {:ok, map()} | {:error, Error.t()}
  def create_inutilization(client, params, opts \\ []) when is_map(params) do
    client = Client.scope(client, opts)

    Transport.request(client, :post, "/invoices/inutilizations",
      json: params,
      idempotency_key: Keyword.get(opts, :idempotency_key)
    )
  end

  @doc """
  Lists the skipped numbers (`GET /v1/invoices/number-gaps`) of the NF-e or
  NFC-e numbering: `type` is `"nfe"` or `"nfce"`; `company_id:` filters.
  Each gap is `%{"companyId", "series", "start", "end"}` (inclusive).
  """
  @spec number_gaps(Client.t(), String.t(), [
          {:company_id, String.t()} | Client.workspace_option()
        ]) ::
          {:ok, [map()]} | {:error, Error.t()}
  def number_gaps(client, type, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.request(client, :get, "/invoices/number-gaps",
      query: [type: type, companyId: Keyword.get(opts, :company_id)]
    )
  end

  defp inutilization_query(opts) do
    [
      type: Keyword.get(opts, :type),
      companyId: Keyword.get(opts, :company_id),
      status: Keyword.get(opts, :status),
      limit: Keyword.get(opts, :limit),
      cursor: Keyword.get(opts, :cursor)
    ]
  end

  defp list_query(opts) do
    [
      companyId: Keyword.get(opts, :company_id),
      status: Keyword.get(opts, :status),
      from: Keyword.get(opts, :from),
      to: Keyword.get(opts, :to),
      externalId: Keyword.get(opts, :external_id),
      customerTaxId: Keyword.get(opts, :customer_tax_id),
      type: Keyword.get(opts, :type),
      origin: Keyword.get(opts, :origin),
      limit: Keyword.get(opts, :limit),
      cursor: Keyword.get(opts, :cursor)
    ]
  end
end
