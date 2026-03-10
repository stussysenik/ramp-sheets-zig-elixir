defmodule RestoSheetAI.Integrations.GoogleOAuth do
  @moduledoc false

  @auth_url "https://accounts.google.com/o/oauth2/v2/auth"
  @token_url "https://oauth2.googleapis.com/token"
  @userinfo_url "https://www.googleapis.com/oauth2/v2/userinfo"
  @scopes [
    "openid",
    "email",
    "profile",
    "https://www.googleapis.com/auth/drive.file",
    "https://www.googleapis.com/auth/spreadsheets"
  ]

  def authorization_url(state) do
    config = oauth_config()

    with {:ok, client_id} <- fetch(config, :client_id),
         {:ok, redirect_uri} <- fetch(config, :redirect_uri) do
      query =
        URI.encode_query(%{
          access_type: "offline",
          client_id: client_id,
          include_granted_scopes: "true",
          prompt: "consent",
          redirect_uri: redirect_uri,
          response_type: "code",
          scope: Enum.join(@scopes, " "),
          state: state
        })

      {:ok, "#{@auth_url}?#{query}"}
    end
  end

  def exchange_code(code) do
    with {:ok, client_id} <- fetch(oauth_config(), :client_id),
         {:ok, client_secret} <- fetch(oauth_config(), :client_secret),
         {:ok, redirect_uri} <- fetch(oauth_config(), :redirect_uri),
         {:ok, %{status: 200, body: body}} <-
           Req.post(@token_url,
             form: [
               client_id: client_id,
               client_secret: client_secret,
               code: code,
               grant_type: "authorization_code",
               redirect_uri: redirect_uri
             ]
           ) do
      {:ok, body}
    else
      {:ok, %{status: status, body: body}} -> {:error, {:google_token_error, status, body}}
      error -> error
    end
  end

  def refresh_token(refresh_token) do
    with {:ok, client_id} <- fetch(oauth_config(), :client_id),
         {:ok, client_secret} <- fetch(oauth_config(), :client_secret),
         {:ok, %{status: 200, body: body}} <-
           Req.post(@token_url,
             form: [
               client_id: client_id,
               client_secret: client_secret,
               grant_type: "refresh_token",
               refresh_token: refresh_token
             ]
           ) do
      {:ok, body}
    else
      {:ok, %{status: status, body: body}} -> {:error, {:google_refresh_error, status, body}}
      error -> error
    end
  end

  def fetch_profile(access_token) do
    case Req.get(@userinfo_url, auth: {:bearer, access_token}) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status, body: body}} -> {:error, {:google_profile_error, status, body}}
      {:error, reason} -> {:error, reason}
    end
  end

  def scopes, do: @scopes

  defp oauth_config do
    Application.get_env(:resto_sheet_ai, :google_oauth, [])
  end

  defp fetch(config, key) do
    case Keyword.get(config, key) do
      nil -> {:error, :missing_google_oauth_config}
      "" -> {:error, :missing_google_oauth_config}
      value -> {:ok, value}
    end
  end
end
