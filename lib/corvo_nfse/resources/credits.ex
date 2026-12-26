defmodule CorvoNfse.Resources.Credits do
  @moduledoc """
  Credit balance, purchasable plans and the credit ledger.

      CorvoNfse.Resources.Credits.balance(client)
      CorvoNfse.Resources.Credits.history(client, limit: 50)
  """

  alias CorvoNfse.{Client, Error, Transport}
  alias CorvoNfse.Types.Common

  @type list_option :: {:limit, pos_integer()} | {:cursor, String.t()} | Client.workspace_option()

  @doc """
  Reads the credit balance (`GET /v1/credits`).

  `"balance"` is the plan notes left (`"planRemaining"`) plus the loose notes
  bought separately (`"avulsoBalance"`). There is no overage billing, so
  `overageUnits` and `overageAmountCents` no longer exist.
  """
  @spec balance(Client.t()) :: {:ok, map()} | {:error, Error.t()}
  def balance(client) do
    Transport.request(client, :get, "/credits")
  end

  @doc """
  Lists credit plans (`GET /v1/credits/plans`).

  Treat `"slug"` as an open string (`free`, `solo`, `equipe`, `empresa`,
  `escala`, plus `self-hosted`); read the allowance from `"monthlyCreditAllowance"`.
  """
  @spec plans(Client.t(), [list_option()]) :: {:ok, Common.page()} | {:error, Error.t()}
  def plans(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.list(client, "/credits/plans", list_query(opts), :raw)
  end

  @doc """
  Prices a one-off purchase of `units` loose notes (`GET /v1/credits/purchase/preview?units=N`):
  `%{"units" => 10, "unitPriceCents" => 99, "totalCents" => 990}`.

  At least 3 notes, whole numbers. Buying is done in the dashboard.
  """
  @spec preview_purchase(Client.t(), pos_integer()) :: {:ok, map()} | {:error, Error.t()}
  def preview_purchase(client, units) do
    Transport.request(client, :get, "/credits/purchase/preview", query: [units: units])
  end

  @doc "Lists credit transactions (`GET /v1/credits/history`)."
  @spec history(Client.t(), [list_option()]) :: {:ok, Common.page()} | {:error, Error.t()}
  def history(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.list(client, "/credits/history", list_query(opts), :raw)
  end

  @doc """
  Lazily iterates every credit transaction across pages.

  The first page is fetched eagerly: `{:error, error}` means it failed and
  nothing was produced; `{:ok, stream}` yields transactions one by one. A
  failure in a later page raises the `%CorvoNfse.Error{}` while consuming the
  stream.
  """
  @spec iterate_history(Client.t(), [list_option()]) ::
          {:ok, Enumerable.t()} | {:error, Error.t()}
  def iterate_history(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.paginate(client, "/credits/history", list_query(opts), :raw)
  end

  defp list_query(opts) do
    [limit: Keyword.get(opts, :limit), cursor: Keyword.get(opts, :cursor)]
  end
end
