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

    @doc false
    @impl Ecto.ParameterizedType
    defdelegate init(params), to: Money.Ecto.Composite.Type

    @doc """
    Casts user input into a `t:Money.t/0` struct.

    See `Money.Ecto.Composite.Type.cast/2`.

    ### Arguments

    * `money` is a `t:Money.t/0`, a map with the keys `currency` and
      `amount`, a string or `nil`.

    ### Returns

    * `{:ok, money}`, `{:error, exception: module, message: message}` or
      `:error`.

    ### Example

        iex> Money.Ecto.Map.Type.cast(%{"currency" => "USD", "amount" => "100"})
        {:ok, Money.new(:USD, "100")}

    """
    defdelegate cast(money), to: Money.Ecto.Composite.Type

    @doc """
    Casts user input into a `t:Money.t/0` struct.

    See `Money.Ecto.Composite.Type.cast/2`.

    ### Arguments

    * `money` is a `t:Money.t/0`, a map with the keys `currency` and
      `amount`, a string or `nil`.

    * `params` is a keyword list of options that is passed to
      `Money.new/3` or `Money.parse/2`.

    ### Returns

    * `{:ok, money}`, `{:error, exception: module, message: message}` or
      `:error`.

    ### Example

        iex> Money.Ecto.Map.Type.cast("100", default_currency: :USD)
        {:ok, Money.new(:USD, "100")}

    """
    @impl Ecto.ParameterizedType
    defdelegate cast(money, params), to: Money.Ecto.Composite.Type

    # New for ecto_sql 3.2. Defdelegate produces doc warnings so
    # we delegate in a function.
    @doc false
    def embed_as(term) do
      Money.Ecto.Composite.Type.embed_as(term)
    end

    @doc false
    @impl Ecto.ParameterizedType
    def embed_as(term, params) do
      Money.Ecto.Composite.Type.embed_as(term, params)
    end

    @doc """
    Compares two values of a money field and returns a boolean
    indicating if they are equal or not.

    See `Money.Ecto.Composite.Type.equal?/3`.

    ### Arguments

    * `money1` is any `t:Money.t/0`, `nil` or any other term.

    * `money2` is any `t:Money.t/0`, `nil` or any other term.

    ### Returns

    * `true` or `false`.

    ### Example

        iex> Money.Ecto.Map.Type.equal?(Money.new(:USD, 100), Money.new(:USD, "100.00"))
        true

    """
    defdelegate equal?(money1, money2), to: Money.Ecto.Composite.Type

    @doc """
    Compares two values of a money field and returns a boolean
    indicating if they are equal or not.

    See `Money.Ecto.Composite.Type.equal?/3`.

    ### Arguments

    * `money1` is any `t:Money.t/0`, `nil` or any other term.

    * `money2` is any `t:Money.t/0`, `nil` or any other term.

    * `params` which is ignored.

    ### Returns

    * `true` or `false`.

    ### Example

        iex> Money.Ecto.Map.Type.equal?(Money.new(:USD, 100), nil, [])
        false

    """
    @impl Ecto.ParameterizedType
    defdelegate equal?(money1, money2, params), to: Money.Ecto.Composite.Type

    @doc false
    @impl Ecto.ParameterizedType
    def type(_params) do
      :map
    end

    @doc false
    @impl Ecto.ParameterizedType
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

    @doc false
    @impl Ecto.ParameterizedType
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
