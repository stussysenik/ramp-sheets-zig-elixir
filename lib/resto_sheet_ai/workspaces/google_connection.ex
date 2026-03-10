defmodule RestoSheetAI.Workspaces.GoogleConnection do
  use Ecto.Schema
  import Ecto.Changeset

  schema "google_connections" do
    field :access_token, :string
    field :account_email, :string
    field :metadata, :map, default: %{}
    field :refresh_token, :string
    field :scope, :string
    field :token_expires_at, :utc_datetime_usec

    belongs_to :user, RestoSheetAI.Workspaces.User

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(connection, attrs) do
    connection
    |> cast(attrs, [
      :access_token,
      :account_email,
      :metadata,
      :refresh_token,
      :scope,
      :token_expires_at
    ])
    |> validate_required([:metadata])
    |> unique_constraint(:user_id)
  end
end
