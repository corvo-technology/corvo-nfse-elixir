defmodule CorvoNfse.Resources.NfeMarketplaces do
  @moduledoc """
  Marketplaces a company sells on (`/v1/companies/:companyId/nfe-marketplaces`),
  saved to fill the `"intermediary"` of an NF-e (see `CorvoNfse.Types.Nfe`).

      {:ok, marketplace} =
        CorvoNfse.Resources.NfeMarketplaces.save(client, company_id, %{
          "name" => "Loja Exemplo",
          "cnpj" => "11.222.333/0001-81",
          "storeId" => "minha-loja"
        })
  """

  alias CorvoNfse.{Client, Error, Transport}

  @doc "Lists the saved marketplaces of a company."
  @spec list(Client.t(), String.t()) :: {:ok, [map()]} | {:error, Error.t()}
  def list(client, company_id) do
    Transport.request(client, :get, base(company_id))
  end

  @doc """
  Saves a marketplace. Params (all required): `"name"`, `"cnpj"` of the
  platform (punctuation accepted) and `"storeId"`, your store id there. Saving
  the same CNPJ again updates it; up to 30 per company.

  Fails with `ERROR_MARKETPLACE_CNPJ_INVALID` (422) or
  `ERROR_MARKETPLACES_LIMIT` (409).
  """
  @spec save(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def save(client, company_id, params) when is_map(params) do
    Transport.request(client, :post, base(company_id), json: params)
  end

  @doc "Removes a saved marketplace; issued NF-e keep their intermediary."
  @spec remove(Client.t(), String.t(), String.t()) :: {:ok, map() | nil} | {:error, Error.t()}
  def remove(client, company_id, marketplace_id) do
    Transport.request(
      client,
      :delete,
      base(company_id) <> "/" <> Transport.segment(marketplace_id)
    )
  end

  defp base(company_id), do: "/companies/#{Transport.segment(company_id)}/nfe-marketplaces"
end
