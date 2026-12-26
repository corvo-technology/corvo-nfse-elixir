defmodule CorvoNfse.Types.Webhook do
  @moduledoc """
  Wire shapes of webhook configs, deliveries and delivery stats, plus the
  canonical list of webhook events.
  """

  @events [
    "nfse.invoice.authorized",
    "nfse.invoice.rejected",
    "nfse.invoice.failed",
    "nfse.invoice.reconciliation_required",
    "nfse.invoice.manual_review",
    "nfse.invoice.documents_ready",
    "nfse.invoice.email_sent",
    "nfse.invoice.email_failed",
    "nfse.invoice.fiscal_discrepancy",
    "nfse.invoice.cancelled",
    "nfse.invoice.cancellation_rejected",
    "nfse.invoice.taker_rejected",
    "nfe.document.authorized",
    "nfe.document.rejected",
    "nfe.document.denied",
    "nfe.document.failed",
    "nfe.document.reconciliation_required",
    "nfe.document.manual_review",
    "nfe.document.documents_ready",
    "nfe.document.email_sent",
    "nfe.document.email_failed",
    "nfe.document.cancelled",
    "nfe.document.cancellation_rejected",
    "nfe.document.corrected",
    "nfe.inutilization.completed",
    "nfe.inutilization.rejected",
    "nfce.document.authorized",
    "nfce.document.rejected",
    "nfce.document.denied",
    "nfce.document.failed",
    "nfce.document.reconciliation_required",
    "nfce.document.manual_review",
    "nfce.document.documents_ready",
    "nfce.document.email_sent",
    "nfce.document.email_failed",
    "nfce.document.cancelled",
    "nfce.document.cancellation_rejected",
    "nfce.inutilization.completed",
    "nfce.inutilization.rejected",
    "nfce.contingency.deadline_near",
    "nfe.contingency.entered",
    "nfe.contingency.exited"
  ]

  @typedoc """
  Webhook event wire value - one of the canonical 42 events from `events/0`: the 12 NFS-e events,
  the `nfe.document.*`, `nfe.inutilization.*`, `nfe.contingency.*`,
  `nfce.document.*`, `nfce.inutilization.*` and `nfce.contingency.deadline_near`
  events, and, for the NFS-e:
  `nfse.invoice.authorized`, `nfse.invoice.rejected`, `nfse.invoice.failed`,
  `nfse.invoice.reconciliation_required`, `nfse.invoice.manual_review`,
  `nfse.invoice.documents_ready`, `nfse.invoice.email_sent`,
  `nfse.invoice.email_failed`, `nfse.invoice.fiscal_discrepancy`,
  `nfse.invoice.cancelled`, `nfse.invoice.cancellation_rejected`,
  `nfse.invoice.taker_rejected` (the customer rejected the invoice on the
  portal). The
  `webhook.test` event is only sent by `Webhooks.test/2` and cannot be
  subscribed.
  """
  @type event :: String.t()

  @typedoc """
  Environment wire value: "test" | "live". A webhook created with an API key
  is tied to that key's environment and only receives its events: a
  `corvo_test_` key cannot reach live webhooks. Destinations that resolve to
  private, loopback, link-local, CGNAT or other non-public addresses are
  refused when registered and when delivered.
  """
  @type environment :: String.t()

  @doc "The canonical 42 webhook events (NFS-e, NF-e and NFC-e)."
  @spec events() :: [String.t()]
  def events, do: @events

  defstruct [:id, :url, :events, :active, :createdAt, :updatedAt]

  @type t :: %__MODULE__{
          id: String.t(),
          url: String.t(),
          events: [String.t()],
          active: boolean(),
          createdAt: String.t(),
          updatedAt: String.t()
        }

  @typedoc """
  A webhook config including its signing secret - returned only by
  `CorvoNfse.Resources.Webhooks.create/2`.
  """
  @type with_secret :: map()

  @typedoc "Params for `CorvoNfse.Resources.Webhooks.create/2`: `%{url:, events:}`."
  @type create_params :: map()

  @typedoc """
  Stats returned by `Deliveries.stats/2`: a plain JSON string-keyed map of
  integers under the keys `total`, `sent`, `failed`, `pending`, `delayed`.
  """
  @type delivery_stats :: %{optional(String.t()) => term()}

  defmodule Event do
    @moduledoc """
    The envelope Corvo POSTs to your endpoint (`WebhookEvent`). Verify the
    signature on the raw body first (`CorvoNfse.Webhooks.verify_signature/3`),
    then decode it: the result is a map with these string keys.

    `"workspaceId"` is the workspace where the event happened. It is always
    sent; only events stored before contract 0.7.0 lack it. The webhooks of
    your own workspace also receive the events of the workspaces that use your
    plan.
    """

    defstruct [:id, :type, :environment, :workspaceId, :createdAt, :data]

    @type t :: %__MODULE__{
            id: String.t(),
            type: String.t(),
            environment: CorvoNfse.Types.Webhook.environment(),
            workspaceId: String.t() | nil,
            createdAt: String.t(),
            data: map()
          }
  end

  defmodule Delivery do
    @moduledoc """
    Wire shape of a webhook delivery attempt. `payload` is the event envelope
    (see `CorvoNfse.Types.Webhook.Event`). `workspaceId` is present only on a
    delivery to your webhooks for an event of a workspace that uses your plan.
    """

    defstruct [
      :id,
      :tenantId,
      :webhookConfigId,
      :workspaceId,
      :eventType,
      :environment,
      :url,
      :payload,
      :statusCode,
      :responseBody,
      :errorMessage,
      :status,
      :durationMs,
      :retryCount,
      :nextRetryAt,
      :lastError,
      :createdAt
    ]

    @type t :: %__MODULE__{
            id: String.t(),
            tenantId: String.t(),
            webhookConfigId: String.t(),
            workspaceId: String.t() | nil,
            eventType: String.t(),
            environment: CorvoNfse.Types.Webhook.environment(),
            url: String.t(),
            payload: map(),
            statusCode: integer() | nil,
            responseBody: term(),
            errorMessage: String.t() | nil,
            status: String.t(),
            durationMs: integer() | nil,
            retryCount: integer(),
            nextRetryAt: String.t() | nil,
            lastError: String.t() | nil,
            createdAt: String.t()
          }
  end

  @type delivery :: Delivery.t()
end
