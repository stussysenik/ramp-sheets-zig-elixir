defmodule RestoSheetAI.Workspaces.Export do
  use Ecto.Schema
  import Ecto.Changeset

  schema "exports" do
    field :external_file_id, :string
    field :external_url, :string
    field :metadata, :map, default: %{}
    field :payload, :map, default: %{}
    field :status, :string, default: "pending"

    belongs_to :google_connection, RestoSheetAI.Workspaces.GoogleConnection
    belongs_to :workbook, RestoSheetAI.Workspaces.Workbook

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(export_job, attrs) do
    export_job
    |> cast(attrs, [:external_file_id, :external_url, :metadata, :payload, :status])
    |> validate_required([:metadata, :payload, :status])
  end
end
