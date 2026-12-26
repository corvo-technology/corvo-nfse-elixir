defmodule CorvoNfse.Resources.Settings do
  @moduledoc """
  Workspace settings of the office mode (`/v1/settings`): an accountant's office
  issues for many companies with one certificate and the power of attorney each
  company grants. The mode is off by default.

      {:ok, settings} = CorvoNfse.Resources.Settings.get(client)
      {:ok, _} = CorvoNfse.Resources.Settings.update(client, %{"proxyMode" => true})
  """

  alias CorvoNfse.{Client, Error, Transport}

  @doc "Reads the settings (`GET /v1/settings`), see `CorvoNfse.Types.Settings`."
  @spec get(Client.t()) :: {:ok, map()} | {:error, Error.t()}
  def get(client) do
    Transport.request(client, :get, "/settings")
  end

  @doc """
  Changes the settings (`PATCH /v1/settings`); omitted keys stay.

    * `"proxyMode"` - turns the office mode on or off. On fails with
      `ERROR_PROXY_MODE_UNAVAILABLE` when the installation does not offer it;
      off fails with `ERROR_PROXY_MODE_IN_USE` while companies still issue with
      an office certificate
    * `"defaultDpsSeries"` - DPS series of new companies (`"1"` to `"99999"`);
      `nil` goes back to the default of the mode
  """
  @spec update(Client.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def update(client, params) when is_map(params) do
    Transport.request(client, :patch, "/settings", json: params)
  end
end
