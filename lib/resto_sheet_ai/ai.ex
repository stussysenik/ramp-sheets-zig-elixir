defmodule RestoSheetAI.AI do
  @moduledoc false

  alias RestoSheetAI.Workspaces
  alias RestoSheetAI.Workspaces.Workbook

  def run_async(recipient, %Workbook{} = workbook, prompt, opts \\ []) do
    Task.Supervisor.start_child(RestoSheetAI.TaskSupervisor, fn ->
      run(recipient, workbook, prompt, opts)
    end)
  end

  def run(recipient, %Workbook{} = workbook, prompt, opts \\ []) do
    provider = provider()

    ai_run =
      Workspaces.create_ai_run!(workbook, %{
        metadata: %{},
        prompt: prompt,
        provider: inspect(provider),
        status: "running",
        tool_calls: %{"calls" => []}
      })

    send(recipient, {:ai_run_started, ai_run.id})

    with {:ok, response} <- provider.run(prompt, workbook.snapshot, opts) do
      stream_text(recipient, ai_run.id, response.assistant_text)
      send(recipient, {:ai_run_tool_plan, ai_run.id, response.tool_calls})

      case Workspaces.apply_ops(workbook.snapshot, response.tool_calls) do
        {:ok, next_snapshot} ->
          saved =
            Workspaces.checkpoint_workbook!(workbook, next_snapshot, "ai_run", %{
              "prompt" => prompt,
              "provider" => inspect(provider)
            })

          Workspaces.complete_ai_run!(ai_run, %{
            assistant_text: response.assistant_text,
            metadata: response.metadata,
            tool_calls: %{"calls" => response.tool_calls}
          })

          send(
            recipient,
            {:ai_run_finished, ai_run.id, saved, response.assistant_text, response.tool_calls}
          )

        {:error, reason} ->
          ai_run = Workspaces.fail_ai_run!(ai_run, reason)
          send(recipient, {:ai_run_failed, ai_run.id, ai_run.assistant_text})
      end
    else
      {:error, reason} ->
        ai_run = Workspaces.fail_ai_run!(ai_run, reason)
        send(recipient, {:ai_run_failed, ai_run.id, ai_run.assistant_text})
    end
  end

  defp provider do
    Application.get_env(:resto_sheet_ai, :ai_provider, RestoSheetAI.AI.RuleBasedProvider)
  end

  defp stream_text(_recipient, _run_id, ""), do: :ok

  defp stream_text(recipient, run_id, text) do
    text
    |> String.split(~r/(\s+)/, include_captures: true, trim: true)
    |> Enum.each(fn chunk ->
      send(recipient, {:ai_run_chunk, run_id, chunk})
    end)
  end
end
