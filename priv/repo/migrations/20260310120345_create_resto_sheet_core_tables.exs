defmodule RestoSheetAI.Repo.Migrations.CreateRestoSheetCoreTables do
  use Ecto.Migration

  def change do
    create table(:users) do
      add :name, :string, null: false
      add :email, :string, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:users, [:email])

    create table(:businesses) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :timezone, :string, default: "America/Chicago", null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:businesses, [:user_id])

    create table(:workbooks) do
      add :business_id, references(:businesses, on_delete: :delete_all), null: false
      add :title, :string, null: false
      add :status, :string, default: "draft", null: false
      add :version, :integer, default: 1, null: false
      add :active_sheet_id, :string, null: false
      add :snapshot, :map, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:workbooks, [:business_id])

    create table(:workbook_versions) do
      add :workbook_id, references(:workbooks, on_delete: :delete_all), null: false
      add :version, :integer, null: false
      add :action, :string, null: false
      add :snapshot, :map, null: false
      add :metadata, :map, default: %{}, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:workbook_versions, [:workbook_id])
    create unique_index(:workbook_versions, [:workbook_id, :version])

    create table(:imports) do
      add :workbook_id, references(:workbooks, on_delete: :delete_all), null: false
      add :source, :string, null: false
      add :filename, :string, null: false
      add :status, :string, default: "completed", null: false
      add :row_count, :integer, default: 0, null: false
      add :metadata, :map, default: %{}, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:imports, [:workbook_id])

    create table(:ai_runs) do
      add :workbook_id, references(:workbooks, on_delete: :delete_all), null: false
      add :provider, :string, null: false
      add :status, :string, default: "pending", null: false
      add :prompt, :string, null: false
      add :assistant_text, :string
      add :tool_calls, :map, default: %{"calls" => []}, null: false
      add :metadata, :map, default: %{}, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:ai_runs, [:workbook_id])

    create table(:google_connections) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :account_email, :string
      add :access_token, :string
      add :refresh_token, :string
      add :scope, :string
      add :token_expires_at, :utc_datetime_usec
      add :metadata, :map, default: %{}, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:google_connections, [:user_id])

    create table(:exports) do
      add :workbook_id, references(:workbooks, on_delete: :delete_all), null: false
      add :google_connection_id, references(:google_connections, on_delete: :nilify_all)
      add :status, :string, default: "pending", null: false
      add :external_file_id, :string
      add :external_url, :string
      add :payload, :map, default: %{}, null: false
      add :metadata, :map, default: %{}, null: false

      timestamps(type: :utc_datetime_usec)
    end

    create index(:exports, [:workbook_id])
  end
end
