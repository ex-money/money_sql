defmodule Money.Ecto.Map.TypeTest do
  use Money.SQL.RepoCase, async: true

  doctest Money.Ecto.Map.Type

  alias Money.Ecto.Composite.Type, as: Composite
  alias Money.Ecto.Map.Type, as: MapType

  # Decimal refuses to parse more than 34 digits, or an exponent beyond
  # 6144, and to write more than 6179 digits, unless it is told otherwise.
  # Money sums and multiplies exactly, and refuses a result whose exponent
  # is outside -6176 to 6144. An amount on either side of each limit must
  # be stored and read as the amount it is.
  @digit_counts [1, 2, 16, 17, 28, 29, 33, 34, 35, 36, 68, 100, 6_143, 6_144, 6_145] ++
                  [6_178, 6_179, 6_180, 12_289, 20_000]

  @exponents [-6_176, -6_175, -6_145, -6_144, -6_143, -35, -34, -33, -7, -6, -2, -1, 0] ++
               [1, 2, 33, 34, 35, 6_143, 6_144]

  # The largest exponent, of either sign, that the type stores.
  @maximum_exponent 6_176

  describe "an amount at the limits of decimal precision" do
    test "round trips with any number of digits, exponent and sign" do
      for digits <- @digit_counts, exponent <- @exponents, sign <- [1, -1] do
        assert_round_trip(Decimal.new(sign, nines(digits), exponent))
      end
    end

    test "round trips when its digits end in zeros" do
      for zeros <- [1, 2, 33, 34, 35, 6_144, 6_179, 6_180], exponent <- [-6_176, -35, -2, 0, 2] do
        assert_round_trip(Decimal.new(1, 10 ** zeros, exponent))
      end
    end

    test "round trips when it is zero, keeping the sign and exponent" do
      for exponent <- @exponents, sign <- [1, -1] do
        assert_round_trip(Decimal.new(sign, 0, exponent))
      end
    end

    test "every digit is written" do
      money = Money.new(:USD, Decimal.new(1, nines(40), -2))
      assert {:ok, %{"amount" => amount}} = MapType.dump(money)
      assert amount == String.duplicate("9", 38) <> ".99"
    end

    test "is not affected by the caller's decimal context" do
      Decimal.Context.with(%Decimal.Context{precision: 3}, fn ->
        assert_round_trip(Decimal.new(1, nines(36), -32))
      end)
    end
  end

  describe "an amount Money calculates" do
    test "round trips when a sum, difference or product has more than 34 digits" do
      third = Money.div!(Money.new(:USD, 100), 3)
      thousand = Money.new(:USD, 1000)

      for money <- [
            Money.add!(thousand, third),
            Money.sub!(third, thousand),
            Money.mult!(third, third.amount),
            Money.sum!([thousand, third, third])
          ] do
        assert digits(money.amount) > 34
        assert_round_trip(money.amount)
      end
    end

    test "round trips when it is as wide as Money allows" do
      largest = Money.new(:USD, Decimal.new(1, 1, 6_144))
      smallest = Money.new(:USD, Decimal.new(1, 1, -6_176))
      sum = Money.add!(largest, smallest)

      assert digits(sum.amount) == 6_144 + 6_176 + 1
      assert_round_trip(sum.amount)
    end
  end

  # What the type writes it can read: an exponent it could not read is
  # refused before it is stored.
  describe "an exponent beyond the limit" do
    test "round trips at the limit and is refused beyond it, whatever the digits" do
      for digits <- [1, 2, 34, 35, 6_180], sign <- [1, -1] do
        coefficient = nines(digits)

        assert_round_trip(Decimal.new(sign, coefficient, @maximum_exponent))
        assert_round_trip(Decimal.new(sign, coefficient, -@maximum_exponent))

        for exponent <- [@maximum_exponent + 1, -@maximum_exponent - 1, 1_000_000_000] do
          money = %Money{currency: :USD, amount: Decimal.new(sign, coefficient, exponent)}
          assert MapType.dump(money) == :error
        end
      end
    end

    test "is not loaded" do
      for amount <- ["1E+6177", "1E-6177", "1E1000000000", "-1E-1000000000"] do
        assert load(amount) == :error
      end
    end
  end

  describe "load/3 of a stored amount" do
    test "reads each form a number can take" do
      for {stored, expected} <- [
            {"100", Decimal.new(100)},
            {"+100", Decimal.new(100)},
            {"-0.5", Decimal.new("-0.5")},
            {".5", Decimal.new("0.5")},
            {"1e2", Decimal.new("1E+2")},
            {100, Decimal.new(100)},
            {-(10 ** 40), Decimal.new(-1, 10 ** 40, 0)}
          ] do
        assert load(stored) == {:ok, %Money{currency: :USD, amount: expected}}
      end
    end

    test "refuses what is not a finite number" do
      for amount <- ["", " ", "nil", "1x", "1 ", "1,000", "NaN", "Infinity", "-Inf", nil, 1.5] do
        assert load(amount) == :error
      end
    end

    test "refuses a missing key, a nil currency and a value that is not a map" do
      for value <- [%{}, %{"amount" => "1"}, %{"currency" => "USD"}, "nil", 1, []] do
        assert MapType.load(value) == :error
      end

      assert MapType.load(%{"currency" => nil, "amount" => "1"}) == :error
      assert MapType.load(%{"currency" => nil, "amount" => 1}) == :error
    end

    test "applies the field's options to a string and an integer amount" do
      for amount <- ["100", 100] do
        value = %{"currency" => "USD", "amount" => amount}
        assert {:ok, money} = MapType.load(value, nil, fractional_digits: 4)
        assert money.format_options == [fractional_digits: 4]
      end
    end
  end

  describe "cast/2 of an amount at the limits" do
    test "keeps every digit of a decimal, a string and a dumped money" do
      for digits <- [34, 35, 100] do
        amount = Decimal.new(1, nines(digits), -2)
        money = Money.new(:USD, amount)
        {:ok, dumped} = MapType.dump(money)

        assert MapType.cast(money) == {:ok, money}
        assert MapType.cast(%{"currency" => "USD", "amount" => amount}) == {:ok, money}
        assert MapType.cast(dumped) == {:ok, money}
        assert MapType.cast("USD " <> dumped["amount"]) == {:ok, money}
      end
    end

    test "is a changeset error for a number too large to accept from a user" do
      for amount <- [String.duplicate("9", 100_000), "1E1000000000", "1E-1000000000"] do
        value = %{"currency" => "USD", "amount" => amount}
        assert {:error, exception: _, message: _} = MapType.cast(value)
      end
    end
  end

  describe "a money in the database" do
    test "is read as it was written, in a column and in an embed" do
      for digits <- [1, 34, 35, 36, 6_179, 6_180], exponent <- [-6_176, -32, 0, 6_144] do
        money = Money.new(:USD, Decimal.new(1, nines(digits), exponent))
        customer = %Organization.Customer{name: "A", revenue: money}

        assert %{revenue: ^money, customers: [%{revenue: ^money}]} =
                 store(%Organization{revenue: money, customers: [customer]})
      end
    end

    test "is read when it is nil, in a column and in an embed" do
      customer = %Organization.Customer{name: nil, revenue: nil}

      assert %{revenue: nil, customers: [%{name: nil, revenue: nil}]} =
               store(%Organization{revenue: nil, customers: [customer]})

      assert %{rows: [["null", "null"]]} =
               Repo.query!(
                 "SELECT (customers[1] -> 'revenue')::text, (customers[1] -> 'name')::text " <>
                   "FROM organizations"
               )
    end

    test "is changed and cleared in an embed by a changeset" do
      long = Decimal.new(1, nines(36), -32)
      params = %{customers: [%{name: "A", revenue: Money.new(:USD, long)}]}
      changeset = Organization.changeset(%Organization{}, params)
      assert [%{revenue: %Money{amount: ^long}}] = store(changeset).customers

      cleared = %{customers: [%{name: "A", revenue: nil}]}
      assert [%{revenue: nil}] = store(Organization.changeset(%Organization{}, cleared)).customers
    end
  end

  # Versions 2.1.0 to 2.3.0 of `Money.SQL.JSON` encoded `nil` as the string
  # "nil". These run the statements its documentation gives to repair that,
  # on a table that takes the place of the real one for this transaction.
  describe "data stored with the string nil" do
    @customers [
      ~s({"name": "say \\"revenue\\": \\"nil\\"", "revenue": "nil"}),
      ~s({"name": "nil", "revenue": {"amount": "1", "currency": "USD"}})
    ]

    test "is repaired in a jsonb column by the documented statement" do
      [statement, _array] = documented_statements()
      list = "[" <> Enum.join(@customers, ",") <> "]"

      rows = [hd(@customers), list, List.last(@customers), nil]
      assert [one, [first, second], last, nil] = repair("jsonb", rows, statement)

      assert one == %{"name" => ~s(say "revenue": "nil"), "revenue" => nil}
      assert first == one
      assert second == last
      assert MapType.load(one["revenue"]) == {:ok, nil}
      assert MapType.load(last["revenue"]) == {:ok, Money.new(:USD, 1)}
    end

    test "is repaired in an array column by the documented statement" do
      [_jsonb, statement] = documented_statements()
      whole = List.last(@customers)

      assert [[first, second], [unchanged], [], nil] =
               repair("jsonb[]", [@customers, [whole], [], nil], statement)

      assert first["revenue"] == nil
      assert second == unchanged
      assert MapType.load(second["revenue"]) == {:ok, Money.new(:USD, 1)}
    end
  end

  # An embed written with `Money.Ecto.Composite.Type` is dumped as a map.
  test "the composite type writes the same map for an embed" do
    money = Money.new(:USD, Decimal.new(1, nines(6_180), -32))
    type = Ecto.ParameterizedType.init(Composite, [])

    assert Ecto.Type.embedded_dump(type, money, :json) == MapType.dump(money)
  end

  defp assert_round_trip(amount) do
    money = %Money{currency: :USD, amount: amount}
    assert {:ok, dumped} = MapType.dump(money)

    stored =
      dumped
      |> Money.SQL.JSON.encode_to_iodata!()
      |> Money.SQL.JSON.decode!()

    assert MapType.load(stored) == {:ok, money}
  end

  defp store(organization) do
    Repo.delete_all(Organization)
    Repo.insert!(organization)
    Repo.one(Organization)
  end

  defp documented_statements do
    {:docs_v1, _, _, _, %{"en" => documentation}, _, _} = Code.fetch_docs(Money.SQL.JSON)

    ~r/UPDATE organizations.+?;/s
    |> Regex.scan(documentation)
    |> List.flatten()
  end

  defp repair(type, rows, statement) do
    Repo.query!("CREATE TEMP TABLE organizations (id serial, customers #{type}) ON COMMIT DROP")

    for row <- rows do
      Repo.query!("INSERT INTO organizations (customers) VALUES (#{literal(row, type)})")
    end

    Repo.query!(statement)

    %{rows: repaired} = Repo.query!("SELECT customers FROM organizations ORDER BY id")
    Enum.map(repaired, &hd/1)
  end

  defp literal(nil, _type) do
    "NULL"
  end

  defp literal(rows, type) when is_list(rows) do
    "ARRAY[#{Enum.map_join(rows, ", ", &literal(&1, "jsonb"))}]::#{type}"
  end

  defp literal(row, type) do
    "'#{row}'::#{type}"
  end

  defp load(amount) do
    MapType.load(%{"currency" => "USD", "amount" => amount})
  end

  defp nines(digits) do
    10 ** digits - 1
  end

  defp digits(%Decimal{coef: coefficient}) do
    coefficient
    |> Integer.digits()
    |> length()
  end
end
