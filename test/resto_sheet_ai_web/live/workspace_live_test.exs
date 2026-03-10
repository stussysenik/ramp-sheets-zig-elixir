defmodule RestoSheetAIWeb.WorkspaceLiveTest do
  use RestoSheetAIWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  import Mox

  test "renders the workspace and applies a rule-based labor cost prompt", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/")

    assert html =~ "RestoSheet AI"
    assert html =~ "Prime Cost Dashboard"

    view
    |> form("#chat-form", chat: %{prompt: "Calculate my labor cost percentage"})
    |> render_submit()

    assert render(view) =~ "Labor Cost %"
    assert render(view) =~ "Applied to workbook"
  end

  test "imports a csv file into a new worksheet", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    upload =
      file_input(view, "#csv-upload", :csv, [
        %{
          last_modified: 1_710_000_000_000,
          name: "toast_sales.csv",
          content: File.read!("test/support/fixtures/toast_sales.csv"),
          type: "text/csv"
        }
      ])

    assert render_upload(upload, "toast_sales.csv")

    view
    |> form("#csv-upload")
    |> render_submit()

    assert render(view) =~ "Imported toast_sales.csv into a new worksheet."
    assert render(view) =~ "toast sales"
  end

  test "exports through the configured Google client", %{conn: conn} do
    Application.put_env(
      :resto_sheet_ai,
      :google_sheets_client,
      RestoSheetAI.GoogleSheetsClientMock
    )

    on_exit(fn ->
      Application.put_env(
        :resto_sheet_ai,
        :google_sheets_client,
        RestoSheetAI.Integrations.GoogleSheets.DemoClient
      )
    end)

    expect(RestoSheetAI.GoogleSheetsClientMock, :export_workbook, fn _connection, workbook ->
      assert workbook.title == "Demo Bistro March Close"

      {:ok,
       %{
         external_file_id: "sheet-123",
         external_url: "https://docs.google.com/spreadsheets/d/sheet-123",
         metadata: %{"mode" => "mock"},
         payload: %{"properties" => %{"title" => workbook.title}}
       }}
    end)

    {:ok, view, _html} = live(conn, ~p"/")

    view
    |> element("#export-google")
    |> render_click()

    rendered = render(view)
    assert rendered =~ "Exported workbook to Google Sheets."
    assert rendered =~ "Open exported Google Sheet"
  end
end
