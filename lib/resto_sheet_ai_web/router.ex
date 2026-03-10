defmodule RestoSheetAIWeb.Router do
  use RestoSheetAIWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {RestoSheetAIWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", RestoSheetAIWeb do
    pipe_through :browser

    get "/auth/google", GoogleAuthController, :start
    get "/auth/google/callback", GoogleAuthController, :callback
    live "/", WorkspaceLive
  end

  # Other scopes may use custom stacks.
  # scope "/api", RestoSheetAIWeb do
  #   pipe_through :api
  # end

  # Enable Swoosh mailbox preview in development
  if Application.compile_env(:resto_sheet_ai, :dev_routes) do
    scope "/dev" do
      pipe_through :browser

      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
