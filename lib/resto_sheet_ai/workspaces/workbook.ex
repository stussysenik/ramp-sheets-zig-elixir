defmodule RestoSheetAI.Workspaces.Workbook do
  use Ecto.Schema
  import Ecto.Changeset

  schema "workbooks" do
    field :active_sheet_id, :string
    field :snapshot, :map
    field :status, :string, default: "draft"
    field :title, :string
    field :version, :integer, default: 1

    belongs_to :business, RestoSheetAI.Workspaces.Business
    has_many :versions, RestoSheetAI.Workspaces.WorkbookVersion
    has_many :imports, RestoSheetAI.Workspaces.Import
    has_many :ai_runs, RestoSheetAI.Workspaces.AIRun
    has_many :exports, RestoSheetAI.Workspaces.Export

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(workbook, attrs) do
    workbook
    |> cast(attrs, [:title, :status, :version, :active_sheet_id, :snapshot])
    |> validate_required([:title, :status, :version, :active_sheet_id, :snapshot])
    |> validate_number(:version, greater_than: 0)
  end
end
