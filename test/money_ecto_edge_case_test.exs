defmodule Money.Ecto.EdgeCaseTest do
  use ExUnit.Case, async: true

  doctest Money.Ecto.Composite.Type

  alias Money.Ecto.Composite.Type, as: Composite
  alias Money.Ecto.Map.Type, as: Map

  @params []

  describe "composite type load" do
    test "trims the padding of a char(3) currency column" do
      assert {:ok, money} = Composite.load({"USD ", Decimal.new(100)}, nil, [])
      assert money.currency == :USD
    end

    test "refuses an unknown currency" do
      assert Composite.load({"AAA", Decimal.new(100)}, nil, []) == :error
    end

    test "loads nil and refuses a non-tuple" do
      assert Composite.load(nil, nil, []) == {:ok, nil}
      assert Composite.load("USD 100", nil, []) == :error
    end

    # A composite value can hold NULL in either column.
    test "refuses a tuple whose currency or amount is nil or not valid" do
      assert Composite.load({nil, Decimal.new(100)}, nil, []) == :error
      assert Composite.load({nil, nil}, nil, []) == :error
      assert Composite.load({"USD", nil}, nil, []) == :error
      assert Composite.load({840, Decimal.new(100)}, nil, []) == :error
    end
  end

  describe "composite type dump" do
    test "dumps to a currency and amount tuple" do
      assert {:ok, {"USD", amount}} = Composite.dump(Money.new(:USD, 100), nil, [])
      assert Decimal.equal?(amount, Decimal.new(100))
    end

    test "dumps nil and refuses a non-money" do
      assert Composite.dump(nil, nil, []) == {:ok, nil}
      assert Composite.dump("not money", nil, []) == :error
    end
  end

  describe "composite type cast" do
    test "a nil currency is reported as unknown" do
      assert {:error, exception: Money.UnknownCurrencyError, message: _} =
               Composite.cast(%{"currency" => nil, "amount" => 100}, @params)
    end

    test "an empty or nil amount casts to nil" do
      assert Composite.cast(%{"currency" => "USD", "amount" => ""}, @params) == {:ok, nil}
      assert Composite.cast(%{"currency" => "USD", "amount" => nil}, @params) == {:ok, nil}
    end

    test "a decimal amount casts" do
      assert {:ok, money} =
               Composite.cast(%{"currency" => "USD", "amount" => Decimal.new(5)}, @params)

      assert Decimal.equal?(money.amount, Decimal.new(5))
    end

    test "an atom-keyed map casts" do
      assert {:ok, money} = Composite.cast(%{currency: :USD, amount: 100}, @params)
      assert money.currency == :USD
    end

    test "a string is parsed" do
      assert {:ok, money} = Composite.cast("USD 100", @params)
      assert money.currency == :USD
    end

    test "an unparseable string is an error" do
      assert {:error, _} = Composite.cast("not money at all", @params)
    end

    test "casts nil and refuses an unsupported term" do
      assert Composite.cast(nil, @params) == {:ok, nil}
      assert Composite.cast(42, @params) == :error
    end

    # Money returns Localize's errors as the exception struct, not as a
    # `{module, message}` tuple: an invalid locale, or a locale whose data
    # is not installed. Each is a changeset error, never a crash.
    test "an error Money returns as an exception struct is a changeset error" do
      params = [locale: "zz-ZZZZ"]

      assert {:error, exception: Localize.InvalidLocaleError, message: message} =
               Composite.cast(%{"currency" => "USD", "amount" => "100"}, params)

      assert is_binary(message)

      assert {:error, exception: Localize.InvalidLocaleError, message: _} =
               Composite.cast("USD 100", params)
    end
  end

  describe "composite type equality and embedding" do
    test "equal amounts compare equal" do
      assert Composite.equal?(Money.new(:USD, 100), Money.new(:USD, 100))
      refute Composite.equal?(Money.new(:USD, 100), Money.new(:USD, 200))
    end

    test "embeds the dumped form" do
      assert Composite.embed_as(:json) == :dump
      assert Composite.embed_as(:json, @params) == :dump
    end
  end

  describe "map type" do
    test "loads the legacy currency_code key" do
      assert {:ok, money} = Map.load(%{"currency_code" => "USD", "amount" => "100"}, nil, [])
      assert money.currency == :USD
    end

    test "loads an integer amount" do
      assert {:ok, money} = Map.load(%{"currency" => "USD", "amount" => 100}, nil, [])
      assert Decimal.equal?(money.amount, Decimal.new(100))
    end

    test "refuses an unknown currency and a non-map" do
      assert Map.load(%{"currency" => "AAA", "amount" => "100"}, nil, []) == :error
      assert Map.load("USD", nil, []) == :error
    end

    test "dumps the amount as a string to preserve precision" do
      assert {:ok, %{"currency" => "USD", "amount" => "100"}} =
               Map.dump(Money.new(:USD, 100), nil, [])
    end

    test "loads and dumps nil, refuses a non-money" do
      assert Map.load(nil, nil, []) == {:ok, nil}
      assert Map.dump(nil, nil, []) == {:ok, nil}
      assert Map.dump("not money", nil, []) == :error
    end

    test "delegates equality and embedding to the composite type" do
      assert Map.equal?(Money.new(:USD, 100), Money.new(:USD, 100))
      assert Map.embed_as(:json) == :dump
    end

    test "loads an amount that has more digits than Decimal.parse/1 accepts" do
      money = Money.add!(Money.new(:USD, 1000), Money.div!(Money.new(:USD, 100), 3))
      assert {:ok, dumped} = Map.dump(money)
      assert Map.load(dumped) == {:ok, money}
    end
  end

  # A money that would dump but not load leaves a row that cannot be read.
  for type <- [Composite, Map] do
    describe "#{inspect(type)} dump and cast of a malformed money" do
      @type_module type

      test "dump refuses a money that could not be loaded" do
        for amount <- [nil, 5, 1.5, "7", Decimal.new("NaN"), Decimal.new("-Infinity")] do
          assert @type_module.dump(%Money{currency: :USD, amount: amount}, nil, @params) == :error
        end

        money = %Money{currency: nil, amount: Decimal.new(1)}
        assert @type_module.dump(money, nil, @params) == :error
      end

      test "a dumped money loads as the same money" do
        for amount <- ["0", "-1.50", "100.00", "1E+40", "1E-40"] do
          money = Money.new(:USD, Decimal.new(amount))
          assert {:ok, dumped} = @type_module.dump(money, nil, @params)
          assert @type_module.load(dumped, nil, @params) == {:ok, money}
        end
      end

      test "cast treats a malformed money as a map with the same keys" do
        cast = &@type_module.cast(%Money{currency: &1, amount: &2}, @params)

        assert cast.(:USD, nil) == {:ok, nil}
        assert cast.(:USD, 5) == {:ok, Money.new(:USD, 5)}
        assert cast.(:USD, 1.5) == :error
        assert {:error, exception: _, message: _} = cast.(:USD, Decimal.new("NaN"))
        assert {:error, exception: _, message: _} = cast.(:USD, Decimal.new("Infinity"))

        assert {:error, exception: Money.UnknownCurrencyError, message: _} =
                 cast.(nil, Decimal.new(1))
      end
    end
  end

  # Ecto calls `equal?/3` with a field's current and new values, and neither
  # need be a money. `Money.equal?/2` raises for such a value from ex_money 6.5.
  for type <- [Composite, Map] do
    describe "#{inspect(type)} equality" do
      @type_module type

      test "nil is equal only to nil" do
        money = Money.new(:USD, 100)

        for arguments <- [[nil, nil], [nil, nil, @params]] do
          assert apply(@type_module, :equal?, arguments)
        end

        for arguments <- [
              [nil, money],
              [money, nil],
              [nil, money, @params],
              [money, nil, @params]
            ] do
          refute apply(@type_module, :equal?, arguments)
        end
      end

      test "a value that is not a money is equal only to itself" do
        money = Money.new(:USD, 100)

        for value <- [
              "junk",
              100,
              Decimal.new(100),
              %{"currency" => "USD", "amount" => "100"},
              []
            ] do
          assert @type_module.equal?(value, value, @params)
          refute @type_module.equal?(value, money, @params)
          refute @type_module.equal?(money, value, @params)
          refute @type_module.equal?(value, nil, @params)
          refute @type_module.equal?(nil, value, @params)
        end
      end

      test "a money with a nil amount is equal only to itself" do
        money = %Money{currency: :USD, amount: nil}

        assert @type_module.equal?(money, money, @params)
        refute @type_module.equal?(money, %Money{currency: :AUD, amount: nil}, @params)
        refute @type_module.equal?(money, Money.new(:USD, 0), @params)
        refute @type_module.equal?(Money.new(:USD, 0), money, @params)
        refute @type_module.equal?(money, nil, @params)
      end

      test "monies in different currencies are not equal" do
        refute @type_module.equal?(Money.new(:USD, 100), Money.new(:AUD, 100), @params)
      end

      test "casts whatever the field's current value is" do
        types = %{price: Ecto.ParameterizedType.init(@type_module, [])}
        money = Money.new(:USD, 100)

        for current <- [nil, "junk", Money.new(:USD, 1), %Money{currency: :USD, amount: nil}] do
          changeset = Ecto.Changeset.cast({%{price: current}, types}, %{price: money}, [:price])
          assert changeset.changes == %{price: money}
        end

        for current <- ["junk", money, %Money{currency: :USD, amount: nil}] do
          changeset = Ecto.Changeset.cast({%{price: current}, types}, %{price: nil}, [:price])
          assert changeset.changes == %{price: nil}
        end

        for {current, new} <- [{nil, nil}, {money, Money.new(:USD, "100.00")}] do
          changeset = Ecto.Changeset.cast({%{price: current}, types}, %{price: new}, [:price])
          assert changeset.changes == %{}
        end
      end

      test "changes a field to a value that is not a money" do
        types = %{price: Ecto.ParameterizedType.init(@type_module, [])}
        money = Money.new(:USD, 100)

        for new <- ["junk", nil, %Money{currency: :USD, amount: nil}] do
          changeset = Ecto.Changeset.change({%{price: money}, types}, price: new)
          assert changeset.changes == %{price: new}
        end
      end

      test "compares arrays that hold nil" do
        type = {:array, Ecto.ParameterizedType.init(@type_module, [])}
        money = Money.new(:USD, 100)

        assert Ecto.Type.equal?(type, [nil, money], [nil, Money.new(:USD, "100.00")])
        refute Ecto.Type.equal?(type, [nil, money], [money, nil])
        refute Ecto.Type.equal?(type, [money], [nil])
        refute Ecto.Type.equal?(type, nil, [money])

        changeset =
          Ecto.Changeset.cast({%{prices: [nil]}, %{prices: type}}, %{prices: [money]}, [:prices])

        assert changeset.changes == %{prices: [money]}
      end
    end
  end

  describe "query adapters cast_decimal/1" do
    alias Money.Ecto.Query.API.Map.{MySQL, Postgres}

    test "the map adapters keep a decimal" do
      for amount <- ["1.50", "-1.50", "100", "1E+3", "1E+34", "1E-30"] do
        amount = Decimal.new(amount)
        assert Postgres.cast_decimal(amount) == amount
        assert MySQL.cast_decimal(amount) == amount
      end
    end

    test "the MySQL one rounds to 30 decimal places, half away from zero" do
      for sign <- [1, -1] do
        assert MySQL.cast_decimal(Decimal.new(sign, 14, -31)) == Decimal.new(sign, 1, -30)
        assert MySQL.cast_decimal(Decimal.new(sign, 15, -31)) == Decimal.new(sign, 2, -30)
        assert MySQL.cast_decimal(Decimal.new(sign, 4, -31)) == Decimal.new(0)
        assert MySQL.cast_decimal(Decimal.new(sign, 1, -6_176)) == Decimal.new(0)
      end
    end

    test "the MySQL one gives 1E+35 for what does not fit in 35 digits" do
      too_large = Decimal.new(1, 1, 35)
      largest = Decimal.new(1, 10 ** 65 - 1, -30)
      assert MySQL.cast_decimal(largest) == largest

      # Rounding this one up takes it over the limit.
      assert MySQL.cast_decimal(Decimal.new(1, 10 ** 66 - 1, -31)) == too_large

      for exponent <- [35, 36, 6_144], sign <- [1, -1] do
        assert MySQL.cast_decimal(Decimal.new(sign, 1, exponent)) == too_large
      end

      assert MySQL.cast_decimal(Decimal.new(1, 0, 6_144)) == Decimal.new(0)
    end

    test "the MySQL one leaves an amount that is not a number for the database" do
      for amount <- ["NaN", "Infinity", "-Infinity"] do
        assert MySQL.cast_decimal(Decimal.new(amount)) == Decimal.new(amount)
      end
    end
  end
end
