defmodule PartyGameWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :party_game

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  @session_options [
    store: :cookie,
    key: "_party_game_key",
    signing_salt: "BvJBnS6J",
    same_site: "Lax",
    http_only: true,
    secure: Application.compile_env(:party_game, :secure_cookies, false)
  ]

  socket "/socket", PartyGameWeb.UserSocket,
    websocket: [max_frame_size: 65_536],
    longpoll: false,
    max_channels_per_transport: 20

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :party_game,
    gzip: Mix.env == :prod,
    only: PartyGameWeb.static_paths()

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    plug Phoenix.CodeReloader
  end

  plug Phoenix.LiveDashboard.RequestLogger,
    param_key: "request_logger",
    cookie_key: "request_logger"

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, {:multipart, length: 1_000_000, file_length: 1_000_000}, :json],
    pass: ["*/*"],
    length: 1_000_000,
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug PartyGameWeb.Router
end
