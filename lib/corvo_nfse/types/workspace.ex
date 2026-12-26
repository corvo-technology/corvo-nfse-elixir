defmodule CorvoNfse.Types.Workspace do
  @moduledoc """
  Wire shapes of the workspaces and of their usage report. Responses come back
  as plain maps with these string keys.
  """

  defstruct [:id, :name, :externalId, :monthlyLimit, :used, :remaining, :createdAt]

  @typedoc """
  A workspace. `"monthlyLimit"` and `"remaining"` are `nil` without a limit;
  `"used"` counts the notes of the current billing period. Send `"id"` in the
  `Corvo-Workspace` header.
  """
  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          externalId: String.t() | nil,
          monthlyLimit: pos_integer() | nil,
          used: non_neg_integer(),
          remaining: non_neg_integer() | nil,
          createdAt: String.t()
        }

  @typedoc ~S(Params of `Workspaces.create/3`: `"name"`, `"externalId"`, `"monthlyLimit"`.)
  @type create_params :: map()

  @typedoc """
  Params of `Workspaces.update/3`. An absent key is unchanged;
  `"monthlyLimit" => nil` removes the limit.
  """
  @type update_params :: map()

  defmodule UsageRow do
    @moduledoc "One workspace in the usage report; `isPrincipal` marks the workspace of the plan."

    defstruct [:id, :name, :externalId, :monthlyLimit, :used, :remaining, :isPrincipal]

    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t(),
            externalId: String.t() | nil,
            monthlyLimit: pos_integer() | nil,
            used: non_neg_integer(),
            remaining: non_neg_integer() | nil,
            isPrincipal: boolean()
          }
  end

  defmodule UsageReport do
    @moduledoc "Wire shape of `GET /workspaces/usage`."

    defstruct [:periodStart, :periodEnd, :included, :used, :remaining, :workspaces]

    @typedoc """
    `"included"` is `nil` with the key of a workspace that uses another one's
    plan; `"workspaces"` is a list of `t:CorvoNfse.Types.Workspace.UsageRow.t/0`
    shaped maps.
    """
    @type t :: %__MODULE__{
            periodStart: String.t(),
            periodEnd: String.t(),
            included: non_neg_integer() | nil,
            used: non_neg_integer(),
            remaining: non_neg_integer() | nil,
            workspaces: [map()]
          }
  end

  @type usage_report :: UsageReport.t()
end
