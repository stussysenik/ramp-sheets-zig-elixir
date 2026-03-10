defmodule RestoSheetAI.Integrations.GoogleSheets.PayloadTest do
  use ExUnit.Case, async: true

  alias RestoSheetAI.Integrations.GoogleSheets.Payload
  alias RestoSheetAI.Workspaces.Snapshot

  test "maps formulas and number formats into Google Sheets payloads" do
    payload = Payload.from_snapshot(Snapshot.default(), "Demo Export")

    assert payload["properties"]["title"] == "Demo Export"

    [sheet | _rest] = payload["sheets"]
    [block | _] = sheet["data"]
    [header, row | _] = block["rowData"]

    assert get_in(header, ["values", Access.at(0), "userEnteredValue", "stringValue"]) == "Week"
    assert get_in(row, ["values", Access.at(4), "userEnteredValue", "formulaValue"]) == "=D2/B2"

    assert get_in(row, ["values", Access.at(1), "userEnteredFormat", "numberFormat", "type"]) ==
             "CURRENCY"
  end
end
