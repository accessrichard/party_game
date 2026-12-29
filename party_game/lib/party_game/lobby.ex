defmodule PartyGame.Lobby do
  alias PartyGame.Game.Player
  alias PartyGame.Server
  alias PartyGame.Game.GameRoom

  @max_players 20
  @max_name_length 30

  def new(fields \\ []) do
    GameRoom.new(fields)
  end

  def set_game(%GameRoom{} = game_room, game) do
    %{game_room | game: game}
  end

  def gen_room_name(%GameRoom{} = game) do
    %{game | room_name: Server.room_name()}
  end

  def start_game(%GameRoom{} = game_room) do
    %{game_room | started: true}
  end

  def stop_game(%GameRoom{} = game_room) do
    %{game_room | started: false}
  end

  def add_player(%GameRoom{} = game_room, %{} = player) do
    player_name = Map.get(player, "name")

    with {:ok, _} <- game_stopped(game_room),
         {:ok, _} <- room_not_full(game_room),
         {:ok, _} <- required(player_name, "Player name"),
         {:ok, _} <- valid_name_length(player_name),
         {:ok, _} <- name_taken(game_room, player_name) do
      %{
        game_room
        | players: [Player.add_player(player) | game_room.players],
          room_owner: game_room.room_owner || player_name
      }
    else
      error -> error
    end
  end

  def add_player(%GameRoom{} = game_room, player_name) do
    with {:ok, _} <- game_stopped(game_room),
         {:ok, _} <- room_not_full(game_room),
         {:ok, _} <- required(player_name, "Player name"),
         {:ok, _} <- valid_name_length(player_name),
         {:ok, _} <- name_taken(game_room, player_name) do
      %{
        game_room
        | players: [Player.add_player(player_name) | game_room.players],
          room_owner: game_room.room_owner || player_name
      }
    else
      error -> error
    end
  end

  def add_player!(%GameRoom{} = game_room, player_name) do
    with %GameRoom{} = game <- add_player(game_room, player_name) do
      game
    else
      error -> raise error
    end
  end

  def update_player_location(%GameRoom{} = game_room, player_name, location) do
    player = get_player(game_room, player_name)

    if player == nil do
      game_room
    else
      update_player(game_room, %{player | location: location})
    end
  end

  def update_all_player_locations(%GameRoom{} = game_room, location) do
    players = Enum.map(game_room.players, &%{&1 | location: location})
    %{game_room | players: players}
  end

  def update_settings(%GameRoom{} = game_room, settings) do
    %{game_room | game: %{game_room.game | settings: settings}}
  end

  def name_taken(%GameRoom{} = game_room, player_name) do
    case player_exists?(game_room, player_name) do
      false -> {:ok, player_name}
      true -> {:error, %{player_name: "Name taken. Choose a different name."}}
    end
  end

  def player_exists?(%GameRoom{} = game, player_name) do
    case Enum.find(game.players, fn player -> player.name == player_name end) do
      nil -> false
      _ -> true
    end
  end

  def remove_player(%GameRoom{} = game, player_name) do
    %{game | players: Enum.filter(game.players, &(&1.name !== player_name))}
  end

  def update_player(%GameRoom{} = game, %Player{} = player) do
    %{
      game
      | players:
          Enum.map(game.players, fn p ->
            if p.name == player.name, do: player, else: p
          end)
    }
  end

  def random_player(%GameRoom{} = game_room) do
    hd(Enum.take_random(game_room.players, 1))
  end

  def next_turn(%GameRoom{} = game_room, current_player_name_turn, random_first_turn? \\ true) do
    first_turn? = current_player_name_turn == nil

    cond do
      first_turn? && random_first_turn? ->
        random_player(game_room)

      first_turn? == true ->
        index =
          find_index_round_robin(game_room.players, &(game_room.room_owner == &1.name))

        Enum.at(game_room.players, index - 1)

      true ->
        index =
          find_index_round_robin(game_room.players, &(current_player_name_turn == &1.name))

        Enum.at(game_room.players, index)
    end
  end

  def find_index_round_robin(enumerable, fun) do
    result =
      Enumerable.reduce(enumerable, {:cont, {:not_found, 0}}, fn entry, {_, index} ->
        if fun.(entry), do: {:halt, {:found, index}}, else: {:cont, {:not_found, index + 1}}
      end)

    case elem(result, 1) do
      {:found, index} -> if index >= length(enumerable) - 1, do: 0, else: index + 1
      {:not_found, _} -> 0
    end
  end

  def update_room_owner(%GameRoom{} = game, owner) do
    %{game | room_owner: owner}
  end

  def players(%GameRoom{} = game_room, location) do
    game_room.players
    |> Enum.filter(&(&1.location == location))
    |> Enum.map(& &1.name)
  end

  def get_player(%GameRoom{} = game, %Player{} = player) do
    Enum.find(game.players, &(&1.name == player.name))
  end

  def get_player(%GameRoom{} = game, player_name) when is_bitstring(player_name) do
    Enum.find(game.players, &(&1.name == player_name))
  end

  defp game_stopped(%{started: true}), do: {:error, "Game is already started."}
  defp game_stopped(%{started: false}), do: {:ok, false}

  defp room_not_full(%GameRoom{players: players}) when length(players) >= @max_players do
    {:error, "Room is full."}
  end

  defp room_not_full(_), do: {:ok, :ok}

  defp valid_name_length(name) when is_binary(name) do
    if String.length(name) <= @max_name_length do
      {:ok, name}
    else
      {:error, "Player name must be #{@max_name_length} characters or fewer."}
    end
  end

  defp required(nil, field), do: {:error, "#{field} is required"}
  defp required("", field), do: required(nil, field)
  defp required(name, _field) when is_binary(name), do: {:ok, name}
  defp required(_, field), do: {:error, "#{field} must be a string"}
end
