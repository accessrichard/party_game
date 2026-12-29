defmodule PartyGameWeb.CanvasChannelTest do
  use PartyGameWeb.ChannelCase

  alias PartyGame.Server
  alias PartyGame.Lobby
  alias PartyGame.Games.Canvas.CanvasGame

  setup do
    room_name = "canvas_sec_#{System.unique_integer([:positive])}"

    game_room =
      Lobby.new()
      |> Map.put(:room_name, room_name)
      |> Lobby.add_player("drawer")
      |> Lobby.add_player("guesser")
      |> Lobby.update_player_location("drawer", "canvas")
      |> Lobby.update_player_location("guesser", "canvas")
      |> Lobby.set_game(CanvasGame.new(%{name: "free_draw", turn: "drawer", word: "apple"}))

    {:ok, _pid} = Server.start(game_room)

    on_exit(fn -> Server.stop(room_name) end)

    {:ok, _, drawer_socket} =
      PartyGameWeb.UserSocket
      |> socket("drawer", %{})
      |> subscribe_and_join(PartyGameWeb.CanvasChannel, "canvas:#{room_name}", %{
        "name" => "drawer",
        "size" => [500, 500]
      })

    {:ok, _, guesser_socket} =
      PartyGameWeb.UserSocket
      |> socket("guesser", %{})
      |> subscribe_and_join(PartyGameWeb.CanvasChannel, "canvas:#{room_name}", %{
        "name" => "guesser",
        "size" => [500, 500]
      })

    %{drawer_socket: drawer_socket, guesser_socket: guesser_socket, room_name: room_name}
  end

  test "broadcasts sanitized allowlisted drawing commands from active drawer", %{
    drawer_socket: socket
  } do
    push(socket, "commands", %{
      "commands" => [
        %{"command" => "strokeStyle", "value" => "#ff0000", "op" => "assign"},
        %{"command" => "beginPath", "value" => nil, "op" => "function"},
        %{"command" => "moveTo", "value" => [10, 20], "op" => "function"},
        %{"command" => "lineTo", "value" => [[15, 25], ["bad", 30]], "op" => "function"},
        %{"command" => "stroke", "value" => nil, "op" => "function"},
        %{"command" => "constructor", "value" => ["evil"], "op" => "function"},
        %{"command" => "fillText", "value" => ["injected", 0, 0], "op" => "function"},
        %{"command" => "strokeStyle", "value" => "javascript:alert(1)", "op" => "assign"}
      ]
    })

    assert_broadcast "commands", %{
      "commands" => [
        %{"command" => "strokeStyle", "value" => "#ff0000", "op" => "assign"},
        %{"command" => "beginPath", "value" => nil, "op" => "function"},
        %{"command" => "moveTo", "value" => [10, 20], "op" => "function"},
        %{"command" => "lineTo", "value" => [[15, 25]], "op" => "function"},
        %{"command" => "stroke", "value" => nil, "op" => "function"}
      ]
    }
  end

  test "drops drawing commands from non-turn players in multiplayer rooms", %{
    guesser_socket: socket
  } do
    push(socket, "commands", %{
      "commands" => [
        %{"command" => "beginPath", "value" => nil, "op" => "function"}
      ]
    })

    refute_broadcast "commands", _
  end
end
