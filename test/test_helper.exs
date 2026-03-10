ExUnit.start()
Application.put_env(:resto_sheet_ai, :ai_provider, RestoSheetAI.AI.RuleBasedProvider)

Application.put_env(
  :resto_sheet_ai,
  :google_sheets_client,
  RestoSheetAI.Integrations.GoogleSheets.DemoClient
)

Ecto.Adapters.SQL.Sandbox.mode(RestoSheetAI.Repo, :manual)
