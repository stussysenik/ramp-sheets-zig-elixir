defmodule RestoSheetAI.Workspaces.AIRun do
  use Ecto.Schema
  import Ecto.Changeset

  schema "ai_runs" do
    field :assistant_text, :string
    field :metadata, :map, default: %{}
    field :prompt, :string
    field :provider, :string
    field :status, :string, default: "pending"
    field :tool_calls, :map, default: %{"calls" => []}

    belongs_to :workbook, RestoSheetAI.Workspaces.Workbook

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(ai_run, attrs) do
    ai_run
    |> cast(attrs, [:assistant_text, :metadata, :prompt, :provider, :status, :tool_calls])
    |> validate_required([:metadata, :prompt, :provider, :status, :tool_calls])
  end
end
