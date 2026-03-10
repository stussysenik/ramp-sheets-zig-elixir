defmodule RestoSheetAI.Workspaces.OperationTest do
  use ExUnit.Case, async: true

  alias RestoSheetAI.Workspaces
  alias RestoSheetAI.Workspaces.Snapshot

  test "applies formula and formatting operations to a snapshot" do
    snapshot = Snapshot.default()

    {:ok, updated} =
      Workspaces.apply_ops(snapshot, [
        %{
          "action" => "write_formula",
          "sheet_id" => "weekly-sales",
          "cell" => "B10",
          "formula" => "=SUM(B2:B8)"
        },
        %{
          "action" => "format_range",
          "sheet_id" => "weekly-sales",
          "range" => "B10",
          "format" => "currency"
        }
      ])

    assert Snapshot.read_range(updated, "weekly-sales", "B10") == [["=SUM(B2:B8)"]]

    assert updated
           |> Snapshot.find_sheet("weekly-sales")
           |> Map.get("formats")
           |> Map.get("B10") == "currency"
  end
end
