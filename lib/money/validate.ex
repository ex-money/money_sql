defmodule Money.Validate do
  @moduledoc """
  Implements Ecto validations for the `t:Money.t/0` type based upon the
  `Money.Ecto.Composite.Type` type.

  """

  @money_validators %{
    less_than: "must be less than %{money}",
    greater_than: "must be greater than %{money}",
    less_than_or_equal_to: "must be less than or equal to %{money}",
    greater_than_or_equal_to: "must be greater than or equal to %{money}",
    equal_to: "must be equal to %{money}",
    not_equal_to: "must be not equal to %{money}"
  }

  @doc """
  Validates the properties of a `t:Money.t/0`.

  This function, including its options, is designed to
  mirror the function `Ecto.Changeset.validate_number/3`.

  ### Arguments

  * `changeset` is any `t:Ecto.Changeset.t/0`.

  * `field` is the name of a money field in the changeset.

  * `opts` is a keyword list of options.

  ### Options

  * `:less_than` is the money the value must be less than.

  * `:greater_than` is the money the value must be greater than.

  * `:less_than_or_equal_to` is the money the value must not exceed.

  * `:greater_than_or_equal_to` is the money the value must not be below.

  * `:equal_to` is the money the value must equal.

  * `:not_equal_to` is the money the value must not equal.

  * `:message` is the message on failure. The default describes the
    comparison, such as `"must be less than %{money}"`.

  ### Returns

  * The changeset, with an error added for `field` if the value fails a
    comparison or its currency differs from the option's.

  * Raises `ArgumentError` if the value or an option's value is not a
    `t:Money.t/0`, or if an option is not known.

  ### Examples

      validate_money(changeset, :value, less_than: Money.new(:USD, 200))
      validate_money(changeset, :value, greater_than_or_equal_to: Money.new(:USD, 50))

  """
  @spec validate_money(Ecto.Changeset.t(), atom, Keyword.t()) :: Ecto.Changeset.t()
  def validate_money(changeset, field, opts) do
    Ecto.Changeset.validate_change(changeset, field, {:money, opts}, fn field, value ->
      {message, opts} = Keyword.pop(opts, :message)
      Enum.find_value(opts, [], &apply_money_validator(&1, field, value, message))
    end)
  end

  defp apply_money_validator({spec_key, target_value}, field, value, message) do
    case Map.fetch(@money_validators, spec_key) do
      {:ok, default_message} ->
        validate_money(field, value, message || default_message, spec_key, target_value)

      :error ->
        raise ArgumentError, """
        unknown option #{inspect(spec_key)} given to validate_money/3
        The supported options are:
        #{inspect(Map.keys(@money_validators))}
        """
    end
  end

  defp validate_money(field, %Money{} = value, message, spec_key, %Money{} = target_value) do
    result = Money.compare(value, target_value)

    case money_compare(result, spec_key) do
      true ->
        nil

      false ->
        [{field, {message, validation: :money, kind: spec_key, money: target_value}}]

      {:error, {_exception, reason}} ->
        [{field, {reason, validation: :money, kind: spec_key, money: target_value}}]
    end
  end

  defp validate_money(_field, value, _message, _spec_key, %Money{} = _target_value) do
    raise ArgumentError, "expected value to be of type Money, got: #{inspect(value)}"
  end

  defp validate_money(_field, %Money{} = _value, _message, _spec_key, target_value) do
    raise ArgumentError,
          "expected target_value to be of type Money, got: #{inspect(target_value)}"
  end

  defp validate_money(_field, value, _message, _spec_key, target_value) do
    raise ArgumentError,
          "expected value and target_value to be of type Money, " <>
            "got value: #{inspect(value)} and target_value: #{inspect(target_value)}"
  end

  defp money_compare(:lt, spec), do: spec in [:less_than, :less_than_or_equal_to, :not_equal_to]

  defp money_compare(:gt, spec),
    do: spec in [:greater_than, :greater_than_or_equal_to, :not_equal_to]

  defp money_compare(:eq, spec),
    do: spec in [:equal_to, :less_than_or_equal_to, :greater_than_or_equal_to]

  defp money_compare(other, _spec), do: other
end
