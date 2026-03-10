defmodule RestoSheetAI.Workspaces.Operation do
  @moduledoc false

  alias RestoSheetAI.Workspaces.Snapshot

  def apply(snapshot, ops) when is_list(ops) do
    Enum.reduce_while(ops, {:ok, Snapshot.normalize(snapshot)}, fn op, {:ok, acc} ->
      case apply_op(acc, op) do
        {:ok, next} -> {:cont, {:ok, next}}
        error -> {:halt, error}
      end
    end)
  end

  def apply(snapshot, _ops), do: {:ok, Snapshot.normalize(snapshot)}

  defp apply_op(snapshot, %{"action" => "write_cells", "sheet_id" => sheet_id, "cells" => cells}) do
    Snapshot.write_cells(snapshot, sheet_id, cells)
  end

  defp apply_op(snapshot, %{
         "action" => "write_formula",
         "sheet_id" => sheet_id,
         "cell" => cell,
         "formula" => formula
       }) do
    Snapshot.write_cell(snapshot, sheet_id, cell, formula)
  end

  defp apply_op(snapshot, %{
         "action" => "format_range",
         "sheet_id" => sheet_id,
         "range" => range,
         "format" => format
       }) do
    Snapshot.format_range(snapshot, sheet_id, range, format)
  end

  defp apply_op(snapshot, %{"action" => "insert_sheet", "sheet" => sheet}) do
    Snapshot.insert_sheet(snapshot, sheet)
  end

  defp apply_op(
         snapshot,
         %{
           "action" => "append_table",
           "sheet_id" => sheet_id,
           "start_cell" => start_cell,
           "headers" => headers,
           "rows" => rows
         }
       ) do
    Snapshot.append_table(snapshot, sheet_id, start_cell, headers, rows)
  end

  defp apply_op(
         snapshot,
         %{
           "action" => "create_summary_block",
           "sheet_id" => sheet_id,
           "start_cell" => start_cell,
           "title" => title,
           "rows" => rows
         }
       ) do
    Snapshot.create_summary_block(snapshot, sheet_id, start_cell, title, rows)
  end

  defp apply_op(snapshot, %{"action" => "set_active_sheet", "sheet_id" => sheet_id}) do
    if sheet_id in Snapshot.worksheet_ids(snapshot) do
      normalized = Snapshot.normalize(snapshot)

      {:ok,
       %{
         normalized
         | "active_sheet_id" => sheet_id,
           "selection" => %{"cell" => "A1", "sheet_id" => sheet_id}
       }}
    else
      {:error, :unknown_sheet}
    end
  end

  defp apply_op(_snapshot, _op), do: {:error, :unsupported_operation}
end
