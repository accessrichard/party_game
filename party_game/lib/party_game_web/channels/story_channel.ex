defmodule PartyGameWeb.StoryChannel do
  require Logger

  use PartyGameWeb, :channel
  use PartyGameWeb.GameChannel

  alias PartyGame.Games.Story.StoryGame
  alias PartyGame.Game.{Story, StoryToken}
  alias PartyGame.{Server, Lobby}

  @channel_name "story:"
  @max_tokens 500
  @max_token_value_length 200

  def channel_name, do: @channel_name

  @impl true
  def join(@channel_name <> room_name, payload, socket) do
    Logger.debug("Join #{@channel_name}#{room_name} for: #{Map.get(payload, "name")}")

    case Server.lookup(room_name) do
      {:ok, _} ->
        socket =
          socket
          |> assign(:name, Map.get(payload, "name"))

        send(self(), :after_join)
        {:ok, socket}

      _ ->
        {:error, %{reason: "game_not_found"}}
    end
  end

  @impl true
  def handle_info(:after_join, socket) do
    Logger.debug("After Join #{socket.topic} for: #{socket.assigns.name}")

    Server.get_game(game_code(socket.topic))
      |> Lobby.update_player_location(socket.assigns.name, "story")
      |> Server.update_game()


    {:noreply, socket}
  end

  @impl true
  def handle_in("new_game", payload, socket) do
    Logger.debug("New Story Game #{socket.topic} from #{socket.assigns.name}")
    game_room = Server.get_game(game_code(socket.topic))

    payload =
      if game_room.game != nil and Map.has_key?(payload, "turn") and game_room.game.turn != nil,
        do: Map.put(payload, "turn", game_room.game.turn),
        else: payload

    settings = Map.get(payload, "settings", %{})
    round_time = clamp_round_time(Map.get(settings, "roundTime", 60))
    settings = Map.put(settings, "round_time", round_time)
    payload = Map.put(payload, "settings", settings)

    story = StoryGame.create(%Story{}, payload)

    game_room =
      Lobby.set_game(game_room, story)
      |> StoryGame.advance()
      |> Server.update_game()

    broadcast(socket, "handle_new_game", %{
      tokens: game_room.game.tokens,
      name: game_room.game.name,
      turn: game_room.game.turn,
      token_index: game_room.game.token_index,
      type: game_room.game.type,
      settings: game_room.game.settings,
      startTimerTime: DateTime.utc_now()
    })

    {:noreply, socket}
  end

  @impl true
  def handle_in("end_game", _, socket) do
    Server.get_game(game_code(socket.topic))
    |> Lobby.update_player_location(socket.assigns.name, "lobby")
    |> Server.update_game()

    broadcast_from(socket, "handle_quit", %{
      "returnToLobby" => true
    })

    {:noreply, socket}
  end

  @impl true
  def handle_in("update_token", updated_token, socket) when is_map(updated_token) do
    game_room = Server.get_game(game_code(socket.topic))

    updated_token =
      updated_token
      |> sanitize_token_value()
      |> Map.put_new("updated_by", socket.assigns.name)

    case updated?(game_room.game, updated_token) do
      true ->
        game_room =
          game_room
          |> StoryGame.update_token(StoryToken.create_token(updated_token))
          |> StoryGame.advance()
          |> Server.update_game()

        broadcast(socket, "handle_update_token", %{
          token: updated_token,
          turn: game_room.game.turn,
          token_index: game_room.game.token_index
        })

        {:noreply, socket}

      false ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_in("update_tokens", updated_tokens, socket) when is_list(updated_tokens) do
    game_room = Server.get_game(game_code(socket.topic))

    new_tokens =
      updated_tokens
      |> Enum.take(@max_tokens)
      |> Enum.filter(&is_map/1)
      |> Enum.map(fn token_map ->
        token_map
        |> sanitize_token_value()
        |> Map.put("updated_by", socket.assigns.name)
        |> StoryToken.create_token()
      end)

    game_room =
      game_room
      |> StoryGame.update_tokens(new_tokens)
      |> StoryGame.advance()
      |> Server.update_game()

    broadcast(socket, "handle_update_tokens", %{
      tokens: new_tokens,
      turn: game_room.game.turn,
      token_index: game_room.game.token_index,
      startTimerTime: DateTime.utc_now(),
      isOver: game_room.game.over?
    })

    {:noreply, socket}
  end

  @impl true
  def handle_in("submit_form", %{"tokens" => tokens}, socket) when is_list(tokens) do
    game_room = Server.get_game(game_code(socket.topic))

    sanitized_tokens =
      tokens
      |> Enum.take(@max_tokens)
      |> Enum.filter(&is_map/1)
      |> Enum.map(fn token_map ->
        token_map
        |> sanitize_token_value()
        |> StoryToken.create_token()
      end)

    broadcast(socket, "handle_submit_form", %{
      tokens: sanitized_tokens,
      name: game_room.game.name,
      turn: game_room.game.turn,
      type: game_room.game.type
    })

    {:noreply, socket}
  end

  def handle_in("submit_form", _form, socket), do: {:noreply, socket}

  def updated?(%Story{} = story, new_token) do
    token = Enum.find(story.tokens, fn x -> x.id == new_token["id"] end)
    token && token.value !== new_token["value"]
  end

  defp sanitize_token_value(%{"value" => value} = token_map) when is_binary(value) do
    Map.put(token_map, "value", String.slice(value, 0, @max_token_value_length))
  end

  defp sanitize_token_value(token_map), do: token_map

  defp clamp_round_time(val) when is_integer(val), do: val |> max(5) |> min(300)

  defp clamp_round_time(val) when is_binary(val) do
    case Integer.parse(val) do
      {n, ""} -> clamp_round_time(n)
      _ -> 60
    end
  end

  defp clamp_round_time(_), do: 60
end
