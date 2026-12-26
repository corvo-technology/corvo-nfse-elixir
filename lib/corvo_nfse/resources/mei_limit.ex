defmodule CorvoNfse.Resources.MeiLimit do
  @moduledoc """
  Yearly revenue limit of a MEI company (`/v1/companies/:id/mei-limit`).

      {:ok, limit} = CorvoNfse.Resources.MeiLimit.get(client, company_id, year: 2026)

  The answer is described in `CorvoNfse.Types.MeiLimit`. For a company whose
  current fiscal profile is not MEI only `"applicable" => false` and `"year"`
  come back.
  """

  alias CorvoNfse.{Client, Error, Transport}

  @doc """
  Reads how much of the limit was used (`GET /v1/companies/:id/mei-limit`).
  `year:` defaults to the current year.
  """
  @spec get(Client.t(), String.t(), [{:year, pos_integer()} | Client.workspace_option()]) ::
          {:ok, map()} | {:error, Error.t()}
  def get(client, company_id, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.request(client, :get, path(company_id), query: [year: Keyword.get(opts, :year)])
  end

  @doc """
  Sets what the company billed outside Corvo in a year
  (`PUT /v1/companies/:id/mei-limit/manual-revenue`). Params: `"year"` and
  `"amount"` in reais (both required). It replaces the previous value (`0`
  clears it) and answers like `get/3`.
  """
  @spec set_manual_revenue(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def set_manual_revenue(client, company_id, params) when is_map(params) do
    Transport.request(client, :put, path(company_id) <> "/manual-revenue", json: params)
  end

  defp path(company_id), do: "/companies/#{Transport.segment(company_id)}/mei-limit"
end
