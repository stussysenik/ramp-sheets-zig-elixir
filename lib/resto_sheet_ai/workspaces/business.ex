defmodule RestoSheetAI.Workspaces.Business do
  use Ecto.Schema
  import Ecto.Changeset

  schema "businesses" do
    field :name, :string
    field :timezone, :string, default: "America/Chicago"

    belongs_to :user, RestoSheetAI.Workspaces.User
    has_many :workbooks, RestoSheetAI.Workspaces.Workbook

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(business, attrs) do
    business
    |> cast(attrs, [:name, :timezone])
    |> validate_required([:name, :timezone])
  end
end
