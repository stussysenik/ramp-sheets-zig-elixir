defmodule RestoSheetAI.AI.RuleBasedProvider do
  @moduledoc false

  @behaviour RestoSheetAI.AI.Provider

  alias RestoSheetAI.Workspaces.Snapshot

  @impl true
  def run(prompt, snapshot, _opts) do
    normalized = Snapshot.normalize(snapshot)
    active_sheet = Snapshot.active_sheet(normalized)

    response =
      prompt
      |> String.downcase()
      |> build_response(normalized, active_sheet)

    {:ok, response}
  end

  defp build_response(prompt, snapshot, active_sheet) do
    cond do
      String.contains?(prompt, "labor cost") ->
        build_ratio_response(
          snapshot,
          active_sheet,
          ["sales", "net sales", "revenue"],
          ["labor", "payroll", "wages"],
          "Labor Cost %",
          "Calculated labor cost as total labor divided by net sales on the active tab."
        )

      String.contains?(prompt, "food cost") || String.contains?(prompt, "cogs") ->
        build_ratio_response(
          snapshot,
          active_sheet,
          ["sales", "net sales", "revenue"],
          ["cogs", "food cost", "cost of goods"],
          "Theoretical Food Cost %",
          "Calculated theoretical food cost as COGS divided by net sales on the active tab."
        )

      String.contains?(prompt, "prime cost") ->
        build_prime_cost_response(snapshot, active_sheet)

      true ->
        %{
          assistant_text:
            "I can calculate labor cost %, food cost %, and build a Prime Cost dashboard from the current workbook.",
          tool_calls: [],
          metadata: %{"mode" => "help"}
        }
    end
  end

  defp build_ratio_response(
         snapshot,
         active_sheet,
         numerator_candidates,
         denominator_candidates,
         label,
         assistant_text
       ) do
    headers =
      active_sheet
      |> Map.get("data", [])
      |> List.first()
      |> List.wrap()
      |> Enum.map(&String.downcase(to_string(&1)))

    denominator_col = find_column(headers, denominator_candidates)
    numerator_col = find_column(headers, numerator_candidates)
    last_data_row = max(length(active_sheet["data"]), 2)
    label_row = Snapshot.next_empty_row(snapshot, active_sheet["id"]) + 1

    tool_calls =
      if numerator_col && denominator_col do
        numerator_letter = Snapshot.index_to_column(numerator_col)
        denominator_letter = Snapshot.index_to_column(denominator_col)

        [
          %{
            "action" => "write_cells",
            "sheet_id" => active_sheet["id"],
            "cells" => [
              %{"cell" => "A#{label_row + 1}", "value" => label}
            ]
          },
          %{
            "action" => "write_formula",
            "sheet_id" => active_sheet["id"],
            "cell" => "B#{label_row + 1}",
            "formula" =>
              "=SUM(#{numerator_letter}2:#{numerator_letter}#{last_data_row})/SUM(#{denominator_letter}2:#{denominator_letter}#{last_data_row})"
          },
          %{
            "action" => "format_range",
            "sheet_id" => active_sheet["id"],
            "range" => "B#{label_row + 1}",
            "format" => "percentage"
          }
        ]
      else
        []
      end

    %{
      assistant_text:
        if(tool_calls == [],
          do:
            "I couldn't find the required columns on the active sheet. Add headers for sales and the target metric first.",
          else: assistant_text
        ),
      tool_calls: tool_calls,
      metadata: %{"mode" => "ratio", "sheet_id" => active_sheet["id"]}
    }
  end

  defp build_prime_cost_response(snapshot, active_sheet) do
    headers =
      active_sheet
      |> Map.get("data", [])
      |> List.first()
      |> List.wrap()
      |> Enum.map(&String.downcase(to_string(&1)))

    sales_col = find_column(headers, ["sales", "net sales", "revenue"])
    labor_col = find_column(headers, ["labor", "payroll", "wages"])
    cogs_col = find_column(headers, ["cogs", "food cost", "cost of goods"])

    if sales_col && labor_col && cogs_col do
      sheet_name = Snapshot.quoted_sheet_name(snapshot, active_sheet["id"])
      last_data_row = max(length(active_sheet["data"]), 2)
      dashboard_id = unique_sheet_id(snapshot, "prime-cost-dashboard")

      %{
        assistant_text:
          "Built a Prime Cost dashboard with sales, labor, COGS, and total prime cost metrics.",
        tool_calls: [
          %{
            "action" => "insert_sheet",
            "sheet" => %{
              "id" => dashboard_id,
              "name" => "Prime Cost Dashboard",
              "formats" => %{},
              "data" => [["Metric", "Value"]]
            }
          },
          %{
            "action" => "append_table",
            "sheet_id" => dashboard_id,
            "start_cell" => "A1",
            "headers" => ["Metric", "Value"],
            "rows" => [
              [
                "Net Sales",
                "=SUM(#{sheet_name}!#{Snapshot.index_to_column(sales_col)}2:#{Snapshot.index_to_column(sales_col)}#{last_data_row})"
              ],
              [
                "Labor",
                "=SUM(#{sheet_name}!#{Snapshot.index_to_column(labor_col)}2:#{Snapshot.index_to_column(labor_col)}#{last_data_row})"
              ],
              [
                "COGS",
                "=SUM(#{sheet_name}!#{Snapshot.index_to_column(cogs_col)}2:#{Snapshot.index_to_column(cogs_col)}#{last_data_row})"
              ],
              ["Prime Cost", "=B3+B4"],
              ["Prime Cost %", "=B5/B2"]
            ]
          },
          %{
            "action" => "format_range",
            "sheet_id" => dashboard_id,
            "range" => "B2:B5",
            "format" => "currency"
          },
          %{
            "action" => "format_range",
            "sheet_id" => dashboard_id,
            "range" => "B6",
            "format" => "percentage"
          },
          %{
            "action" => "set_active_sheet",
            "sheet_id" => dashboard_id
          }
        ],
        metadata: %{"mode" => "prime_cost"}
      }
    else
      %{
        assistant_text:
          "I couldn't build a Prime Cost dashboard because the active tab is missing sales, labor, or COGS columns.",
        tool_calls: [],
        metadata: %{"mode" => "prime_cost"}
      }
    end
  end

  defp find_column(headers, candidates) do
    Enum.find_value(Enum.with_index(headers), fn {header, index} ->
      if Enum.any?(candidates, &String.contains?(header, &1)), do: index
    end)
  end

  defp unique_sheet_id(snapshot, base) do
    existing = Snapshot.worksheet_ids(snapshot)

    Stream.iterate(0, &(&1 + 1))
    |> Enum.find_value(fn
      0 ->
        if base in existing, do: nil, else: base

      suffix ->
        candidate = "#{base}-#{suffix}"
        if candidate in existing, do: nil, else: candidate
    end)
  end
end
