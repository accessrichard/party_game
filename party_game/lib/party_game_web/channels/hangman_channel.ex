defmodule PartyGameWeb.HangmanChannel do
    require Logger
    use PartyGameWeb, :channel
    use PartyGameWeb.GameChannel

    alias PartyGame.Server
    alias PartyGame.Lobby
    alias PartyGame.Games.Hangman.HangmanGame

    @channel_name "hangman:"
    @max_words 200
    @max_word_length 100
    @max_guess_length 100

    @impl true
    def join(@channel_name <> room_name, payload, socket) do
      Logger.info("Join #{@channel_name}#{room_name} for: #{Map.get(payload, "name")}")

      case Server.lookup(room_name) do
        {:ok, _} ->
         socket =
            socket
            |> assign(:name, Map.get(payload, "name"))
            |> assign(:game, Server.get_game(room_name))
          send(self(), :after_join)
          {:ok, socket}

        _ ->
          {:error, %{reason: "game_not_found"}}
      end
    end

    @impl true
    def handle_info(:after_join, socket) do
      Server.get_game(game_code(socket.topic))
      |> Lobby.update_player_location(socket.assigns.name, "hangman")
      |> Server.update_game()

      {:noreply, socket}
    end

    @impl true
    def handle_in("end_game", _, socket) do
      game_room = Server.get_game(game_code(socket.topic))
       |> Lobby.update_player_location(socket.assigns.name, "lobby")
       |> Server.update_game()

       broadcast_from(socket, "handle_quit", %{
        "returnToLobby" => socket.assigns.name == game_room.room_owner
       })
       {:noreply, socket}
    end

    @impl true
    def handle_in("word", _, socket) do
      game_room = Server.get_game(game_code(socket.topic))
        |> HangmanGame.change_word
        |> Server.update_game

      broadcast(socket, "word", %{"word" => game_room.game.display_word})
      {:noreply, socket}
    end

    @impl true
    def handle_in("start", _, socket) do
        game_room = Server.get_game(game_code(socket.topic))
        |> HangmanGame.change_word
        |> Server.update_game

      broadcast(socket, "word", %{"word" => game_room.game.display_word})
      {:noreply, socket}
    end

    @impl true
    def handle_in("guess", %{"guess" => guess} = payload, socket) when is_binary(guess) do
      over? = Map.get(payload, "isOver", false)
      trimmed_guess = String.slice(guess, 0, @max_guess_length)

      game_room =
        Server.get_game(game_code(socket.topic))
        |> HangmanGame.guess(trimmed_guess)
        |> Server.update_game()

      broadcast(socket, "handle_guess", %{
        "word" => game_room.game.display_word,
        "guesses" => HangmanGame.wrong_guesses(game_room),
        "isWinner" => HangmanGame.winner?(game_room),
        "winningWord" => (if over?, do: game_room.game.word, else: "")
      })
      {:noreply, socket}
    end

    @impl true
    def handle_in("new_game", payload, socket) do
        game_room =
        Server.get_game(game_code(socket.topic))
        |> new_game(payload)
        |> HangmanGame.change_word()
        |> Server.update_game()

      broadcast(socket, "handle_new_game", new_game_view(game_room))


      {:noreply, socket}
    end


  def new_game(game_room, payload) do
    words =
      payload
      |> Map.get("words", [])
      |> sanitize_words()

    settings = Map.get(payload, "settings", %{})
    game = HangmanGame.new(%{name: "hangman", words: words, settings: settings})
    Lobby.set_game(game_room, game)
  end

  defp sanitize_words(words) when is_list(words) do
    words
    |> Enum.take(@max_words)
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.slice(&1, 0, @max_word_length))
  end

  defp sanitize_words(_), do: []

  def new_game_view(game_room) do
    %{
      "word" => game_room.game.display_word,
      "guesses" => HangmanGame.wrong_guesses(game_room)
    }
  end
  end
