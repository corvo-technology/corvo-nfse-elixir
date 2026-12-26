defmodule CorvoNfse.Resources.DpsSequence do
  @moduledoc """
  DPS numbering of a company (`/v1/companies/:id/dps-sequence`), to continue
  from the last note issued in another system. Setting a number below the
  current one fails with `DPS_NUMBER_BELOW_CURRENT`.
  """

  alias CorvoNfse.{Client, Error, Transport}

  @doc "Reads the `series` and the `lastNumber` used."
  @spec get(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def get(client, company_id) do
    Transport.request(client, :get, path(company_id))
  end

  @doc """
  Sets the last used number (`"lastNumber"`) and/or the `"series"` (`"1"` to
  `"99999"`), both optional. The series only changes before the company reserves
  its first DPS number (`ERROR_DPS_SERIES_LOCKED` after that) and its numbering
  starts from scratch.
  """
  @spec set(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def set(client, company_id, params) when is_map(params) do
    Transport.request(client, :put, path(company_id), json: params)
  end

  @doc """
  Asks the government which DPS numbers are already used from the current one
  on (`POST /v1/companies/:id/dps-sequence/check`). Answers `series`,
  `nextNumber`, `usedNumbers`, `suggestedNext`, `moreMayBeUsed` and `checkedAt`.
  """
  @spec check(Client.t(), String.t()) :: {:ok, map()} | {:error, Error.t()}
  def check(client, company_id) do
    Transport.request(client, :post, path(company_id) <> "/check")
  end

  @doc """
  Confirms the numbering (`POST /v1/companies/:id/dps-sequence/confirm`).
  Params (optional): `"lastNumber"`, the last number already used; without it
  the numbering stays as it is.
  """
  @spec confirm(Client.t(), String.t(), map()) :: {:ok, map()} | {:error, Error.t()}
  def confirm(client, company_id, params \\ %{}) when is_map(params) do
    Transport.request(client, :post, path(company_id) <> "/confirm", json: params)
  end

  defp path(company_id), do: "/companies/#{Transport.segment(company_id)}/dps-sequence"
end
