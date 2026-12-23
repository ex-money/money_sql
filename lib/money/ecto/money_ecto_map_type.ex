if Code.ensure_loaded?(Ecto.Type) do
  defmodule Money.Ecto.Map.Type do
    @moduledoc """
    Implements Ecto.Type behaviour for Money, where the underlying schema type
    is a map.

    This is the required option for databases such as MySQL that do not support
    composite types.

    In order to preserve precision, the amount is serialized as a string since the
    JSON representation of a numeric value is either an integer or a float.

    Every digit of the amount is stored, and the amount that is loaded is identical
    to the one that was dumped, whatever its number of digits. An amount whose
    exponent is outside -6176 to 6176 is refused, both when dumped and when loaded.
    `Money` calculates no amount outside -6176 to 6144.

    """

    use Ecto.ParameterizedType

    # By default Decimal parses at most 34 digits and writes at most 6179,
    # where Money's sums and products are exact. The exponent stays limited,
    # so that a stored "1E1000000000" cannot become an amount. The limit is
    # the smallest exponent of an amount that Money calculates.
    @maximum_exponent 6_176
    @parse_options [max_digits: :infinity, max_exponent: @maximum_exponent]

    defdelegate init(params), to: Money.Ecto.Composite.Type
    defdelegate cast(money), to: Money.Ecto.Composite.Type
    defdelegate cast(money, params), to: Money.Ecto.Composite.Type

    # New for ecto_sql 3.2. Defdelegate produces doc warnings so
    # we delegate in a function.
    def embed_as(term) do
      Money.Ecto.Composite.Type.embed_as(term)
    end

    def embed_as(term, params) do
      Money.Ecto.Composite.Type.embed_as(term, params)
    end

    defdelegate equal?(term1, term2), to: Money.Ecto.Composite.Type
    defdelegate equal?(term1, term2, params), to: Money.Ecto.Composite.Type

    def type(_params) do
      :map
    end

    def load(money, loader \\ nil, params \\ [])

    def load(nil, _loader, _params) do
      {:ok, nil}
    end

    def load(%{"currency_code" => currency, "amount" => amount}, loader, params) do
      load(%{"currency" => currency, "amount" => amount}, loader, params)
    end

    def load(%{"currency" => currency, "amount" => amount}, _loader, params)
        when is_binary(amount) do
      with {amount, ""} <- Decimal.parse(amount, @parse_options),
           {:ok, currency} <- Money.validate_currency(currency),
           %Money{} = money <- Money.new(currency, amount, params) do
        {:ok, money}
      else
        _ -> :error
      end
    end

    def load(%{"currency" => currency, "amount" => amount}, _loader, params)
        when is_integer(amount) do
      case Money.validate_currency(currency) do
        {:ok, currency} -> {:ok, Money.new(currency, amount, params)}
        _error -> :error
      end
    end

    def load(_, _, _) do
      :error
    end

    def dump(money, dumper \\ nil, params \\ [])

    # A money that could not be loaded again is refused: one with no
    # currency, or whose amount is not a finite decimal or has an exponent
    # beyond the limit.
    def dump(%Money{currency: currency, amount: %Decimal{coef: coef, exp: exp} = amount}, _, _)
        when not is_nil(currency) and is_integer(coef) and
               exp in -@maximum_exponent..@maximum_exponent do
      amount = Decimal.to_string(amount, :scientific, max_digits: :infinity)
      {:ok, %{"currency" => to_string(currency), "amount" => amount}}
    end

    def dump(nil, _, _) do
      {:ok, nil}
    end

    def dump(_, _, _) do
      :error
    end
  end
end
