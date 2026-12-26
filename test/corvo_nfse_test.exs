defmodule CorvoNfseTest do
  use ExUnit.Case, async: true

  alias CorvoNfse.Types.Webhook

  test "exposes the package version" do
    assert CorvoNfse.version() == "0.7.0"
  end

  test "new/1 builds a configured client" do
    client = CorvoNfse.new(api_key: "corvo_test_" <> String.duplicate("a", 40))

    assert %CorvoNfse.Client{} = client
    assert client.base_url == "https://api.corvo.tech"
  end

  test "webhook events are the canonical 42" do
    events = Webhook.events()

    assert is_list(events)
    assert length(events) == 42
    assert Enum.all?(events, &is_binary/1)
    assert "nfse.invoice.fiscal_discrepancy" in events
    assert "nfse.invoice.cancelled" in events
    assert "nfse.invoice.cancellation_rejected" in events
    refute "webhook.test" in events
    assert "nfse.invoice.authorized" in events
    assert "nfe.document.corrected" in events
    assert "nfce.contingency.deadline_near" in events

    # function_exported?/3 returns false for modules that are compiled but not
    # yet loaded, so load it explicitly instead of relying on test order.
    Code.ensure_loaded!(CorvoNfse.Webhooks)
    assert function_exported?(CorvoNfse.Webhooks, :verify_signature, 3)
  end

  test "resource surface matches the shared contract exactly" do
    assert public_functions(CorvoNfse.Resources.Companies) ==
             [
               create: 2,
               create_batch: 2,
               create_batch: 3,
               get: 2,
               iterate: 1,
               iterate: 2,
               list: 1,
               list: 2,
               nfe_settings: 2,
               nfe_settings: 3,
               remove: 2,
               update: 3,
               update_nfe_settings: 3
             ]

    assert public_functions(CorvoNfse.Resources.Certificates) ==
             [
               list: 2,
               list: 3,
               list_office: 1,
               list_office: 2,
               remove: 3,
               remove_office: 2,
               replace_office: 4,
               replace_office: 5,
               upload: 4,
               upload: 5,
               upload_office: 3,
               upload_office: 4
             ]

    assert public_functions(CorvoNfse.Resources.Settings) == [get: 1, update: 2]

    assert public_functions(CorvoNfse.Resources.MeiLimit) ==
             [get: 2, get: 3, set_manual_revenue: 3]

    assert public_functions(CorvoNfse.Resources.NfeMarketplaces) ==
             [list: 2, remove: 3, save: 3]

    assert public_functions(CorvoNfse.Resources.Invoices) ==
             [
               calculate: 2,
               cancel: 3,
               cancel: 4,
               cancel_document: 3,
               correct: 3,
               create: 2,
               create: 3,
               create_batch: 2,
               create_inutilization: 2,
               create_inutilization: 3,
               discard: 2,
               download_url: 3,
               events: 2,
               events: 3,
               get: 2,
               get_by_external_id: 2,
               iterate: 1,
               iterate: 2,
               iterate_inutilizations: 1,
               iterate_inutilizations: 2,
               list: 1,
               list: 2,
               list_inutilizations: 1,
               list_inutilizations: 2,
               number_gaps: 2,
               number_gaps: 3,
               overview: 1,
               overview: 2,
               pdf: 2,
               pdf: 3,
               resubmit: 3,
               review: 3,
               send_email: 2,
               send_email: 3,
               substitute: 3,
               substitute: 4,
               sync: 2,
               validate: 2,
               validate: 3,
               xml: 2
             ]

    assert public_functions(CorvoNfse.Resources.Webhooks) ==
             [create: 2, list: 1, list: 2, remove: 2, test: 2]

    assert public_functions(CorvoNfse.Resources.Webhooks.Deliveries) ==
             [iterate: 1, iterate: 2, list: 1, list: 2, retry: 2, stats: 1, stats: 2]

    assert public_functions(CorvoNfse.Resources.Credits) ==
             [
               balance: 1,
               history: 1,
               history: 2,
               iterate_history: 1,
               iterate_history: 2,
               plans: 1,
               plans: 2,
               preview_purchase: 2
             ]

    assert public_functions(CorvoNfse.Resources.Billing) == [plan: 1, usage: 1]

    assert public_functions(CorvoNfse.Resources.Plans) == [
             get: 2,
             get: 3,
             list: 1,
             list: 2,
             quote: 2
           ]

    assert public_functions(CorvoNfse.Resources.Health) == [live: 1, ready: 1]
  end

  defp public_functions(module) do
    Code.ensure_loaded!(module)
    module.__info__(:functions) |> Enum.sort()
  end
end
