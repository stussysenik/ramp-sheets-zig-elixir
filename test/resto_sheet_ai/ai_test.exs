defmodule RestoSheetAI.AITest do
  use RestoSheetAI.DataCase, async: false

  import Mox

  alias RestoSheetAI.AI
  alias RestoSheetAI.Workspaces
  alias RestoSheetAI.Workspaces.Snapshot

  test "runs provider tool calls and checkpoints the workbook" do
    %{workbook: workbook} = Workspaces.ensure_demo_workspace!()

    Application.put_env(:resto_sheet_ai, :ai_provider, RestoSheetAI.AIProviderMock)

    on_exit(fn ->
      Application.put_env(:resto_sheet_ai, :ai_provider, RestoSheetAI.AI.RuleBasedProvider)
    end)

    expect(RestoSheetAI.AIProviderMock, :run, fn "Calculate labor cost", _snapshot, _opts ->
      {:ok,
       %{
         assistant_text: "Added the labor cost calculation.",
         tool_calls: [
           %{
             "action" => "write_cells",
             "sheet_id" => "weekly-sales",
             "cells" => [%{"cell" => "A12", "value" => "Labor Cost %"}]
           },
           %{
             "action" => "write_formula",
             "sheet_id" => "weekly-sales",
             "cell" => "B12",
             "formula" => "=SUM(C2:C8)/SUM(B2:B8)"
           }
         ],
         metadata: %{"mode" => "test"}
       }}
    end)

    AI.run(self(), workbook, "Calculate labor cost")

    assert_receive {:ai_run_started, _run_id}
    assert_receive {:ai_run_chunk, _run_id, "Added"}
    assert_receive {:ai_run_tool_plan, _run_id, tool_calls}
    assert length(tool_calls) == 2

    assert_receive {:ai_run_finished, _run_id, updated_workbook, _text, _tool_calls}

    assert Snapshot.read_range(updated_workbook.snapshot, "weekly-sales", "A12:B12") ==
             [["Labor Cost %", "=SUM(C2:C8)/SUM(B2:B8)"]]
  end
end
