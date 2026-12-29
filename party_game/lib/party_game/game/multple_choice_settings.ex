defmodule PartyGame.Game.MultipleChoiceSettings do

  use Ecto.Schema
  @primary_key false
  @derive {Jason.Encoder, only: [:question_time, :next_question_time, :wrong_answer_timeout, :rounds, :prompt_game_start]}
  embedded_schema do
    field(:question_time, :integer, default: 10)
    field(:next_question_time, :integer, default: 1)
    field(:wrong_answer_timeout, :integer, default: 1)
    field(:rounds, :integer, default: 10)
    field(:prompt_game_start, :boolean, default: true)
  end

  def apply_settings(settings, params \\ %{}) do
    settings
    |> Ecto.Changeset.cast(params, [:question_time, :next_question_time, :wrong_answer_timeout, :rounds, :prompt_game_start])
    |> clamp_field(:question_time, 5, 120)
    |> clamp_field(:next_question_time, 1, 30)
    |> clamp_field(:wrong_answer_timeout, 1, 30)
    |> clamp_field(:rounds, 1, 50)
    |> Ecto.Changeset.apply_changes()
  end

  defp clamp_field(changeset, field, min_val, max_val) do
    case Ecto.Changeset.get_change(changeset, field) do
      val when is_integer(val) ->
        Ecto.Changeset.put_change(changeset, field, val |> max(min_val) |> min(max_val))

      _ ->
        changeset
    end
  end

  def new(fields \\ %{}), do: __struct__(fields)
end
