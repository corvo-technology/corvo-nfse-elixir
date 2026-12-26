defmodule CorvoNfse.Resources.Workspaces do
  @moduledoc """
  Workspaces (`/v1/workspaces`): one for each company or client of your system,
  all using your plan. Each keeps its own companies, notes, customers and
  webhooks, and asking in one for something of another answers `404`.

  Act inside a workspace by binding the client to it
  (`CorvoNfse.Client.with_workspace/2`) or with the `workspace_id:` option.
  These routes themselves never receive the `Corvo-Workspace` header.

      {:ok, workspace} =
        CorvoNfse.Resources.Workspaces.create(client, %{"name" => "Padaria Exemplo"})

      scoped = CorvoNfse.Client.with_workspace(client, workspace["id"])
      {:ok, companies} = CorvoNfse.Resources.Companies.list(scoped)

  They need a `full_access` key, and creating needs an active paid plan, with a
  test key too. There is no delete in the API. Errors come back as
  `CorvoNfse.Error` with codes such as `ERROR_WORKSPACE_PLAN_REQUIRED` (403),
  `ERROR_WORKSPACE_LIMIT_REACHED`, `ERROR_WORKSPACE_EXTERNAL_ID_TAKEN` (409),
  `ERROR_WORKSPACE_NOT_FOUND` (404) and `ERROR_WORKSPACE_KEY_NOT_ALLOWED` (403).

  See `CorvoNfse.Types.Workspace` for the response shapes.
  """

  alias CorvoNfse.{Client, Error, Transport}
  alias CorvoNfse.Types.{Common, Workspace}

  @type list_option ::
          {:external_id, String.t()} | {:limit, pos_integer()} | {:cursor, String.t()}

  @doc """
  Creates a workspace that uses your plan (`POST /v1/workspaces`).

  Params: `"name"` (2 to 60 characters, required), `"externalId"` (your own
  reference, unique in your plan) and `"monthlyLimit"` (notes per billing
  period; absent or `nil` = no limit). Pass `idempotency_key:` to send the
  `Idempotency-Key` header. The same `externalId` or key again answers with the
  existing workspace, unchanged.

  `{:ok, workspace}` is the workspace itself: **no API key is created**, keep
  using yours.
  """
  @spec create(Client.t(), Workspace.create_params(), [{:idempotency_key, String.t()}]) ::
          {:ok, map()} | {:error, Error.t()}
  def create(client, params, opts \\ []) when is_map(params) do
    Transport.request(client, :post, "/workspaces",
      json: params,
      idempotency_key: Keyword.get(opts, :idempotency_key)
    )
  end

  @doc """
  Lists the workspaces that use your plan, newest first
  (`GET /v1/workspaces`). The workspace of the plan itself is not listed.

  `external_id:` returns only the workspace with that reference; `limit:` is 1
  to 1000 (default 50).
  """
  @spec list(Client.t(), [list_option()]) :: {:ok, Common.page()} | {:error, Error.t()}
  def list(client, opts \\ []) do
    Transport.list(client, "/workspaces", list_query(opts), :raw)
  end

  @doc """
  Lazily iterates every workspace across pages.

  The first page is fetched eagerly: `{:error, error}` means it failed and
  nothing was produced; `{:ok, stream}` yields workspaces one by one. A failure
  in a later page raises the `%CorvoNfse.Error{}` while consuming the stream.
  """
  @spec iterate(Client.t(), [list_option()]) :: {:ok, Enumerable.t()} | {:error, Error.t()}
  def iterate(client, opts \\ []) do
    Transport.paginate(client, "/workspaces", list_query(opts), :raw)
  end

  @doc "Reads one workspace (`GET /v1/workspaces/:id`)."
  @spec get(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def get(client, id), do: Transport.request(client, :get, path(id))

  @doc """
  Changes a workspace (`PATCH /v1/workspaces/:id`): `"name"`, `"externalId"`
  and `"monthlyLimit"`.

  A key that is absent is left unchanged; `"monthlyLimit" => nil` is sent as
  `null` and removes the limit:

      # rename, keeping the limit as it is
      Workspaces.update(client, id, %{"name" => "Novo nome"})

      # remove the limit
      Workspaces.update(client, id, %{"monthlyLimit" => nil})

  When you build the params from optional values, leave the key out instead of
  putting `nil` in it.
  """
  @spec update(Client.t(), String.t(), Workspace.update_params()) ::
          {:ok, map()} | {:error, Error.t()}
  def update(client, id, params) when is_map(params) do
    Transport.request(client, :patch, path(id), json: params)
  end

  @doc """
  Notes used in the billing period (`GET /v1/workspaces/usage`): the totals of
  the plan and one row per workspace. See
  `t:CorvoNfse.Types.Workspace.usage_report/0`.
  """
  @spec usage(Client.t()) :: {:ok, map()} | {:error, Error.t()}
  def usage(client), do: Transport.request(client, :get, "/workspaces/usage")

  defp path(id), do: "/workspaces/#{Transport.segment(id)}"

  defp list_query(opts) do
    [
      externalId: Keyword.get(opts, :external_id),
      limit: Keyword.get(opts, :limit),
      cursor: Keyword.get(opts, :cursor)
    ]
  end
end
