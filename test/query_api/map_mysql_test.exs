defmodule Money.Query.API.Map.MySQL.Test do
  use Money.SQL.MySQLRepoCase
  use Money.Ecto.Query.API, adapter: Money.Ecto.Query.API.Map.MySQL

  describe "Query.API helpers" do
    setup do
      [m_usd: Money.new(:USD, 100), m_aud: Money.new(:AUD, 50), m_eur: Money.new(:EUR, 100)]
      |> tap(fn [m_usd: m_usd, m_aud: m_aud, m_eur: m_eur] ->
        {:ok, _} = Repo.insert(%Organization{payroll: m_eur, name: "EU"})
        {:ok, _} = Repo.insert(%Organization{payroll: m_usd, name: "UE"})
        {:ok, _} = Repo.insert(%Organization{payroll: m_usd, name: "UE"})
        {:ok, _} = Repo.insert(%Organization{payroll: m_aud, name: "EU"})
        {:ok, _} = Repo.insert(%Organization{payroll: m_aud, name: "EU"})
        {:ok, _} = Repo.insert(%Organization{payroll: m_aud, name: "AU"})
        {:ok, _} = Repo.insert(%Organization{payroll: nil, name: "EU"})
      end)
    end

    test "select by currency(-ies)", %{m_aud: m_aud, m_usd: m_usd, m_eur: m_eur} do
      same_currency =
        Organization
        |> where([o], currency_eq(o.payroll, :AUD))
        |> select([o], o.payroll)
        |> Repo.all()

      assert [^m_aud, ^m_aud, ^m_aud] = same_currency

      two_currencies =
        from(o in Organization, where: currency_in(o.payroll, [:USD, :EUR]), select: o.payroll)
        |> Repo.all()

      assert [^m_eur, ^m_usd, ^m_usd] = Enum.sort(two_currencies)
    end

    test "sum by currencies", %{m_eur: m_eur} do
      eu_standard =
        Organization
        |> where([o], o.name == ^"EU")
        |> group_by([o], [currency_code(o.payroll)])
        |> select([o], sum(o.payroll, true))

      eu_helpers =
        Organization
        |> total_by([o], o.payroll)
        |> where([o], o.name == ^"EU")

      assert eu_standard.group_bys |> Enum.map(& &1.expr) ==
               eu_helpers.group_bys |> Enum.map(& &1.expr)

      eu = Repo.all(eu_helpers)
      auds_eurs = [Money.new(:AUD, 100), m_eur]
      assert ^auds_eurs = Enum.sort(eu)
    end

    test "sum by currency", %{m_aud: m_aud} do
      aud_eu_standard =
        Organization
        |> where([o], o.name == ^"EU" or o.name == ^"AU")
        |> group_by([o], [currency_code(o.payroll)])
        |> select([o], sum(o.payroll, true))

      aud_eu_helpers =
        Organization
        |> total_by([o], o.payroll, :AUD)
        |> where([o], o.name == ^"EU" or o.name == ^"AU")

      assert aud_eu_standard.group_bys |> Enum.map(& &1.expr) ==
               aud_eu_helpers.group_bys |> Enum.map(& &1.expr)

      aud_eu = Repo.one(aud_eu_helpers)
      {:ok, auds} = Money.sum([m_aud, m_aud, m_aud])
      assert ^auds = aud_eu
    end

    test "select by amount", %{m_usd: m_usd, m_eur: m_eur} do
      no_currency_filter =
        Organization
        |> where([o], amount_eq(o.payroll, 100))
        |> select([o], o.payroll)
        |> Repo.all()

      assert [^m_eur, ^m_usd, ^m_usd] = Enum.sort(no_currency_filter)

      currency_filter =
        Organization
        |> where([o], currency_eq(o.payroll, "USD"))
        |> where([o], amount_eq(o.payroll, 100))
        |> select([o], o.payroll)
        |> Repo.all()

      assert [^m_usd, ^m_usd] = currency_filter

      currency_filter =
        Organization
        |> where([o], money_eq(o.payroll, Money.new!(100, :USD)))
        |> select([o], o.payroll)
        |> Repo.all()

      assert [^m_usd, ^m_usd] = currency_filter
    end

    test "select by amounts", %{m_usd: m_usd, m_eur: m_eur} do
      no_currency_filter =
        Organization
        |> where([o], amount_in(o.payroll, 90..110))
        |> select([o], o.payroll)
        |> Repo.all()

      assert [^m_eur, ^m_usd, ^m_usd] = Enum.sort(no_currency_filter)

      currency_filter =
        Organization
        |> where([o], currency_eq(o.payroll, "USD"))
        |> where([o], amount_in(o.payroll, 100..90//-1))
        |> select([o], o.payroll)
        |> Repo.all()

      assert [^m_usd, ^m_usd] = currency_filter
    end
  end

  # The amount is stored as a string, so the adapter has to cast it, and
  # has to return an aggregate in a form that keeps its digits.
  describe "an amount that is not a small whole number" do
    @amounts ["-1.50", "0.25", "1E+3", "3000000000", "1033.333333333333333333333333333333"]

    setup do
      insert(@amounts)
    end

    test "is selected as a decimal" do
      insert(["-9999.99"])
      query = from(o in Organization, select: amount(o.payroll), order_by: amount(o.payroll))

      assert query
             |> where([o], amount_le(o.payroll, 1))
             |> Repo.all()
             |> Enum.map(&Decimal.normalize/1) == [
               Decimal.new("-9999.99"),
               Decimal.new("-1.5"),
               Decimal.new("0.25")
             ]
    end

    # MyXQL raises for a decimal of more than 34 digits, and this one has
    # 40, because MySQL returns every one of the 30 decimal places.
    test "is selected as a string when it is 10,000 or more" do
      query =
        from(o in Organization,
          where: amount_ge(o.payroll, 1034),
          select: type(amount(o.payroll), :string)
        )

      assert Repo.one(query) == "3000000000." <> String.duplicate("0", 30)
    end

    test "is compared exactly" do
      for amount <- @amounts do
        assert payrolls(where(Organization, [o], money_eq(o.payroll, usd(amount)))) ==
                 [usd(amount)]
      end

      below = usd("1033.333333333333333333333333333332")
      assert payrolls(where(Organization, [o], money_eq(o.payroll, below))) == []

      assert payrolls(where(Organization, [o], amount_ge(o.payroll, 1034))) == [usd("3000000000")]
      assert payrolls(where(Organization, [o], amount_le(o.payroll, 0))) == [usd("-1.50")]

      quarter = Decimal.new("0.25")

      assert payrolls(where(Organization, [o], amount_in(o.payroll, {quarter, 1}))) ==
               [usd("0.25")]
    end

    test "is summed exactly" do
      total = "3000002032.083333333333333333333333333333"

      assert Organization |> total_by([o], o.payroll) |> Repo.all() == [usd(total)]
      assert Organization |> total_by([o], o.payroll, :USD) |> Repo.one() == usd(total)

      assert Repo.one(from(o in Organization, select: sum(o.payroll, false))) ==
               %{"currency" => "USD", "amount" => total}
    end
  end

  # MySQL's widest decimal has 35 digits before the point and 30 after it.
  describe "an amount at the limits of a MySQL decimal" do
    @largest String.duplicate("9", 35) <> "." <> String.duplicate("9", 30)
    @smallest "0." <> String.duplicate("0", 29) <> "1"

    test "is compared and summed exactly up to them" do
      for amount <- [@largest, "-" <> @largest, @smallest, "-" <> @smallest] do
        insert([amount])

        assert payrolls(where(Organization, [o], money_eq(o.payroll, usd(amount)))) ==
                 [usd(amount)]

        assert Repo.one(from(o in Organization, select: sum(o.payroll, true))) == usd(amount)
        Repo.delete_all(Organization)
      end
    end

    test "sums to more digits than one amount can have" do
      insert([@largest, @largest])

      assert Repo.one(from(o in Organization, select: sum(o.payroll, true))) ==
               usd("1" <> String.duplicate("9", 35) <> "." <> String.duplicate("9", 29) <> "8")
    end

    test "matches itself when it has more decimal places" do
      # The digit after the thirtieth decimal place is below, at and above
      # the half that is rounded up.
      for digits <- ["4", "49", "5", "51", "6", "95"], sign <- ["", "-"] do
        amount = sign <> "0." <> String.duplicate("3", 30) <> digits
        insert([amount])

        assert payrolls(where(Organization, [o], money_eq(o.payroll, usd(amount)))) ==
                 [usd(amount)]

        Repo.delete_all(Organization)
      end
    end

    test "matches itself when it is too small to be anything but zero" do
      insert(["1E-6176"])
      amount = usd("1E-6176")
      assert payrolls(where(Organization, [o], money_eq(o.payroll, amount))) == [amount]
    end

    test "matches nothing when it is too large" do
      too_large = ["1E+35", "-1E+35", "1" <> String.duplicate("0", 300), "1E+6144"]
      insert([@largest, "-" <> @largest | too_large])

      for amount <- too_large do
        assert payrolls(where(Organization, [o], money_eq(o.payroll, usd(amount)))) == []
      end
    end
  end

  describe "aggregates" do
    test "a sum of no records, or only of nil, is nil" do
      query = from(o in Organization, select: sum(o.payroll, true))
      assert Repo.one(query) == nil

      Repo.insert!(%Organization{payroll: nil})
      assert Repo.one(query) == nil
    end

    test "a sum leaves out a nil, wherever it is" do
      Repo.insert!(%Organization{payroll: nil})
      insert(["10.10", "0.90"])
      Repo.insert!(%Organization{payroll: nil})

      assert Repo.one(from(o in Organization, select: sum(o.payroll, true))) == usd("11")
    end

    test "a sum that ends in zeros keeps those before the point" do
      insert(["1000", "-900"])
      assert Repo.one(from(o in Organization, select: sum(o.payroll, true))) == usd("100")

      insert(["-100"])
      assert Repo.one(from(o in Organization, select: sum(o.payroll, true))) == usd("0")
    end

    test "a sum of more than one currency is nil" do
      insert(["1"])
      Repo.insert!(%Organization{payroll: Money.new(:AUD, 1)})

      assert Repo.one(from(o in Organization, select: sum(o.payroll, true))) == nil
    end

    # Ecto's own `avg/1` takes precedence over an imported one, so the
    # adapter's is called by its full name.
    test "an average is a money when it is cast to the field" do
      insert(["0.25", "1.50"])

      query =
        from(o in Organization,
          select: type(Money.Ecto.Query.API.Map.MySQL.avg(o.payroll), o.payroll)
        )

      assert Repo.one(query) == usd("0.875")
    end

    test "a currency code is selected as a string" do
      insert(["1"])
      assert Repo.one(from(o in Organization, select: currency_code(o.payroll))) == "USD"
    end
  end

  defp insert(amounts) do
    for amount <- amounts do
      Repo.insert!(%Organization{payroll: usd(amount), name: "US"})
    end

    :ok
  end

  defp payrolls(query) do
    query
    |> select([o], o.payroll)
    |> Repo.all()
  end

  defp usd(amount) do
    Money.new(:USD, Decimal.new(amount, max_digits: :infinity, max_exponent: :infinity))
  end
end
