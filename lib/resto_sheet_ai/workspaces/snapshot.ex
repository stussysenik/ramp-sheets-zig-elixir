defmodule RestoSheetAI.Workspaces.Snapshot do
  @moduledoc false

  @type snapshot :: map()

  def default(title \\ "March Restaurant P&L") do
    sales_id = "weekly-sales"
    labor_id = "labor-log"

    %{
      "title" => title,
      "active_sheet_id" => sales_id,
      "selection" => %{"cell" => "A1", "sheet_id" => sales_id},
      "worksheets" => [
        %{
          "id" => sales_id,
          "name" => "Weekly Sales",
          "formats" => %{
            "B2:D8" => "currency",
            "E2:E8" => "percentage"
          },
          "data" => [
            ["Week", "Net Sales", "Labor", "COGS", "Food Cost %"],
            ["2026-03-01", "15420", "4210", "4870", "=D2/B2"],
            ["2026-03-02", "14950", "3980", "4650", "=D3/B3"],
            ["2026-03-03", "16240", "4330", "4985", "=D4/B4"],
            ["2026-03-04", "17080", "4460", "5125", "=D5/B5"],
            ["2026-03-05", "16610", "4375", "5010", "=D6/B6"],
            ["2026-03-06", "18120", "4580", "5240", "=D7/B7"],
            ["2026-03-07", "17640", "4495", "5195", "=D8/B8"]
          ]
        },
        %{
          "id" => labor_id,
          "name" => "Labor Log",
          "formats" => %{
            "C2:C6" => "currency"
          },
          "data" => [
            ["Role", "Hours", "Wages"],
            ["FOH", "122", "2145"],
            ["BOH", "134", "2380"],
            ["Managers", "72", "1985"],
            ["Prep", "61", "975"],
            ["Dish", "44", "620"]
          ]
        }
      ]
    }
  end

  def normalize(snapshot) when is_map(snapshot) do
    sheets =
      snapshot
      |> Map.get("worksheets", [])
      |> Enum.map(&normalize_sheet/1)

    active_sheet_id =
      snapshot["active_sheet_id"] ||
        sheets
        |> List.first()
        |> case do
          %{"id" => id} -> id
          _ -> "sheet-1"
        end

    %{
      "title" => Map.get(snapshot, "title", "Untitled Workbook"),
      "active_sheet_id" => active_sheet_id,
      "selection" =>
        Map.get(snapshot, "selection", %{"cell" => "A1", "sheet_id" => active_sheet_id}),
      "worksheets" => sheets
    }
  end

  def normalize(_), do: default()

  def active_sheet_id(snapshot), do: normalize(snapshot)["active_sheet_id"]

  def worksheet_ids(snapshot) do
    snapshot
    |> normalize()
    |> Map.get("worksheets", [])
    |> Enum.map(& &1["id"])
  end

  def worksheet_names(snapshot) do
    snapshot
    |> normalize()
    |> Map.get("worksheets", [])
    |> Enum.map(& &1["name"])
  end

  def find_sheet(snapshot, sheet_id) do
    snapshot
    |> normalize()
    |> Map.get("worksheets", [])
    |> Enum.find(fn sheet -> sheet["id"] == sheet_id end)
  end

  def active_sheet(snapshot) do
    normalized = normalize(snapshot)
    find_sheet(normalized, normalized["active_sheet_id"]) || List.first(normalized["worksheets"])
  end

  def sheet_name(snapshot, sheet_id) do
    case find_sheet(snapshot, sheet_id) do
      %{"name" => name} -> name
      _ -> nil
    end
  end

  def read_range(snapshot, sheet_id, range) do
    with %{"data" => data} <- find_sheet(snapshot, sheet_id),
         {:ok, {from_row, from_col, to_row, to_col}} <- parse_range(range) do
      for row <- from_row..to_row do
        for col <- from_col..to_col do
          get_cell(data, row, col)
        end
      end
    else
      _ -> []
    end
  end

  def write_cell(snapshot, sheet_id, cell, value) do
    with {:ok, {row, col}} <- parse_cell(cell) do
      update_sheet(snapshot, sheet_id, fn sheet ->
        data = put_cell(sheet["data"], row, col, value)
        Map.put(sheet, "data", data)
      end)
    end
  end

  def write_cells(snapshot, sheet_id, cells) when is_list(cells) do
    Enum.reduce_while(cells, {:ok, normalize(snapshot)}, fn cell, {:ok, acc} ->
      target = cell["cell"] || cell[:cell]
      value = cell["value"] || cell[:value] || ""

      case write_cell(acc, sheet_id, target, value) do
        {:ok, next} -> {:cont, {:ok, next}}
        error -> {:halt, error}
      end
    end)
  end

  def format_range(snapshot, sheet_id, range, format) do
    update_sheet(snapshot, sheet_id, fn sheet ->
      formats = Map.put(sheet["formats"] || %{}, range, format)
      Map.put(sheet, "formats", formats)
    end)
  end

  def insert_sheet(snapshot, attrs) when is_map(attrs) do
    normalized = normalize(snapshot)
    sheet = normalize_sheet(attrs)
    sheets = normalized["worksheets"]

    if Enum.any?(sheets, &(&1["id"] == sheet["id"])) do
      {:error, :duplicate_sheet}
    else
      {:ok,
       normalized
       |> Map.put("worksheets", sheets ++ [sheet])
       |> Map.put("active_sheet_id", sheet["id"])
       |> Map.put("selection", %{"cell" => "A1", "sheet_id" => sheet["id"]})}
    end
  end

  def append_table(snapshot, sheet_id, start_cell, headers, rows) do
    with {:ok, {start_row, start_col}} <- parse_cell(start_cell),
         {:ok, snapshot} <- write_row(snapshot, sheet_id, start_row, start_col, headers) do
      Enum.reduce_while(Enum.with_index(rows, start: 1), {:ok, snapshot}, fn {row, index},
                                                                             {:ok, acc} ->
        case write_row(acc, sheet_id, start_row + index, start_col, row) do
          {:ok, next} -> {:cont, {:ok, next}}
          error -> {:halt, error}
        end
      end)
    end
  end

  def create_summary_block(snapshot, sheet_id, start_cell, title, rows) do
    rows =
      [
        [title, ""]
        | Enum.map(rows, fn row ->
            [
              row["label"] || row[:label] || "",
              row["value"] || row[:value] || row["formula"] || row[:formula] || ""
            ]
          end)
      ]

    with {:ok, {start_row, start_col}} <- parse_cell(start_cell) do
      Enum.reduce_while(Enum.with_index(rows), {:ok, normalize(snapshot)}, fn {row, offset},
                                                                              {:ok, acc} ->
        case write_row(acc, sheet_id, start_row + offset, start_col, row) do
          {:ok, next} -> {:cont, {:ok, next}}
          error -> {:halt, error}
        end
      end)
    end
  end

  def quoted_sheet_name(snapshot, sheet_id) do
    snapshot
    |> sheet_name(sheet_id)
    |> case do
      nil -> nil
      name -> "'#{name}'"
    end
  end

  def add_sheet(snapshot, sheet) do
    insert_sheet(snapshot, sheet)
  end

  def next_empty_row(snapshot, sheet_id) do
    case find_sheet(snapshot, sheet_id) do
      %{"data" => data} ->
        data
        |> Enum.with_index()
        |> Enum.reduce(0, fn {row, index}, acc ->
          if Enum.any?(row, &(&1 not in [nil, ""])) do
            index + 1
          else
            acc
          end
        end)
        |> max(1)

      _ ->
        1
    end
  end

  def parse_cell(cell) when is_binary(cell) do
    case Regex.run(~r/^([A-Z]+)(\d+)$/, String.upcase(String.trim(cell)), capture: :all_but_first) do
      [column, row] ->
        {:ok, {String.to_integer(row) - 1, column_to_index(column)}}

      _ ->
        {:error, :invalid_cell}
    end
  end

  def parse_range(range) when is_binary(range) do
    case String.split(String.upcase(String.trim(range)), ":") do
      [cell] ->
        with {:ok, {row, col}} <- parse_cell(cell) do
          {:ok, {row, col, row, col}}
        end

      [from, to] ->
        with {:ok, {from_row, from_col}} <- parse_cell(from),
             {:ok, {to_row, to_col}} <- parse_cell(to) do
          {:ok, {from_row, from_col, to_row, to_col}}
        end

      _ ->
        {:error, :invalid_range}
    end
  end

  def index_to_cell(row, col) when row >= 0 and col >= 0 do
    "#{index_to_column(col)}#{row + 1}"
  end

  def index_to_column(index) when index >= 0 do
    do_index_to_column(index, "")
  end

  defp do_index_to_column(index, acc) when index < 26 do
    <<?A + index>> <> acc
  end

  defp do_index_to_column(index, acc) do
    remainder = rem(index, 26)
    next = div(index, 26) - 1
    do_index_to_column(next, <<?A + remainder>> <> acc)
  end

  defp column_to_index(column) do
    column
    |> String.to_charlist()
    |> Enum.reduce(0, fn char, acc -> acc * 26 + (char - ?A + 1) end)
    |> Kernel.-(1)
  end

  defp write_row(snapshot, sheet_id, row_index, start_col, values) do
    cells =
      values
      |> Enum.with_index()
      |> Enum.map(fn {value, offset} ->
        %{"cell" => index_to_cell(row_index, start_col + offset), "value" => value}
      end)

    write_cells(snapshot, sheet_id, cells)
  end

  defp update_sheet(snapshot, sheet_id, callback) do
    normalized = normalize(snapshot)

    case Enum.split_with(normalized["worksheets"], &(&1["id"] != sheet_id)) do
      {before_sheets, [sheet | remaining_sheets]} ->
        {:ok,
         Map.put(
           normalized,
           "worksheets",
           before_sheets ++ [callback.(sheet)] ++ remaining_sheets
         )}

      _ ->
        {:error, :unknown_sheet}
    end
  end

  defp normalize_sheet(sheet) do
    id =
      sheet["id"] ||
        sheet[:id] ||
        "sheet-#{System.unique_integer([:positive])}"

    %{
      "id" => id,
      "name" => sheet["name"] || sheet[:name] || "Sheet",
      "data" => normalize_data(sheet["data"] || sheet[:data] || [[""]]),
      "formats" => sheet["formats"] || sheet[:formats] || %{}
    }
  end

  defp normalize_data(data) when is_list(data) do
    data
    |> Enum.map(fn
      row when is_list(row) -> Enum.map(row, &normalize_value/1)
      _ -> [""]
    end)
    |> case do
      [] -> [[""]]
      rows -> rows
    end
  end

  defp normalize_data(_), do: [[""]]

  defp normalize_value(nil), do: ""
  defp normalize_value(value) when is_binary(value), do: value
  defp normalize_value(value), do: to_string(value)

  defp get_cell(data, row, col) do
    data
    |> Enum.at(row, [])
    |> Enum.at(col, "")
  end

  defp put_cell(data, row, col, value) do
    target_width =
      data
      |> Enum.map(&length/1)
      |> Enum.max(fn -> 0 end)
      |> max(col + 1)

    base_rows =
      data
      |> Enum.map(&pad_row(&1, target_width))
      |> append_missing_rows(row, target_width)

    List.update_at(base_rows, row, fn row_values ->
      row_values
      |> pad_row(target_width)
      |> List.replace_at(col, normalize_value(value))
    end)
  end

  defp append_missing_rows(rows, row_index, width) do
    missing = row_index - length(rows) + 1

    if missing > 0 do
      rows ++ Enum.map(1..missing, fn _ -> List.duplicate("", width) end)
    else
      rows
    end
  end

  defp pad_row(row, width) do
    row ++ List.duplicate("", max(width - length(row), 0))
  end
end
