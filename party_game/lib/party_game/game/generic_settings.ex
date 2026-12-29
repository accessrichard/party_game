defmodule PartyGame.Game.GenericSettings do

  use Ecto.Schema
  @primary_key false
  @derive {Jason.Encoder, only: [:difficulty]}
  embedded_schema do
    field(:difficulty, :string, default: "easy")
    field(:round_time, :integer, default: 45000)
  end

  def apply_settings(settings, params \\ %{}) do
    cast_changeset(settings, params)
    |> Ecto.Changeset.apply_changes()
  end

  def cast_changeset(settings, params \\ %{}) do
    settings
    |> Ecto.Changeset.cast(params, [:difficulty, :round_time])
    |> clamp_round_time()
  end

  defp clamp_round_time(changeset) do
    case Ecto.Changeset.get_change(changeset, :round_time) do
      val when is_integer(val) ->
        Ecto.Changeset.put_change(changeset, :round_time, val |> max(5) |> min(300))

      _ ->
        changeset
    end
  end

  def new(fields \\ %{}), do: __struct__(fields)
end
