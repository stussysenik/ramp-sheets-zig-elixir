defmodule RestoSheetAI.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      RestoSheetAIWeb.Telemetry,
      RestoSheetAI.Repo,
      {DNSCluster, query: Application.get_env(:resto_sheet_ai, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: RestoSheetAI.PubSub},
      {Task.Supervisor, name: RestoSheetAI.TaskSupervisor},
      # Start to serve requests, typically the last entry
      RestoSheetAIWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: RestoSheetAI.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    RestoSheetAIWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
