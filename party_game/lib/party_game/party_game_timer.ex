defmodule PartyGame.PartyGameTimer do
  @moduledoc """
  A timer for the party games.
  """
  require Logger
  use GenServer

  @name __MODULE__
  @min_time_ms 1_000
  @max_time_ms 3_600_000

  ## Client API

  @doc """
  key = unique key of the timer
  time = time in ms
  mfa = Module Function and Args to call once timer is completed
  """
  def start_timer(key, time, mfa) do
    GenServer.call(@name, {:start_timer, key, time, mfa})
  end

  def cancel_timer(key) do
    GenServer.call(@name, {:cancel_timer, key})
  end

  ## Server API

  def start_link(_) do
    GenServer.start_link(__MODULE__, [], name: @name)
  end

  @impl true
  def init(_) do
    {:ok, %{timers: Map.new()}}
  end

  @impl true
  def handle_call({:start_timer, key, time, mfa}, _from, state) do
    if Map.get(state.timers, key) != nil do
      cancel(state, key)
    end

    clamped_time = clamp_time(time)
    timer = Process.send_after(self(), {:timer_completed, key, mfa}, clamped_time)
    new_state = put_timer(state, key, mfa, timer)
    {:reply, {:ok, DateTime.utc_now()}, new_state}
  end

  @impl true
  def handle_call({:cancel_timer, key}, _from, state) do
    cancel(state, key)
  end

  defp cancel(state, key) do
    case Map.fetch(state.timers, key) do
      :error ->
        {:reply, :ok, state}

      {:ok, mfa} ->
        Process.cancel_timer(mfa.ref)
        {:reply, :ok, drop_timer(state, key)}
    end
  end

  @impl true
  def handle_info({:timer_completed, key, _}, state) do
    case Map.fetch(state.timers, key) do
      :error ->
        {:noreply, state}

      {:ok, mfa} ->

        Logger.debug("Timer completed for #{mfa.function} #{inspect(mfa.args)}")

        Task.Supervisor.start_child(PartyGame.TaskSupervisor, fn ->
          apply(mfa.module, mfa.function, mfa.args)
        end)

        {:noreply, drop_timer(state, key)}
    end
  end

  defp clamp_time(time) when is_integer(time), do: time |> max(@min_time_ms) |> min(@max_time_ms)
  defp clamp_time(time) when is_float(time), do: time |> round() |> clamp_time()
  defp clamp_time(_), do: @min_time_ms

  defp drop_timer(state, key) do
    %{state | timers: Map.delete(state.timers, key)}
  end

  defp put_timer(state, key, mfa, timer) do
    %{state | timers: Map.put(state.timers, key, Map.put(mfa, :ref, timer))}
  end
end
