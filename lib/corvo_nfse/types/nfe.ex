defmodule CorvoNfse.Types.Nfe do
  @moduledoc """
  Wire shapes of the NF-e (model 55, goods) and the NFC-e (model 65, sale to
  the consumer), as plain string-keyed maps with the server's camelCase keys.

  Both go through the same routes as the NFS-e (`CorvoNfse.Resources.Invoices`):
  the `"type"` key (`"nfe"` or `"nfce"`) of the request picks the document, and
  an answer carries `"type"` too; an answer without it is an NFS-e. Corvo does
  not calculate the taxes of the note: you inform CFOP, NCM and CSOSN
  (`CorvoNfse.Resources.Invoices.calculate/2` only estimates them).

  ## Issue params (`Invoices.create/3`, `validate/3`, `resubmit/3`)

    * `"type"` (required) - `"nfe"` or `"nfce"`
    * `"companyId"` (required)
    * `"items"` (required, 1 to 990) - see `t:item/0`
    * `"payments"` (required, 1 to 100) - see `t:payment/0`
    * `"recipient"` - required for the NF-e (see `t:recipient/0`); optional for
      the NFC-e (`taxId`, `name`, `email`, `address`)
    * `"natOp"` (NF-e) - nature of the operation; defaults to the company's
    * `"change"` - the change (`vTroco`), up to 2 decimals
    * `"additionalInfo"` (up to 5000), `"externalId"` (up to 255)
    * `"sendEmail"` - send the XML and the DANFE after the authorization (default `true`)
    * NF-e: `"tpImp"` (DANFE layout: 1 portrait, 2 landscape) and, to schedule,
      `"options" => %{"type" => "SCHEDULE" | "RECURRING", "recurrence" => ...}`
      with `"competenceDate"`
    * NF-e: `"indPres"` (1, 2, 3, 4, 5 or 9; default 2 with an intermediary,
      else 1) and `"intermediary"` (see `t:intermediary/0`), for a sale on a
      marketplace. An invalid one is the issue `NFE_INTERMEDIARY_INVALID` in the
      `details` of `NFE_VALIDATION_FAILED`
    * NFC-e: `"indPres"` (1 in person, 4 delivery, 5 outside the establishment)
      and `"contingency" => "offline"` to issue off-line (answers `201` with
      `"contingency_pending"`, `"qrCode"`, `"xmlUrl"` and `"pdfUrl"`)

  `Invoices.create/3` with these params needs `idempotency_key:`.
  """

  @typedoc ~S(Document type wire value: "nfse" | "nfe" | "nfce".)
  @type document_type :: String.t()

  @typedoc """
  Status wire value: `"queued" | "contingency_pending" | "processing" |
  "authorized" | "rejected" | "denied" | "retry_pending" |
  "reconciliation_required" | "manual_review" | "cancelling" | "cancelled" |
  "discarded"`.
  """
  @type status :: String.t()

  @typedoc """
  An item of the note:

    * `"code"`, `"description"` (up to 120), `"unit"`, `"quantity"` (up to 4
      decimals) and `"unitPrice"` (up to 10 decimals)
    * `"ncm"` (8 digits) and `"cfop"` (4 digits: `5xxx` inside the state,
      `6xxx` for another state), `"cest"` and `"gtin"` (optional)
    * `"discount"`, `"freight"`, `"insurance"`, `"other"` (up to 2 decimals)
    * `"vTotTrib"` - approximate taxes (filled from the IBPT table when omitted)
    * `"tax"` - `%{"csosn" => "102" | "101" | "400" | "500", "pCredSN" => ...,
      "origin" => 0..8, "pisCst" => "49", "cofinsCst" => "49"}`; CSOSN 101 needs
      `pCredSN` (here or in the company settings) and 500 takes the optional
      `pST`, `vBCSTRet`, `vICMSSTRet` and `vICMSSubstituto`. Left out, the
      company defaults apply
  """
  @type item :: map()

  @typedoc """
  Recipient (NF-e): `"taxId"` (CPF or CNPJ), `"name"`, `"indIeDest"` (1
  contributor, needs `"stateRegistration"`; 2 exempt; 9 non-contributor),
  `"email"` and `"address"` (`"street"`, `"number"`, `"district"`, `"zip"`,
  `"cityCode"` IBGE, `"city"`, `"state"`, `"complement"`).
  """
  @type recipient :: map()

  @typedoc """
  The platform of a marketplace sale: `"cnpj"` of the platform and `"id"`, the
  seller id there (`idCadIntTran`). Not with `"indPres"` 5.
  """
  @type intermediary :: map()

  @typedoc """
  A saved marketplace (`CorvoNfse.Resources.NfeMarketplaces`): `"id"`,
  `"companyId"`, `"name"`, `"cnpj"`, `"storeId"` and `"createdAt"`.
  """
  @type marketplace :: map()

  @typedoc """
  A payment: `"tPag"` (2 digits, e.g. `"01"` cash, `"17"` Pix), `"amount"` and
  an optional `"card"` (`"tpIntegra"` 1 integrated, needs `"cnpj"` and `"cAut"`;
  2 not integrated; plus `"tBand"`). The payments minus `"change"` must equal
  the total of the note.
  """
  @type payment :: map()

  @typedoc """
  Result of issuing: `%{"type" => "nfe" | "nfce", "id" => id, "status" =>
  status}`, plus `"replayed" => true` when the same `Idempotency-Key` and body
  had already created it, and `"warnings"` when the note passes the MEI yearly
  limit.
  """
  @type accepted :: map()

  @typedoc """
  A warning of a fiscal calculation or validation: `%{"code" => code,
  "message" => message}`.
  """
  @type warning :: %{required(String.t()) => String.t()}

  @typedoc """
  Result of `Invoices.validate/3`: `%{"valid" => true, "accessKeyPreview" =>
  key}`, plus `"xml"` with `include_xml: true` and `"warnings"` when the note would pass
  the MEI yearly limit.
  """
  @type validation :: map()

  @typedoc """
  A correction letter or cancellation event: `"type"` (`"correction"` |
  `"cancellation"`), `"tpEvento"`, `"sequence"`, `"status"` (`"pending"` |
  `"pending_check"` | `"registered"` | `"rejected"`), `"text"`, `"protocol"`,
  `"cStat"` and `"xMotivo"`.
  """
  @type event :: map()

  @typedoc """
  An inutilization of a range of numbers: `"model"` (55 | 65), `"series"`,
  `"start"`, `"end"`, `"justification"`, `"status"` (`"pending"` |
  `"homologada"` | `"rejected"`), `"protocol"`, `"cStat"` and `"xMotivo"`.
  """
  @type inutilization :: map()

  @typedoc """
  A skipped range of numbers: `"companyId"`, `"series"`, `"start"` and `"end"`
  (inclusive; a single number has `start` equal to `end`).
  """
  @type number_gap :: map()

  @typedoc """
  NF-e/NFC-e settings of a company: `"defaultCsosn"`, `"defaultNatOp"`,
  `"defaultSeries"`, `"nfceDefaultSeries"`, `"defaultOrigin"`, `"pCredSN"`,
  `"crt"`, `"missing"` and `"readiness"`.
  """
  @type settings :: map()
end
