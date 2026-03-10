defmodule RestoSheetAIWeb.WorkspaceLive do
  use RestoSheetAIWeb, :live_view

  alias RestoSheetAI.AI
  alias RestoSheetAI.Workspaces

  @impl true
  def mount(_params, _session, socket) do
    %{business: business, google_connection: google_connection, user: user, workbook: workbook} =
      Workspaces.ensure_demo_workspace!()

    snapshot = Workspaces.normalize_snapshot(workbook.snapshot)

    socket =
      socket
      |> assign(:business, business)
      |> assign(:google_connection, google_connection)
      |> assign(:chat_form, to_form(%{"prompt" => ""}, as: :chat))
      |> assign(:current_scope, nil)
      |> assign(:draft_snapshot, snapshot)
      |> assign(:export_url, nil)
      |> assign(:message_cache, message_cache(welcome_messages()))
      |> assign(:page_title, workbook.title)
      |> assign(:pending_run_id, nil)
      |> assign(:save_state, "Saved")
      |> assign(:summary, Workspaces.workbook_summary(workbook))
      |> assign(:user, user)
      |> assign(:workbook, workbook)
      |> allow_upload(:csv, accept: ~w(.csv), max_entries: 1)
      |> stream(:messages, welcome_messages(), reset: true)

    {:ok, socket}
  end

  @impl true
  def handle_event("sheet_changed", %{"workbook" => snapshot}, socket) do
    normalized = Workspaces.normalize_snapshot(snapshot)

    {:noreply,
     socket
     |> assign(:draft_snapshot, normalized)
     |> assign(:save_state, "Unsaved changes")
     |> assign(:summary, workbook_summary(socket.assigns.workbook, normalized))}
  end

  def handle_event("chat_submit", %{"chat" => %{"prompt" => prompt}}, socket) do
    prompt = String.trim(prompt)

    cond do
      prompt == "" ->
        {:noreply, socket}

      socket.assigns.pending_run_id ->
        {:noreply, put_flash(socket, :error, "Wait for the current AI run to finish.")}

      true ->
        transient_workbook = %{socket.assigns.workbook | snapshot: socket.assigns.draft_snapshot}

        AI.run_async(self(), transient_workbook, prompt)

        {:noreply,
         socket
         |> assign(:chat_form, to_form(%{"prompt" => ""}, as: :chat))
         |> assign(:save_state, "AI running…")
         |> put_message(message("user", prompt))}
    end
  end

  def handle_event("apply_template", %{"prompt" => prompt}, socket) do
    handle_event("chat_submit", %{"chat" => %{"prompt" => prompt}}, socket)
  end

  def handle_event("save_draft", _params, socket) do
    saved =
      Workspaces.save_draft!(socket.assigns.workbook, socket.assigns.draft_snapshot, %{
        "source" => "manual_save"
      })

    {:noreply,
     socket
     |> assign(:page_title, saved.title)
     |> assign(:save_state, "Saved")
     |> assign(:summary, Workspaces.workbook_summary(saved))
     |> assign(:workbook, saved)}
  end

  def handle_event("import_csv", _params, socket) do
    uploads =
      consume_uploaded_entries(socket, :csv, fn %{path: path}, entry ->
        {:ok, %{binary: File.read!(path), filename: entry.client_name}}
      end)

    case uploads do
      [%{binary: binary, filename: filename}] ->
        transient_workbook = %{socket.assigns.workbook | snapshot: socket.assigns.draft_snapshot}

        case Workspaces.import_csv!(transient_workbook, filename, binary) do
          {:ok, workbook} ->
            snapshot = Workspaces.normalize_snapshot(workbook.snapshot)

            {:noreply,
             socket
             |> assign(:draft_snapshot, snapshot)
             |> assign(:save_state, "Saved")
             |> assign(:summary, Workspaces.workbook_summary(workbook))
             |> assign(:workbook, workbook)
             |> put_message(message("assistant", "Imported #{filename} into a new worksheet."))}

          {:error, :duplicate_sheet} ->
            {:noreply,
             put_flash(socket, :error, "A worksheet with that import name already exists.")}

          {:error, reason} ->
            {:noreply, put_flash(socket, :error, "CSV import failed: #{inspect(reason)}")}
        end

      _ ->
        {:noreply, put_flash(socket, :error, "Select a CSV file to import.")}
    end
  end

  def handle_event("export_google", _params, socket) do
    workbook =
      if socket.assigns.save_state == "Unsaved changes" do
        Workspaces.save_draft!(socket.assigns.workbook, socket.assigns.draft_snapshot, %{
          "source" => "export_sync"
        })
      else
        %{socket.assigns.workbook | snapshot: socket.assigns.draft_snapshot}
      end

    client = Application.get_env(:resto_sheet_ai, :google_sheets_client)

    case client.export_workbook(socket.assigns.google_connection, workbook) do
      {:ok, export} ->
        google_connection =
          if export[:connection_attrs] && socket.assigns.google_connection do
            Workspaces.upsert_google_connection!(socket.assigns.user, export.connection_attrs)
          else
            socket.assigns.google_connection
          end

        _record =
          case google_connection do
            nil ->
              Workspaces.export_record!(workbook, %{
                external_file_id: export.external_file_id,
                external_url: export.external_url,
                metadata: export.metadata,
                payload: export.payload,
                status: "completed"
              })

            connection ->
              Workspaces.export_record!(workbook, connection, %{
                external_file_id: export.external_file_id,
                external_url: export.external_url,
                metadata: export.metadata,
                payload: export.payload,
                status: "completed"
              })
          end

        {:noreply,
         socket
         |> assign(:export_url, export.external_url)
         |> assign(:google_connection, google_connection)
         |> assign(:save_state, "Saved")
         |> assign(:summary, Workspaces.workbook_summary(workbook))
         |> assign(:workbook, workbook)
         |> put_flash(:info, "Exported workbook to Google Sheets.")}

      {:error, :missing_google_connection} ->
        {:noreply,
         socket
         |> put_flash(:error, "Connect Google Drive before exporting.")
         |> assign(:save_state, "Saved")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Google export failed: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_info({:ai_run_started, run_id}, socket) do
    {:noreply,
     socket
     |> assign(:pending_run_id, run_id)
     |> put_message(message("assistant", "", id: "assistant-#{run_id}", status: "running"))}
  end

  def handle_info({:ai_run_chunk, run_id, chunk}, socket) do
    message = streamed_message(socket, run_id)
    updated = %{message | content: message.content <> chunk}

    {:noreply, put_message(socket, updated)}
  end

  def handle_info({:ai_run_tool_plan, run_id, tool_calls}, socket) do
    message = streamed_message(socket, run_id)

    details =
      "#{length(tool_calls)} spreadsheet action#{if(length(tool_calls) == 1, do: "", else: "s")}"

    {:noreply, put_message(socket, %{message | meta: details})}
  end

  def handle_info({:ai_run_finished, run_id, workbook, _assistant_text, _tool_calls}, socket) do
    snapshot = Workspaces.normalize_snapshot(workbook.snapshot)
    message = streamed_message(socket, run_id)

    {:noreply,
     socket
     |> assign(:draft_snapshot, snapshot)
     |> assign(:page_title, workbook.title)
     |> assign(:pending_run_id, nil)
     |> assign(:save_state, "Saved")
     |> assign(:summary, Workspaces.workbook_summary(workbook))
     |> assign(:workbook, workbook)
     |> push_event("sheet:apply_patch", %{workbook: snapshot})
     |> put_message(%{message | meta: "Applied to workbook", status: "complete"})}
  end

  def handle_info({:ai_run_failed, run_id, reason}, socket) do
    message = streamed_message(socket, run_id)

    {:noreply,
     socket
     |> assign(:pending_run_id, nil)
     |> assign(:save_state, "Unsaved changes")
     |> put_message(%{message | content: reason, meta: "No workbook changes", status: "error"})}
  end

  defp workbook_summary(workbook, snapshot) do
    summary = Workspaces.workbook_summary(workbook)

    Map.merge(summary, %{
      active_sheet_name:
        snapshot["active_sheet_id"]
        |> then(&RestoSheetAI.Workspaces.Snapshot.sheet_name(snapshot, &1))
    })
  end

  defp welcome_messages do
    [
      %{
        id: "welcome-assistant",
        role: "assistant",
        content:
          "Import a POS CSV, then ask for labor cost %, food cost %, or a Prime Cost dashboard. The assistant writes formulas directly into the workbook.",
        meta: "Rule-based demo available without API keys",
        status: "complete"
      }
    ]
  end

  defp message(role, content, opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "msg-#{System.unique_integer([:positive])}"),
      role: role,
      content: content,
      meta: Keyword.get(opts, :meta),
      status: Keyword.get(opts, :status, "complete")
    }
  end

  def active_formula(snapshot) do
    snapshot
    |> RestoSheetAI.Workspaces.Snapshot.active_sheet()
    |> Map.get("data", [])
    |> Enum.flat_map(& &1)
    |> Enum.find("Select a cell in the grid to inspect formulas.", &String.starts_with?(&1, "="))
  end

  defp put_message(socket, message) do
    socket
    |> assign(:message_cache, Map.put(socket.assigns.message_cache, message.id, message))
    |> stream_insert(:messages, message)
  end

  defp message_cache(messages) do
    Map.new(messages, &{&1.id, &1})
  end

  defp streamed_message(socket, run_id) do
    Map.get(socket.assigns.message_cache, "assistant-#{run_id}") ||
      message("assistant", "", id: "assistant-#{run_id}", status: "running")
  end
end
