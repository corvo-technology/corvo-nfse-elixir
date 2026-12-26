defmodule CorvoNfse.Resources.ServiceFavorites do
  @moduledoc """
  Favorite services of a company (`/v1/companies/:companyId/service-favorites`).

      CorvoNfse.Resources.ServiceFavorites.create(client, company_id, %{
        "label" => "Consultoria",
        "serviceCode" => "010101",
        "description" => "Consultoria em TI"
      })
  """

  alias CorvoNfse.{Client, Error, Transport}

  @doc """
  Lists the favorites of a company. `kind:` is `"service"` (default) or
  `"product"` (the saved products of the NF-e and NFC-e).
  """
  @spec list(Client.t(), String.t(), [{:kind, String.t()} | Client.workspace_option()]) ::
          {:ok, [map()]} | {:error, Error.t()}
  def list(client, company_id, opts \\ []) do
    client = Client.scope(client, opts)

    Transport.request(client, :get, base(company_id), query: [kind: Keyword.get(opts, :kind)])
  end

  @doc """
  Saves a favorite service. Params: `"label"`, `"serviceCode"`,
  `"description"` (required) and `"municipalityCode"`, `"amountCents"` (optional).

  With `"kind" => "product"` it saves a product instead: `"description"`,
  `"ncm"` and `"unitPrice"` are required; `"code"`, `"gtin"`, `"cest"`,
  `"cfop"`, `"unit"`, `"csosn"` and `"origin"` are optional. Saving the same
  `"description"` again updates the product (up to 500 per company).
  """
  @spec create(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def create(client, company_id, params) when is_map(params) do
    Transport.request(client, :post, base(company_id), json: params)
  end

  @doc "Removes a favorite service or product."
  @spec remove(Client.t(), String.t(), String.t()) :: {:ok, map() | nil} | {:error, Error.t()}
  def remove(client, company_id, favorite_id) do
    Transport.request(client, :delete, base(company_id) <> "/" <> Transport.segment(favorite_id))
  end

  defp base(company_id), do: "/companies/#{Transport.segment(company_id)}/service-favorites"
end
