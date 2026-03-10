defmodule RestoSheetAI.Integrations.GoogleSheets.ReqClient do
  @moduledoc false

  @behaviour RestoSheetAI.Integrations.GoogleSheets.Client

  alias RestoSheetAI.Integrations.GoogleOAuth
  alias RestoSheetAI.Integrations.GoogleSheets.Payload

  @endpoint "https://sheets.googleapis.com/v4/spreadsheets"

  @impl true
  def export_workbook(nil, _workbook), do: {:error, :missing_google_connection}

  def export_workbook(connection, workbook) do
    with {:ok, connection, metadata} <- maybe_refresh(connection),
         {:ok, %{status: 200, body: body}} <-
           Req.post(@endpoint,
             auth: {:bearer, connection.access_token},
             json: Payload.from_snapshot(workbook.snapshot, workbook.title)
           ) do
      {:ok,
       %{
         connection_attrs: metadata,
         external_file_id: body["spreadsheetId"],
         external_url: body["spreadsheetUrl"],
         metadata: %{"mode" => "google"},
         payload: Payload.from_snapshot(workbook.snapshot, workbook.title)
       }}
    else
      {:ok, %{status: status, body: body}} -> {:error, {:google_export_error, status, body}}
      error -> error
    end
  end

  defp maybe_refresh(connection) do
    cond do
      is_nil(connection.token_expires_at) ->
        {:ok, connection, %{}}

      DateTime.compare(connection.token_expires_at, DateTime.utc_now()) == :gt ->
        {:ok, connection, %{}}

      connection.refresh_token in [nil, ""] ->
        {:error, :expired_google_token}

      true ->
        with {:ok, body} <- GoogleOAuth.refresh_token(connection.refresh_token) do
          updated = %{
            access_token: body["access_token"],
            token_expires_at: expires_at(body["expires_in"]),
            refresh_token: body["refresh_token"] || connection.refresh_token
          }

          {:ok, Map.merge(connection, updated), updated}
        end
    end
  end

  defp expires_at(nil), do: nil

  defp expires_at(expires_in) when is_integer(expires_in) do
    DateTime.add(DateTime.utc_now(), expires_in, :second)
  end

  defp expires_at(expires_in) when is_binary(expires_in) do
    expires_in
    |> String.to_integer()
    |> expires_at()
  end
end
