if Code.ensure_loaded?(Ecto.Query.API) do
  defmodule Money.Ecto.Query.API.Map.MySQL do
    @moduledoc false

    # `DECIMAL(65, 30)` is the widest type MySQL has with as many decimal
    # places: 35 digits before the point and 30 after it. MySQL rounds an
    # amount with more decimal places, and replaces one with more digits
    # before the point with the largest number that fits.
    #
    # `->>` is not used because it accepts only the name of a column.

    @behaviour Money.Ecto.Query.API

    @scale 30
    @integer_digits 35

    @amount "CAST(JSON_UNQUOTE(JSON_EXTRACT(?, '$.amount')) AS DECIMAL(65, 30))"
    @currency "JSON_UNQUOTE(JSON_EXTRACT(?, '$.currency'))"

    # The amount is returned as a string, as it is stored: a JSON number
    # with a fraction is decoded as a float, which loses digits. It always
    # has 30 decimal places, so the zeros that end it are removed.
    @sum_fragment """
    CASE COUNT(DISTINCT #{@currency})
    WHEN 1 THEN JSON_OBJECT('currency', MAX(#{@currency}), 'amount',
      TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM CAST(SUM(#{@amount}) AS CHAR))))
    ELSE NULL
    END
    """

    @avg_fragment """
    CASE COUNT(DISTINCT #{@currency})
    WHEN 1 THEN JSON_OBJECT('currency', MAX(#{@currency}), 'amount',
      TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM CAST(AVG(#{@amount}) AS CHAR))))
    ELSE NULL
    END
    """

    @impl Money.Ecto.Query.API
    defmacro amount(field) do
      quote do: fragment(unquote(@amount), unquote(field))
    end

    @impl Money.Ecto.Query.API
    defmacro currency_code(field) do
      quote do: fragment(unquote(@currency), unquote(field))
    end

    @impl Money.Ecto.Query.API
    defmacro sum(field, cast? \\ true)

    defmacro sum(field, false) do
      quote do: fragment(unquote(@sum_fragment), unquote(field), unquote(field), unquote(field))
    end

    defmacro sum(field, true) do
      quote do: type(sum(unquote(field), false), unquote(field))
    end

    @impl Money.Ecto.Query.API
    defmacro avg(field) do
      quote do: fragment(unquote(@avg_fragment), unquote(field), unquote(field), unquote(field))
    end

    # The amount is compared with one that MySQL has rounded, so it is
    # rounded in the same way. One that is too large becomes a number
    # above any that `amount/1` returns, which matches no amount.
    #
    # The arithmetic is on integers because `Decimal.round/3` and
    # `Decimal.abs/1` apply the decimal context, which has fewer digits.
    @impl Money.Ecto.Query.API
    def cast_decimal(%Decimal{coef: 0}) do
      Decimal.new(0)
    end

    def cast_decimal(%Decimal{coef: coefficient, exp: exponent} = decimal)
        when is_integer(coefficient) and exponent < -@scale do
      divisor = Integer.pow(10, -@scale - exponent)
      rounded = div(coefficient + div(divisor, 2), divisor)
      cast_decimal(%{decimal | coef: rounded, exp: -@scale})
    end

    def cast_decimal(%Decimal{coef: coefficient, exp: exponent} = decimal)
        when is_integer(coefficient) do
      if exponent < @integer_digits and
           coefficient < Integer.pow(10, @integer_digits - exponent) do
        decimal
      else
        Decimal.new(1, 1, @integer_digits)
      end
    end

    def cast_decimal(%Decimal{} = decimal) do
      decimal
    end
  end
end
