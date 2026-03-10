defmodule RestoSheetAI.Workspaces.Import do
  use Ecto.Schema
  import Ecto.Changeset

  schema "imports" do
    field :filename, :string
    field :metadata, :map, default: %{}
    field :row_count, :integer, default: 0
    field :source, :string
    field :status, :string, default: "completed"

    belongs_to :workbook, RestoSheetAI.Workspaces.Workbook

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(import_job, attrs) do
    import_job
    |> cast(attrs, [:filename, :metadata, :row_count, :source, :status])
    |> validate_required([:filename, :metadata, :row_count, :source, :status])
    |> validate_number(:row_count, greater_than_or_equal_to: 0)
  end
end
