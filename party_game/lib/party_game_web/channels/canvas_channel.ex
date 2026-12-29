defmodule PartyGameWeb.CanvasChannel do
  require Logger
  use PartyGameWeb, :channel
  use PartyGameWeb.GameChannel

  alias PartyGame.Server
  alias PartyGame.Lobby
  alias PartyGame.Games.Canvas.CanvasGame
  alias PartyGame.Game.GameRoom
  alias PartyGameWeb.Presence
  alias PartyGame.ChannelWatcher

  @channel_name "canvas:"
  @max_commands 200
  @max_points_per_command 2_000
  @max_words 200
  @max_word_length 100
  @max_guess_length 100
  @valid_color_regex ~r/^(?:#[0-9a-fA-F]{3,8}|rgb\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*\))$/

  @impl true
  def join(@channel_name <> room_name, payload, socket) do
    Logger.debug("Join #{@channel_name}#{room_name} for: #{Map.get(payload, "name")}")

    case Server.lookup(room_name) do
      {:ok, _} ->
        name = Map.get(payload, "name")
        socket = assign(socket, :name, name)
        send(self(), {:after_join, payload})
        {:ok, socket}

      _ ->
        send(self(), {:after_join, :game_not_found})
        {:ok, socket}
    end
  end

  @impl true
  def handle_info({:after_join, payload}, socket) do
    :ok =
      ChannelWatcher.monitor(self(), {__MODULE__, :leave, [socket.topic, socket.assigns.name]})

    size = Map.get(payload, "size", [])
    name = Map.get(payload, "name", "")

    Server.get_game(game_code(socket.topic))
    |> CanvasGame.add_size(name, size)
    |> Lobby.update_player_location(name, "canvas")
    |> Server.update_game()

    {:noreply, socket}
  end

  @impl true
  def handle_in("commands", %{"commands" => commands}, socket) when is_list(commands) do
    game_room = Server.get_game(game_code(socket.topic))

    if can_draw?(game_room, socket.assigns[:name]) do
      sanitized = sanitize_commands(commands)

      if sanitized != [] do
        game_room
        |> CanvasGame.touch_expires()
        |> Server.update_game()

        broadcast_from(socket, "commands", %{"commands" => sanitized})
      end
    end

    {:noreply, socket}
  end

  def handle_in("commands", _payload, socket), do: {:noreply, socket}

  @impl true
  def handle_in("size", payload, socket) do
    broadcast_from(socket, "handle_size", payload)
    {:noreply, socket}
  end

  @impl true
  def handle_in("end_game", payload, socket) do
    game =
      Server.get_game(game_code(socket.topic))
      |> Lobby.update_player_location(socket.assigns.name, "lobby")
      |> Server.update_game()

    player_names = Lobby.players(game, "canvas")
    count_active = Enum.count(player_names)
    advance_turn = Map.get(payload, "advance_turn", false)

    cancel_timer(game)

    cond do
      game.room_owner == socket.assigns.name ->
        broadcast_from(socket, "handle_quit", %{})
        {:noreply, socket}

      count_active < 1 ->
        broadcast_from(socket, "handle_quit", %{})
        {:noreply, socket}

      true ->
        handle_in(if(advance_turn, do: "next_turn", else: "switch_editable"), %{}, socket)
    end
  end

  @impl true
  def handle_in("word", _, socket) do
    game_room =
      Server.get_game(game_code(socket.topic))
      |> CanvasGame.touch_expires()
      |> Server.update_game()

    broadcast(socket, "word", %{
      "word" => CanvasGame.word(1, game_room.game.settings.difficulty) |> Enum.at(0)
    })

    {:noreply, socket}
  end

  @impl true
  def handle_in("guess", %{"guess" => guess} = payload, socket) when is_binary(guess) do
    trimmed_guess = String.slice(guess, 0, @max_guess_length)

    game_room =
      Server.get_game(game_code(socket.topic))
      |> CanvasGame.guess(trimmed_guess, socket.assigns.name)
      |> CanvasGame.touch_expires()
      |> Server.update_game()

    resp =
      payload
      |> Map.put("guess", trimmed_guess)
      |> Map.put("winner", game_room.game.winner)

    if game_room.game.winner != nil do
      cancel_timer(game_room)
    end

    broadcast(socket, "handle_guess", resp)
    {:noreply, socket}
  end

  def handle_in("guess", _payload, socket), do: {:noreply, socket}

  @impl true
  def handle_in("new_game", payload, socket) do
    Logger.debug("New Canvas Game #{socket.topic}")
    type = Map.get(payload, "type", "canvas")
    name = Map.get(payload, "name", "canvas_game")

    words =
      payload
      |> Map.get("words", [])
      |> sanitize_words()

    settings = Map.get(payload, "settings", %{})
    round_time = clamp_round_time(Map.get(settings, "roundTime", 45))
    settings = Map.put(settings, "round_time", round_time)

    game_room =
      Server.get_game(game_code(socket.topic))
      |> Lobby.set_game(
        CanvasGame.new(%{name: name, type: type, words: words, settings: settings})
      )
      |> CanvasGame.change_word()
      |> CanvasGame.change_turn()
      |> CanvasGame.start_round()
      |> CanvasGame.touch_expires()
      |> Server.update_game()

    {:ok, time} = start_timer(game_room)

    broadcast(socket, "handle_new_game", %{
      "turn" => game_room.game.turn,
      "word" => game_room.game.word,
      "size" => CanvasGame.min_size(game_room),
      "players" => Lobby.players(game_room, "canvas"),
      "sync" => time,
      "settings" => %{roundTime: round_time}
    })

    {:noreply, socket}
  end

  @impl true
  def handle_in("switch_editable", _, socket) do
    switch_editable(socket.topic)
    {:noreply, socket}
  end

  @impl true
  def handle_in("next_turn", _, socket) do
    next_turn(socket.topic)
    {:noreply, socket}
  end

  def next_turn(topic) do
    Logger.debug("Next Turn called on #{topic}")

    game_room =
      Server.get_game(game_code(topic))
      |> CanvasGame.change_turn()
      |> CanvasGame.change_word()
      |> Server.update_game()

    broadcast_next_turn(game_room)
  end

  defp broadcast_next_turn(%GameRoom{} = game_room) do
    expires_in_sec = CanvasGame.seconds_until_expired(game_room.game.settings.round_time)

    topic = "#{@channel_name}#{game_room.room_name}"

    unless game_room.game.over? or CanvasGame.expired?(game_room, expires_in_sec) do
      {:ok, time} = start_timer(game_room)

      PartyGameWeb.Endpoint.broadcast(topic, "handle_new_game", %{
        "turn" => game_room.game.turn,
        "word" => game_room.game.word,
        "players" => Lobby.players(game_room, "canvas"),
        "isOver" => game_room.game.over?,
        "sync" => time
      })
    else
      PartyGameWeb.Endpoint.broadcast(topic, "handle_quit", %{})
    end
  end

  def switch_editable(topic) do
    Logger.debug("Switch Turn called on #{topic}")

    game_room_original =
      Server.get_game(game_code(topic))

    game_room =
      CanvasGame.change_turn(game_room_original)
      |> CanvasGame.touch_expires()
      |> Server.update_game()

    if game_room_original.game.turn != game_room.game.turn do
      broadcast_next_turn(game_room)
    end
  end

  defp start_timer(%GameRoom{} = game_room) do

    game_code = "#{@channel_name}#{game_room.room_name}"

    Logger.debug("Starting timer with #{game_room.game.settings.round_time} seconds")

    f = if game_room.game.type == "canvas_alternate", do: :switch_editable, else: :next_turn

    PartyGame.PartyGameTimer.start_timer(game_code, game_room.game.settings.round_time * 1000, %{
      module: __MODULE__,
      function: f,
      args: [game_code]
    })
  end

  def leave(topic, name) do
    Logger.debug("ChannelWatcher Leave called: #{topic} name: #{name}")
    lobby = PartyGameWeb.LobbyChannel.channel_name()
    players = Map.keys(Presence.list("#{lobby}#{game_code(topic)}"))

    if players == [] do
      PartyGame.PartyGameTimer.cancel_timer(topic)
    end
  end

  defp cancel_timer(%GameRoom{} = game_room) do
    game_code = "#{@channel_name}#{game_room.room_name}"
    PartyGame.PartyGameTimer.cancel_timer(game_code)
  end

  defp can_draw?(%GameRoom{game: nil}, _name), do: false

  defp can_draw?(%GameRoom{game: game} = game_room, name) do
    game.turn == name or length(Lobby.players(game_room, "canvas")) <= 1
  end

  defp sanitize_commands(commands) do
    commands
    |> Enum.take(@max_commands)
    |> Enum.reduce([], fn cmd, acc ->
      case sanitize_command(cmd) do
        {:ok, valid} -> [valid | acc]
        :invalid -> acc
      end
    end)
    |> Enum.reverse()
  end

  defp sanitize_command(%{"command" => "strokeStyle", "value" => value})
       when is_binary(value) do
    if Regex.match?(@valid_color_regex, value) do
      {:ok, %{"command" => "strokeStyle", "value" => value, "op" => "assign"}}
    else
      :invalid
    end
  end

  defp sanitize_command(%{"command" => "beginPath"}) do
    {:ok, %{"command" => "beginPath", "value" => nil, "op" => "function"}}
  end

  defp sanitize_command(%{"command" => "stroke"}) do
    {:ok, %{"command" => "stroke", "value" => nil, "op" => "function"}}
  end

  defp sanitize_command(%{"command" => "clearRect"}) do
    {:ok, %{"command" => "clearRect", "value" => nil, "op" => "function"}}
  end

  defp sanitize_command(%{"command" => "moveTo", "value" => [x, y]})
       when is_number(x) and is_number(y) and x >= -10_000 and x <= 10_000 and y >= -10_000 and
              y <= 10_000 do
    {:ok, %{"command" => "moveTo", "value" => [x, y], "op" => "function"}}
  end

  defp sanitize_command(%{"command" => "lineTo", "value" => points}) when is_list(points) do
    valid_points =
      points
      |> Enum.take(@max_points_per_command)
      |> Enum.filter(fn
        [x, y] when is_number(x) and is_number(y) ->
          x >= -10_000 and x <= 10_000 and y >= -10_000 and y <= 10_000

        _ ->
          false
      end)

    {:ok, %{"command" => "lineTo", "value" => valid_points, "op" => "function"}}
  end

  defp sanitize_command(_), do: :invalid

  defp sanitize_words(words) when is_list(words) do
    words
    |> Enum.take(@max_words)
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.slice(&1, 0, @max_word_length))
  end

  defp sanitize_words(_), do: []

  defp clamp_round_time(val) when is_integer(val), do: val |> max(5) |> min(300)

  defp clamp_round_time(val) when is_binary(val) do
    case Integer.parse(val) do
      {n, ""} -> clamp_round_time(n)
      _ -> 45
    end
  end

  defp clamp_round_time(_), do: 45
end
