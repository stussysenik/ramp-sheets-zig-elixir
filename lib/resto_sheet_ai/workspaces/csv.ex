defmodule RestoSheetAI.Workspaces.CSV do
  @moduledoc false

  alias NimbleCSV.RFC4180, as: CSVParser

  def parse(binary, filename) do
    rows =
      binary
      |> CSVParser.parse_string(skip_headers: false)
      |> Enum.reject(&empty_row?/1)
      |> Enum.map(fn row -> Enum.map(row, &normalize_cell/1) end)

    if rows == [] do
      {:error, :empty_csv}
    else
      {:ok,
       %{
         "id" => slugify(filename),
         "name" => sheet_name(filename),
         "data" => rows,
         "formats" => %{}
       }}
    end
  rescue
    _error -> {:error, :invalid_csv}
  end

  defp normalize_cell(value) do
    value
    |> String.trim()
    |> case do
      "" -> ""
      trimmed -> trimmed
    end
  end

  defp empty_row?(row), do: Enum.all?(row, &(String.trim(&1) == ""))

  defp sheet_name(filename) do
    filename
    |> Path.rootname()
    |> String.replace(~r/[_-]+/, " ")
    |> String.trim()
    |> case do
      "" -> "Imported CSV"
      name -> String.slice(name, 0, 40)
    end
  end

  defp slugify(filename) do
    filename
    |> Path.rootname()
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
    |> case do
      "" -> "imported-csv"
      slug -> slug
    end
  end
end
