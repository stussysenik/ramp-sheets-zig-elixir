defmodule RestoSheetAIWeb.GoogleAuthController do
  use RestoSheetAIWeb, :controller

  alias RestoSheetAI.Integrations.GoogleOAuth
  alias RestoSheetAI.Workspaces

  def start(conn, _params) do
    state = Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)

    case GoogleOAuth.authorization_url(state) do
      {:ok, url} ->
        conn
        |> put_session(:google_oauth_state, state)
        |> redirect(external: url)

      {:error, :missing_google_oauth_config} ->
        conn
        |> put_flash(
          :error,
          "Set GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, and GOOGLE_REDIRECT_URI first."
        )
        |> redirect(to: ~p"/")
    end
  end

  def callback(conn, %{"code" => code, "state" => state}) do
    if get_session(conn, :google_oauth_state) != state do
      conn
      |> put_flash(:error, "Google OAuth state check failed.")
      |> redirect(to: ~p"/")
    else
      %{user: user} = Workspaces.ensure_demo_workspace!()

      with {:ok, token} <- GoogleOAuth.exchange_code(code),
           {:ok, profile} <- GoogleOAuth.fetch_profile(token["access_token"]) do
        Workspaces.upsert_google_connection!(user, %{
          access_token: token["access_token"],
          account_email: profile["email"],
          metadata: %{"profile" => profile},
          refresh_token: token["refresh_token"],
          scope: token["scope"] || Enum.join(GoogleOAuth.scopes(), " "),
          token_expires_at: expires_at(token["expires_in"])
        })

        conn
        |> delete_session(:google_oauth_state)
        |> put_flash(:info, "Google Drive connected for #{profile["email"]}.")
        |> redirect(to: ~p"/")
      else
        {:error, reason} ->
          conn
          |> put_flash(:error, "Google connection failed: #{inspect(reason)}")
          |> redirect(to: ~p"/")
      end
    end
  end

  def callback(conn, %{"error" => error}) do
    conn
    |> put_flash(:error, "Google denied the request: #{error}.")
    |> redirect(to: ~p"/")
  end

  defp expires_at(nil), do: nil

  defp expires_at(expires_in) when is_binary(expires_in) do
    expires_in
    |> String.to_integer()
    |> expires_at()
  end

  defp expires_at(expires_in) when is_integer(expires_in) do
    DateTime.add(DateTime.utc_now(), expires_in, :second)
  end
end
