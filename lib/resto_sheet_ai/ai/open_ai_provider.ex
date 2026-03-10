defmodule RestoSheetAI.AI.OpenAIProvider do
  @moduledoc false

  @behaviour RestoSheetAI.AI.Provider

  @endpoint "https://api.openai.com/v1/chat/completions"

  @impl true
  def run(prompt, snapshot, _opts) do
    config = Application.get_env(:resto_sheet_ai, :openai, [])
    api_key = Keyword.get(config, :api_key)
    model = Keyword.get(config, :model, "gpt-4o-mini")

    if is_nil(api_key) or api_key == "" do
      {:error, :missing_openai_api_key}
    else
      request = %{
        model: model,
        response_format: %{type: "json_object"},
        messages: [
          %{
            role: "system",
            content: """
            You are a spreadsheet agent for restaurant accounting.
            Respond with JSON only in this shape:
            {"assistant_text":"...","tool_calls":[...],"metadata":{...}}
            Allowed actions: write_cells, write_formula, format_range, insert_sheet, append_table, create_summary_block, set_active_sheet.
            Tool calls must reference existing sheet ids unless inserting a new sheet.
            """
          },
          %{
            role: "user",
            content:
              Jason.encode!(%{
                prompt: prompt,
                workbook_snapshot: snapshot
              })
          }
        ]
      }

      case Req.post(@endpoint,
             auth: {:bearer, api_key},
             json: request
           ) do
        {:ok, %{status: 200, body: body}} ->
          parse_response(body)

        {:ok, %{status: status, body: body}} ->
          {:error, {:openai_error, status, body}}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  defp parse_response(%{"choices" => [%{"message" => %{"content" => content}} | _]})
       when is_binary(content) do
    case Jason.decode(content) do
      {:ok, %{"assistant_text" => text} = payload} ->
        {:ok,
         %{
           assistant_text: text,
           tool_calls: Map.get(payload, "tool_calls", []),
           metadata: Map.get(payload, "metadata", %{})
         }}

      error ->
        error
    end
  end

  defp parse_response(body), do: {:error, {:unexpected_openai_response, body}}
end
