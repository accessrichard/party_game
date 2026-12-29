defmodule PartyGame.SecurityHardeningTest do
  use PartyGameWeb.ConnCase, async: false

  alias PartyGame.Game.{GameRoom, GenericSettings, MultipleChoiceSettings}
  alias PartyGame.Games.Story.StoryGame
  alias PartyGame.Lobby
  alias PartyGame.PartyGameTimer
  alias PartyGameWeb.Plugs.RateLimit

  describe "DoS and resource bounds" do
    test "MultipleChoiceSettings clamps extreme and negative values" do
      settings =
        MultipleChoiceSettings.apply_settings(%MultipleChoiceSettings{}, %{
          rounds: 100_000,
          question_time: 9_999,
          next_question_time: -5,
          wrong_answer_timeout: 999
        })

      assert settings.rounds == 50
      assert settings.question_time == 120
      assert settings.next_question_time == 1
      assert settings.wrong_answer_timeout == 30
    end

    test "GenericSettings clamps round_time" do
      low = GenericSettings.apply_settings(%GenericSettings{}, %{round_time: -10})
      high = GenericSettings.apply_settings(%GenericSettings{}, %{round_time: 10_000})

      assert low.round_time == 5
      assert high.round_time == 300
    end

    test "Lobby rejects overly long player names and enforces max players" do
      room = GameRoom.new()
      assert {:error, _} = Lobby.add_player(room, String.duplicate("a", 31))

      full_room =
        Enum.reduce(1..20, room, fn i, acc ->
          Lobby.add_player(acc, "player#{i}")
        end)

      assert length(full_room.players) == 20
      assert {:error, "Room is full."} = Lobby.add_player(full_room, "player21")
    end

    test "StoryGame.tokenize rejects stories over max length" do
      huge = String.duplicate("a", 10_001)
      assert is_binary(StoryGame.tokenize(huge))
      assert String.starts_with?(StoryGame.tokenize(huge), "error:")
    end

    test "PartyGameTimer handles negative duration safely without crashing" do
      key = "sec_test_#{System.unique_integer([:positive])}"
      assert {:ok, _} = PartyGameTimer.start_timer(key, -5000, %{module: Enum, function: :count, args: [[]]})
      assert :ok = PartyGameTimer.cancel_timer(key)
    end
  end

  describe "Rate limiting plug" do
    test "returns 429 once limit is exceeded" do
      Application.put_env(:party_game, :rate_limit_enabled, true)

      on_exit(fn ->
        Application.put_env(:party_game, :rate_limit_enabled, false)
      end)

      bucket = "test_bucket_#{System.unique_integer([:positive])}"
      opts = RateLimit.init(max_requests: 2, window_ms: 60_000, bucket: bucket)

      conn1 = RateLimit.call(build_conn(:get, "/api/game/list"), opts)
      conn2 = RateLimit.call(build_conn(:get, "/api/game/list"), opts)
      conn3 = RateLimit.call(build_conn(:get, "/api/game/list"), opts)

      refute conn1.halted
      refute conn2.halted
      assert conn3.halted
      assert conn3.status == 429
    end
  end

  describe "HTTP security headers" do
    test "GET / includes hardened browser security headers", %{conn: conn} do
      conn = get(conn, "/")
      assert conn.status == 200
      assert get_resp_header(conn, "x-frame-options") == ["DENY"]
      assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
      assert get_resp_header(conn, "referrer-policy") == ["strict-origin-when-cross-origin"]
      assert [csp] = get_resp_header(conn, "content-security-policy")
      assert csp =~ "default-src 'self'"
      assert csp =~ "object-src 'none'"
      assert csp =~ "frame-ancestors 'none'"
    end
  end
end
