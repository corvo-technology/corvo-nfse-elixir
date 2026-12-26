defmodule CorvoNfse.Resources.IntegrationOperations do
  @moduledoc "Operations (sales) received by an integration connection (`/v1/integrations/operations`)."

  alias CorvoNfse.{Client, Error, Transport}

  @doc """
  Lists the sales of all connections that wait for you to complete them
  (`GET /v1/integrations/operations`). Options: `environment:` (`"test"` or
  `"live"`) and `limit:`.
  """
  @spec list_pending(Client.t(), [
          {:environment, String.t()} | {:limit, pos_integer()} | Client.workspace_option()
        ]) ::
          {:ok, [map()]} | {:error, Error.t()}
  def list_pending(client, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.request(client, :get, "/integrations/operations",
      query: [environment: Keyword.get(opts, :environment), limit: Keyword.get(opts, :limit)]
    )
  end

  @doc """
  Reads one sale, with the service its invoice would describe.
  `"remembersCustomer"` is `true` when confirming the customer also covers the
  next charges of the subscription. `"blockReason"` is free text (for example
  `"customer_memory_mismatch"`).
  """
  @spec get(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def get(client, id), do: Transport.request(client, :get, path(id))

  @doc """
  Marks a sale as one that needs no invoice
  (`POST /v1/integrations/operations/:id/ignore`). Params: `"reason"` (required,
  up to 200 characters).
  """
  @spec ignore(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def ignore(client, id, params) when is_map(params) do
    Transport.request(client, :post, path(id) <> "/ignore", json: params)
  end

  @doc """
  Completes the data of a sale and issues its invoice
  (`POST /v1/integrations/operations/:id/resolve`). Params: `"customer"`,
  `"service"` and `"sendEmail"`, all optional.
  """
  @spec resolve(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def resolve(client, id, params \\ %{}) when is_map(params) do
    Transport.request(client, :post, path(id) <> "/resolve", json: params)
  end

  @doc """
  Fills in the customer of an operation waiting for it. Params: `taxId`
  (required), `name` and `email`.
  """
  @spec complete_customer(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def complete_customer(client, id, params) when is_map(params) do
    Transport.request(client, :patch, path(id) <> "/customer", json: params)
  end

  @doc "Tries to issue the invoice of an operation again."
  @spec retry(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def retry(client, id), do: Transport.request(client, :post, path(id) <> "/retry")

  defp path(id), do: "/integrations/operations/#{Transport.segment(id)}"
end
