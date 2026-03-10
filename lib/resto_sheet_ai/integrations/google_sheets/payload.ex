defmodule RestoSheetAI.Integrations.GoogleSheets.Payload do
  @moduledoc false

  alias RestoSheetAI.Workspaces.Snapshot

  def from_snapshot(snapshot, title) do
    normalized = Snapshot.normalize(snapshot)

    %{
      "properties" => %{"title" => title},
      "sheets" =>
        Enum.map(normalized["worksheets"], fn sheet ->
          %{
            "properties" => %{"title" => sheet["name"]},
            "data" => [
              %{
                "rowData" =>
                  Enum.with_index(sheet["data"])
                  |> Enum.map(fn {row, row_index} ->
                    %{
                      "values" =>
                        Enum.with_index(row)
                        |> Enum.map(fn {value, col_index} ->
                          build_cell(value, resolve_format(sheet, row_index, col_index))
                        end)
                    }
                  end)
              }
            ]
          }
        end)
    }
  end

  defp build_cell(value, format) do
    base = %{"userEnteredValue" => user_entered_value(value)}

    if format do
      Map.put(base, "userEnteredFormat", format)
    else
      base
    end
  end

  defp user_entered_value(value) when is_binary(value) do
    trimmed = String.trim(value)

    cond do
      String.starts_with?(trimmed, "=") -> %{"formulaValue" => trimmed}
      Regex.match?(~r/^-?\d+(\.\d+)?$/, trimmed) -> %{"numberValue" => String.to_float(trimmed)}
      true -> %{"stringValue" => value}
    end
  rescue
    ArgumentError -> %{"stringValue" => value}
  end

  defp user_entered_value(value), do: %{"stringValue" => to_string(value)}

  defp resolve_format(sheet, row_index, col_index) do
    sheet
    |> Map.get("formats", %{})
    |> Enum.find_value(fn {range, format} ->
      if in_range?(range, row_index, col_index), do: format_definition(format)
    end)
  end

  defp in_range?(range, row_index, col_index) do
    with {:ok, {from_row, from_col, to_row, to_col}} <- Snapshot.parse_range(range) do
      row_index in from_row..to_row and col_index in from_col..to_col
    else
      _ -> false
    end
  end

  defp format_definition("currency") do
    %{
      "horizontalAlignment" => "RIGHT",
      "numberFormat" => %{"pattern" => "$#,##0.00", "type" => "CURRENCY"}
    }
  end

  defp format_definition("percentage") do
    %{
      "horizontalAlignment" => "RIGHT",
      "numberFormat" => %{"pattern" => "0.00%", "type" => "PERCENT"}
    }
  end

  defp format_definition(_format), do: nil
end
