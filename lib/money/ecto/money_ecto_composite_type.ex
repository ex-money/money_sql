if Code.ensure_loaded?(Ecto.Type) do
  defmodule Money.Ecto.Composite.Type do
    @moduledoc """
    Implements the Ecto.Type behaviour for a user-defined Postgres composite type
    called `:money_with_currency`.

    This is the preferred option for Postgres database since the serialized money
    amount is stored as a decimal number,

    """

    use Ecto.ParameterizedType

    @doc false
    @impl Ecto.ParameterizedType
    def type(_params) do
      :money_with_currency
    end

    @doc false
    def cast_type(opts \\ []) do
      Ecto.ParameterizedType.init(__MODULE__, opts)
    end

    @doc false
    @impl Ecto.ParameterizedType
    def init(opts) do
      opts
      |> Keyword.delete(:field)
      |> Keyword.delete(:schema)
      |> Keyword.delete(:default)
      |> Keyword.delete(:source)
      |> Keyword.delete(:autogenerate)
      |> Keyword.delete(:read_after_writes)
      |> Keyword.delete(:load_in_query)
      |> Keyword.delete(:redact)
      |> Keyword.delete(:skip_default_validation)
    end

    # When loading from the database

    @doc false
    @impl Ecto.ParameterizedType
    def load(tuple, loader \\ nil, params \\ [])

    def load(nil, _loader, _params) do
      {:ok, nil}
    end

    def load({currency, amount}, _loader, params) when is_binary(currency) do
      currency = String.trim_trailing(currency)

      with {:ok, currency_code} <- Money.validate_currency(currency),
           %Money{} = money <- Money.new(currency_code, amount, params) do
        {:ok, money}
      else
        _ -> :error
      end
    end

    def load(_, _, _) do
      :error
    end

    # Dumping to the database. A money is refused if it could not be
    # loaded again: one with no currency, or whose amount is not a finite
    # decimal (`:coef` is `:NaN` or `:inf` for the others).

    @doc false
    @impl Ecto.ParameterizedType
    def dump(money, dumper \\ nil, params \\ [])

    def dump(%Money{currency: currency, amount: %Decimal{coef: coef}} = money, dumper, _params)
        when not is_nil(currency) and is_integer(coef) do
      if embedded_dump?(dumper) do
        Money.Ecto.Map.Type.dump(money)
      else
        {:ok, {to_string(currency), money.amount}}
      end
    end

    def dump(nil, _, _) do
      {:ok, nil}
    end

    def dump(_, _, _) do
      :error
    end

    # Detects if we are being called on behalf the embedded dumper.
    # In this case, we want to produce a map that can be serialized
    # to JSON. See [papertrail issue](https://github.com/izelnakri/paper_trail/issues/230).

    defp embedded_dump?(nil) do
      false
    end

    defp embedded_dump?(dumper) when is_function(dumper, 2) do
      case Function.info(dumper, :name) do
        {:name, :"-embedded_dump/3-fun-0-"} ->
          Function.info(dumper, :module) == {:module, Ecto.Type}

        _other ->
          false
      end
    end

    # Casting in changesets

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

        iex> Money.Ecto.Composite.Type.cast(%{"currency" => "USD", "amount" => "100"})
        {:ok, Money.new(:USD, "100")}

    """
    def cast(money) do
      cast(money, [])
    end

    @doc """
    Casts user input into a `t:Money.t/0` struct.

    It is important to note that user input is expected
    to be in the format expected for the current locale
    (as determined by `Localize.get_locale/0`) or in the locale
    specified by the `:locale` parameter.

    This can lead to unexpected results if the locale
    and the user data are not aligned. Consider the following
    example.

    * The current locale is `:de`. This means that the
      decimal separator is defined to be `,` and the
      grouping separator is defined to be `.`

    * The user data (often, but not always, from a form) is
      `%{"currency" => "EUR", amount: "1.00"}`.

    In this case `cast/2` will return the equivalent of
    `Money.new(:EUR, "100")` *not* `Money.new(:EUR, "1.00")`.

    ### Arguments

    * `money` is a map containing the keys `currency` and`amount`
      as either strings or atoms OR a string that can be parsed
      to produce a `t:Money.t/0` struct.

    * `params` is a keyword list of option that is passed to
      `Money.new/3`.

    ### Returns

    * `{:ok, money}` or

    * `{:error, exception: module, message: message}` if the currency,
      the amount or an option is not valid, or

    * `:error` if `money` is none of the forms above.

    ### Notes

    * If either the `money` or `amount` values are
      `nil`, then `{:ok, nil}` will be returned.

    * `amount` can be a string, an integer or a
      `t:Decimal.t/0`.

    * If a string is parsed then an attempt to parse
      the string into a currency and an amount is made
      using `Money.parse/2`. Parsing is locale specific.

    ### Examples

        iex> Money.Ecto.Composite.Type.cast("100", default_currency: :USD)
        {:ok, Money.new(:USD, "100")}

        iex> Money.Ecto.Composite.Type.cast(%{"currency" => "USD", "amount" => nil}, [])
        {:ok, nil}

    """

    @impl Ecto.ParameterizedType
    def cast(nil, _params) do
      {:ok, nil}
    end

    # Any other `t:Money.t/0`, such as one with a `nil` amount, is cast as a
    # map with the same keys is, below.
    def cast(%Money{currency: currency, amount: %Decimal{coef: coef}} = money, _params)
        when not is_nil(currency) and is_integer(coef) do
      {:ok, money}
    end

    def cast(%{"currency" => _, "amount" => ""}, _params) do
      {:ok, nil}
    end

    def cast(%{"currency" => _, "amount" => nil}, _params) do
      {:ok, nil}
    end

    def cast(%{"currency" => nil, "amount" => _amount}, _params) do
      {:error, exception: Money.UnknownCurrencyError, message: "Currency must not be `nil`"}
    end

    def cast(%{"currency" => currency, "amount" => amount}, params)
        when (is_binary(currency) or is_atom(currency)) and is_integer(amount) do
      cast_result(Money.new(currency, amount, params))
    end

    def cast(%{"currency" => currency, "amount" => amount}, params)
        when (is_binary(currency) or is_atom(currency)) and is_binary(amount) do
      cast_result(Money.new(currency, amount, params))
    end

    def cast(%{"currency" => currency, "amount" => %Decimal{} = amount}, params)
        when is_binary(currency) or is_atom(currency) do
      cast_result(Money.new(currency, amount, params))
    end

    def cast(%{currency: currency, amount: amount}, params) do
      cast(%{"currency" => currency, "amount" => amount}, params)
    end

    def cast(string, params) when is_binary(string) do
      cast_result(Money.parse(string, params))
    end

    def cast(_money, _params) do
      :error
    end

    # `Money.new/3` and `Money.parse/2` return Money's own errors as
    # `{:error, {module, message}}` and Localize's, such as an invalid
    # locale or a locale whose data is not installed, as the exception
    # struct itself. Both become a changeset error naming the exception.
    defp cast_result(%Money{} = money) do
      {:ok, money}
    end

    defp cast_result({:error, {exception, message}}) do
      {:error, exception: exception, message: message}
    end

    defp cast_result({:error, %{__exception__: true} = exception}) do
      {:error, exception: exception.__struct__, message: Exception.message(exception)}
    end

    # embed_as is set to :dump because if it is set to
    # `:self` then `cast/2` will be called when loading. And
    # since casting is locale-sensitive, the results may
    # not be correct due to variations in the decimal and grouping
    # separators for different locales. This is because when casting
    # we don't know if the data is coming from user input (and therefore should
    # be locale awware) or from some JSON serialization (in which
    # case it should not be locale aware).

    @doc false
    def embed_as(term), do: embed_as(term, [])

    @doc false
    @impl Ecto.ParameterizedType
    def embed_as(_term, _params), do: :dump

    @doc """
    Compares two values of a money field and returns a boolean
    indicating if they are equal or not.

    See `Money.Ecto.Composite.Type.equal?/3`.

    ### Arguments

    * `money1` is any `t:Money.t/0`, `nil` or any other term.

    * `money2` is any `t:Money.t/0`, `nil` or any other term.

    ### Returns

    * `true` or `false`.

    ### Examples

        iex> Money.Ecto.Composite.Type.equal?(Money.new(:USD, 100), Money.new(:USD, "100.00"))
        true

        iex> Money.Ecto.Composite.Type.equal?(nil, Money.new(:USD, 100))
        false

    """
    def equal?(money1, money2) do
      equal?(money1, money2, [])
    end

    @doc """
    Compares two values of a money field and returns a boolean
    indicating if they are equal or not.

    Ecto calls this function whenever it casts or changes a field, with
    the field's current value and the new one. Either may be `nil` or,
    since `Ecto.Changeset.change/2` does not cast, something that is not
    a money, so this function accepts any term and never raises.

    ### Arguments

    * `money1` is any `t:Money.t/0`, `nil` or any other term.

    * `money2` is any `t:Money.t/0`, `nil` or any other term.

    * `params` which is ignored.

    ### Returns

    * `true` or `false`. Two monies with decimal amounts are compared
      with `Money.equal?/2`, so `100` and `100.00` in one currency are
      equal. Anything else is compared with `==/2`.

    ### Examples

        iex> Money.Ecto.Composite.Type.equal?(Money.new(:USD, 100), Money.new(:USD, "100.00"), [])
        true

        iex> Money.Ecto.Composite.Type.equal?(Money.new(:USD, 100), "junk", [])
        false

    """
    @impl Ecto.ParameterizedType
    def equal?(%Money{amount: %Decimal{}} = money1, %Money{amount: %Decimal{}} = money2, _params) do
      Money.equal?(money1, money2)
    end

    # From ex_money 6.5 `Money.equal?/2` raises for anything that is not a
    # money with a decimal amount.
    def equal?(money1, money2, _params) do
      money1 == money2
    end
  end
end
