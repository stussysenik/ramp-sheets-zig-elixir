defmodule RestoSheetAI.Repo do
  use Ecto.Repo,
    otp_app: :resto_sheet_ai,
    adapter: Ecto.Adapters.SQLite3
end
