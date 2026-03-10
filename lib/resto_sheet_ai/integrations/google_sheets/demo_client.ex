defmodule RestoSheetAI.Integrations.GoogleSheets.DemoClient do
  @moduledoc false

  @behaviour RestoSheetAI.Integrations.GoogleSheets.Client

  alias RestoSheetAI.Integrations.GoogleSheets.Payload

  @impl true
  def export_workbook(_connection, workbook) do
    payload = Payload.from_snapshot(workbook.snapshot, workbook.title)

    {:ok,
     %{
       external_file_id: "demo-sheet-#{workbook.id}",
       external_url: "https://docs.google.com/spreadsheets/d/demo-sheet-#{workbook.id}",
       metadata: %{"mode" => "demo"},
       payload: payload
     }}
  end
end
