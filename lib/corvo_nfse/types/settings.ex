defmodule CorvoNfse.Types.Settings do
  @moduledoc "Wire shape of the workspace settings of the office mode (`GET /settings`)."

  defstruct [:proxyMode, :defaultDpsSeries, :effectiveDefaultDpsSeries, :proxyModeAvailable]

  @typedoc """
  `defaultDpsSeries` is what you set (`nil`: the default of the mode);
  `effectiveDefaultDpsSeries` is the series a new company really gets.
  """
  @type t :: %__MODULE__{
          proxyMode: boolean(),
          defaultDpsSeries: String.t() | nil,
          effectiveDefaultDpsSeries: String.t(),
          proxyModeAvailable: boolean()
        }
end
