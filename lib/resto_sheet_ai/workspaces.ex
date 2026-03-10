defmodule RestoSheetAI.Workspaces do
  @moduledoc false

  import Ecto.Query

  alias Ecto.Multi
  alias RestoSheetAI.Repo
  alias RestoSheetAI.Workspaces.AIRun
  alias RestoSheetAI.Workspaces.Business
  alias RestoSheetAI.Workspaces.CSV
  alias RestoSheetAI.Workspaces.Export
  alias RestoSheetAI.Workspaces.GoogleConnection
  alias RestoSheetAI.Workspaces.Import
  alias RestoSheetAI.Workspaces.Operation
  alias RestoSheetAI.Workspaces.Snapshot
  alias RestoSheetAI.Workspaces.User
  alias RestoSheetAI.Workspaces.Workbook
  alias RestoSheetAI.Workspaces.WorkbookVersion

  @demo_email "demo@restosheet.ai"

  def ensure_demo_workspace! do
    {:ok, result} =
      Repo.transaction(fn ->
        user =
          Repo.get_by(User, email: @demo_email) ||
            %User{}
            |> User.changeset(%{email: @demo_email, name: "Demo Operator"})
            |> Repo.insert!()

        business =
          Repo.one(from business in Business, where: business.user_id == ^user.id, limit: 1) ||
            %Business{user_id: user.id}
            |> Business.changeset(%{name: "Demo Bistro", timezone: "America/Chicago"})
            |> Repo.insert!()

        workbook =
          Repo.one(
            from workbook in Workbook,
              where: workbook.business_id == ^business.id,
              order_by: [asc: workbook.id],
              limit: 1
          ) || create_default_workbook!(business)

        %{
          user: user,
          business: business,
          workbook: Repo.preload(workbook, [:business]),
          google_connection: get_google_connection(user)
        }
      end)

    result
  end

  def prompt_templates do
    [
      %{
        id: "labor-cost",
        label: "Labor Cost %",
        prompt: "Calculate my labor cost percentage for the active tab."
      },
      %{
        id: "food-cost",
        label: "Food Cost %",
        prompt: "Calculate my theoretical food cost percentage for last week."
      },
      %{
        id: "prime-cost",
        label: "Prime Cost Dashboard",
        prompt: "Build a Prime Cost dashboard from my current sheets."
      }
    ]
  end

  def normalize_snapshot(snapshot), do: Snapshot.normalize(snapshot)

  def apply_ops(snapshot, ops), do: Operation.apply(snapshot, ops)

  def save_draft!(%Workbook{} = workbook, snapshot, metadata \\ %{}) do
    checkpoint_workbook!(workbook, snapshot, "manual_save", metadata)
  end

  def checkpoint_workbook!(%Workbook{} = workbook, snapshot, action, metadata \\ %{}) do
    normalized = Snapshot.normalize(snapshot)
    next_version = workbook.version + 1

    {:ok, %{workbook: saved}} =
      Multi.new()
      |> Multi.update(
        :workbook,
        Workbook.changeset(workbook, %{
          snapshot: normalized,
          active_sheet_id: Snapshot.active_sheet_id(normalized),
          version: next_version
        })
      )
      |> Multi.insert(
        :version,
        WorkbookVersion.changeset(%WorkbookVersion{workbook_id: workbook.id}, %{
          version: next_version,
          action: action,
          snapshot: normalized,
          metadata: metadata
        })
      )
      |> Repo.transaction()

    Repo.preload(saved, [:business])
  end

  def import_csv!(%Workbook{} = workbook, filename, binary, source \\ "local_upload") do
    with {:ok, sheet} <- CSV.parse(binary, filename),
         {:ok, snapshot} <- Snapshot.add_sheet(workbook.snapshot, sheet) do
      saved =
        checkpoint_workbook!(workbook, snapshot, "csv_import", %{
          "filename" => filename,
          "source" => source
        })

      %Import{workbook_id: saved.id}
      |> Import.changeset(%{
        filename: filename,
        metadata: %{"sheet_id" => sheet["id"]},
        row_count: length(sheet["data"]) - 1,
        source: source,
        status: "completed"
      })
      |> Repo.insert!()

      {:ok, saved}
    end
  end

  def create_ai_run!(%Workbook{} = workbook, attrs) do
    %AIRun{workbook_id: workbook.id}
    |> AIRun.changeset(attrs)
    |> Repo.insert!()
  end

  def complete_ai_run!(%AIRun{} = ai_run, attrs) do
    ai_run
    |> AIRun.changeset(Map.merge(%{status: "completed"}, attrs))
    |> Repo.update!()
  end

  def fail_ai_run!(%AIRun{} = ai_run, reason) do
    ai_run
    |> AIRun.changeset(%{
      assistant_text: humanize_error(reason),
      metadata: %{"reason" => inspect(reason)},
      status: "failed",
      tool_calls: %{"calls" => []}
    })
    |> Repo.update!()
  end

  def export_record!(%Workbook{} = workbook, %GoogleConnection{} = connection, attrs) do
    %Export{workbook_id: workbook.id, google_connection_id: connection.id}
    |> Export.changeset(attrs)
    |> Repo.insert!()
  end

  def export_record!(%Workbook{} = workbook, attrs) do
    %Export{workbook_id: workbook.id}
    |> Export.changeset(attrs)
    |> Repo.insert!()
  end

  def upsert_google_connection!(%User{} = user, attrs) do
    connection = get_google_connection(user) || %GoogleConnection{user_id: user.id}

    connection
    |> GoogleConnection.changeset(attrs)
    |> Repo.insert_or_update!()
  end

  def get_google_connection(%User{id: id}), do: Repo.get_by(GoogleConnection, user_id: id)

  def workbook_summary(%Workbook{} = workbook) do
    snapshot = Snapshot.normalize(workbook.snapshot)

    %{
      sheet_count: length(snapshot["worksheets"]),
      active_sheet_name: Snapshot.sheet_name(snapshot, snapshot["active_sheet_id"]),
      version: workbook.version
    }
  end

  defp create_default_workbook!(business) do
    snapshot = Snapshot.default()

    {:ok, %{workbook: workbook}} =
      Multi.new()
      |> Multi.insert(
        :workbook,
        Workbook.changeset(%Workbook{business_id: business.id}, %{
          active_sheet_id: Snapshot.active_sheet_id(snapshot),
          snapshot: snapshot,
          status: "draft",
          title: "Demo Bistro March Close",
          version: 1
        })
      )
      |> Multi.insert(:version, fn %{workbook: workbook} ->
        WorkbookVersion.changeset(%WorkbookVersion{workbook_id: workbook.id}, %{
          action: "seed",
          metadata: %{"source" => "system"},
          snapshot: snapshot,
          version: 1
        })
      end)
      |> Repo.transaction()

    workbook
  end

  defp humanize_error(reason) do
    case reason do
      :empty_csv -> "The uploaded CSV did not contain any rows."
      :invalid_csv -> "The uploaded CSV could not be parsed."
      :duplicate_sheet -> "A worksheet with the same name already exists."
      :unknown_sheet -> "The request referenced a worksheet that is not available."
      :unsupported_operation -> "The AI requested an unsupported spreadsheet operation."
      _ -> "The AI workflow could not complete the request."
    end
  end
end
