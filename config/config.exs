# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :resto_sheet_ai,
  namespace: RestoSheetAI,
  ecto_repos: [RestoSheetAI.Repo],
  ai_provider: RestoSheetAI.AI.RuleBasedProvider,
  google_sheets_client: RestoSheetAI.Integrations.GoogleSheets.DemoClient,
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :resto_sheet_ai, RestoSheetAIWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: RestoSheetAIWeb.ErrorHTML, json: RestoSheetAIWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: RestoSheetAI.PubSub,
  live_view: [signing_salt: "ZZczieyo"]

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :resto_sheet_ai, RestoSheetAI.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  resto_sheet_ai: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  resto_sheet_ai: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

config :resto_sheet_ai, :openai,
  api_key: nil,
  model: "gpt-4o-mini"

config :resto_sheet_ai, :google_oauth,
  client_id: nil,
  client_secret: nil,
  redirect_uri: nil

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
