defmodule RestoSheetAI.Integrations.GoogleSheets.Client do
  @moduledoc false

  alias RestoSheetAI.Workspaces.GoogleConnection
  alias RestoSheetAI.Workspaces.Workbook

  @callback export_workbook(GoogleConnection.t() | nil, Workbook.t()) ::
              {:ok, map()} | {:error, term()}
end
