defmodule CorvoNfse.Types.Certificate do
  @moduledoc """
  Wire shape of an A1 (`.p12`) certificate: of a company or of the office.
  """

  defstruct [
    :id,
    :companyId,
    :serialNumber,
    :issuer,
    :subject,
    :fingerprint,
    :validFrom,
    :validUntil,
    :status,
    :createdAt,
    :purpose
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          # nil for an office certificate
          companyId: String.t() | nil,
          serialNumber: String.t(),
          issuer: String.t(),
          subject: String.t(),
          fingerprint: String.t(),
          validFrom: String.t(),
          validUntil: String.t(),
          status: String.t(),
          createdAt: String.t(),
          # "company" | "proxy" (treat as open)
          purpose: String.t()
        }

  @typedoc """
  An office certificate: `"id"`, `"purpose"` (`"proxy"`), `"status"`,
  `"serialNumber"`, `"issuer"`, `"validFrom"`, `"validUntil"`, `"holderName"`,
  `"holderKind"` (`"cpf"`, `"cnpj"` or `"unknown"`), `"companiesCount"` and
  `"createdAt"`. `Certificates.replace_office/5` adds `"movedCompanies"` and
  `"holderChanged"`.
  """
  @type proxy :: map()

  @typedoc """
  A `.p12` file plus password for `CorvoNfse.Resources.Certificates.upload/4`:

    * `{:file, path}` - reads the file from disk.
    * `{:binary, bytes}` - in-memory bytes; pass `file_name:` in the options.
  """
  @type upload_source :: {:file, Path.t()} | {:binary, binary()}
end
