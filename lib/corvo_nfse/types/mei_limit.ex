defmodule CorvoNfse.Types.MeiLimit do
  @moduledoc "Wire shape of the yearly revenue limit of a MEI company."

  defstruct [
    :applicable,
    :year,
    :limit,
    :toleranceLimit,
    :proportional,
    :openingDate,
    :revenue,
    :remaining,
    :percentUsed,
    :status,
    :note
  ]

  @typedoc """
  Values in reais. Only `applicable` and `year` are present when `applicable`
  is `false`. `revenue` is `%{"total", "corvo", "portal", "manual"}`. `status`
  is `"ok" | "near" | "exceeded" | "tolerance_exceeded"` (treat as open).
  """
  @type t :: %__MODULE__{
          applicable: boolean(),
          year: integer(),
          limit: number() | nil,
          toleranceLimit: number() | nil,
          proportional: boolean() | nil,
          openingDate: String.t() | nil,
          revenue: map() | nil,
          remaining: number() | nil,
          percentUsed: number() | nil,
          status: String.t() | nil,
          note: String.t() | nil
        }

  @typedoc """
  A warning in the answer of `Invoices.calculate/2`, `validate/3` and
  `create/3` when the note passes the limit: `"code"` (`"MEI_LIMIT_EXCEEDED"`,
  `"MEI_LIMIT_TOLERANCE_EXCEEDED"`) and `"message"`. It never blocks the note.
  """
  @type warning :: %{required(String.t()) => String.t()}
end
