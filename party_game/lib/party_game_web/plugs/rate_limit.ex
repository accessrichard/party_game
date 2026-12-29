defmodule PartyGameWeb.Plugs.RateLimit do
  @moduledoc """
  IP-based rate limiting plug backed by Cachex (:party_game_cache).
  """
  import Plug.Conn

  @default_max_requests 60
  @default_window_ms :timer.minutes(1)

  def init(opts) do
    %{
      max_requests: Keyword.get(opts, :max_requests, @default_max_requests),
      window_ms: Keyword.get(opts, :window_ms, @default_window_ms),
      bucket: Keyword.get(opts, :bucket, "api")
    }
  end

  def call(conn, %{max_requests: max_requests, window_ms: window_ms, bucket: bucket}) do
    if Application.get_env(:party_game, :rate_limit_enabled, true) do
      key = {:rate_limit, bucket, client_ip(conn)}

      case Cachex.incr(:party_game_cache, key, 1) do
        {:ok, 1} ->
          Cachex.expire(:party_game_cache, key, window_ms)
          conn

        {:ok, count} when count <= max_requests ->
          conn

        {:ok, _count} ->
          conn
          |> put_resp_content_type("application/json")
          |> send_resp(429, Jason.encode!(%{error: "Too many requests. Please try again later."}))
          |> halt()

        _ ->
          conn
      end
    else
      conn
    end
  end

  defp client_ip(conn) do
    if Application.get_env(:party_game, :trust_proxy_headers, false) do
      case get_req_header(conn, "x-forwarded-for") do
        [forwarded | _] ->
          forwarded
          |> String.split(",")
          |> List.first()
          |> String.trim()

        [] ->
          conn.remote_ip |> :inet.ntoa() |> to_string()
      end
    else
      conn.remote_ip |> :inet.ntoa() |> to_string()
    end
  end
end
