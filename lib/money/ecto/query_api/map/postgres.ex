if Code.ensure_loaded?(Ecto.Query.API) do
  defmodule Money.Ecto.Query.API.Map.Postgres do
    @moduledoc false

    @behaviour Money.Ecto.Query.API

    @impl Money.Ecto.Query.API
    defmacro amount(field),
      do: quote(do: fragment(~S|(?->>'amount')::numeric|, unquote(field)))

    @impl Money.Ecto.Query.API
    defmacro currency_code(field),
      do: quote(do: fragment(~S|?->>'currency'|, unquote(field)))

    @impl Money.Ecto.Query.API
    defmacro sum(field, cast? \\ true)

    # The amount is returned as a string, as it is stored: a JSON number
    # with a fraction is decoded as a float, which loses digits.
    @sum_fragment """
    CASE COUNT(DISTINCT(?->>'currency'))
    WHEN 1 THEN JSON_BUILD_OBJECT('currency', MAX(?->>'currency'), 'amount', SUM((?->>'amount')::numeric)::text)
    ELSE NULL
    END
    """
    @impl Money.Ecto.Query.API
    defmacro sum(field, false) do
      quote do: fragment(unquote(@sum_fragment), unquote(field), unquote(field), unquote(field))
    end

    @impl Money.Ecto.Query.API
    defmacro sum(field, true),
      do: quote(do: type(sum(unquote(field), false), unquote(field)))

    @avg_fragment """
    CASE COUNT(DISTINCT(?->>'currency'))
    WHEN 1 THEN JSON_BUILD_OBJECT('currency', MAX(?->>'currency'), 'amount', AVG((?->>'amount')::numeric)::text)
    ELSE NULL
    END
    """
    @impl Money.Ecto.Query.API
    defmacro avg(field) do
      quote do: fragment(unquote(@avg_fragment), unquote(field), unquote(field), unquote(field))
    end

    @impl Money.Ecto.Query.API
    def cast_decimal(%Decimal{} = decimal) do
      decimal
    end
  end
end
