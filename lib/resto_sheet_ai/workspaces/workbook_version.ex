defmodule RestoSheetAI.Workspaces.WorkbookVersion do
  use Ecto.Schema
  import Ecto.Changeset

  schema "workbook_versions" do
    field :action, :string
    field :metadata, :map, default: %{}
    field :snapshot, :map
    field :version, :integer

    belongs_to :workbook, RestoSheetAI.Workspaces.Workbook

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(version, attrs) do
    version
    |> cast(attrs, [:version, :action, :snapshot, :metadata])
    |> validate_required([:version, :action, :snapshot, :metadata])
    |> validate_number(:version, greater_than: 0)
    |> unique_constraint([:workbook_id, :version])
  end
end
