defmodule Money.Ecto.Composite.TypeTest do
  use Money.SQL.RepoCase, async: true

  # The amount is a Postgres `numeric`, which holds every amount Money
  # calculates: exponents from -6176 to 6144, with any number of digits.
  @digit_counts [1, 28, 34, 35, 36, 68, 6_144, 6_179, 6_180, 12_289]

  describe "an amount at the limits of decimal precision" do
    test "is stored exactly in a column" do
      for digits <- @digit_counts, exponent <- [-6_176, -35, -34, -2, 0], sign <- [1, -1] do
        money = usd(Decimal.new(sign, 10 ** digits - 1, exponent))
        assert store(money) == money
      end
    end

    # Postgres has no positive exponent: 1E+2 is read as 100.
    test "is stored as an equal amount when its exponent is positive" do
      for exponent <- [1, 34, 35, 6_143, 6_144], sign <- [1, -1] do
        money = usd(Decimal.new(sign, 15, exponent))
        assert Money.equal?(store(money), money)
      end
    end

    test "keeps its trailing zeros" do
      for amount <- ["1.00", "100", "0.0000", "1." <> String.duplicate("0", 40)] do
        money = usd(Decimal.new(amount, max_digits: :infinity))
        assert store(money) == money
      end
    end
  end

  describe "the database functions" do
    setup do
      third = Money.div!(Money.new(:USD, 100), 3)
      {:ok, long: Money.add!(Money.new(:USD, 1000), third), third: third}
    end

    test "sum, + and - keep every digit", %{long: long, third: third} do
      Repo.insert!(%Organization{payroll: long, tax: third})
      Repo.insert!(%Organization{payroll: third, tax: third})

      assert Repo.aggregate(Organization, :sum, :payroll) == Money.add!(long, third)

      totals =
        Repo.all(from(o in Organization, select: type(fragment("payroll + tax"), o.payroll)))

      assert Enum.sort(totals, Money) == [Money.add!(third, third), Money.add!(long, third)]
    end

    test "sum is exact for the largest and smallest exponents" do
      largest = usd(Decimal.new(1, 1, 6_144))
      smallest = usd(Decimal.new(1, 1, -6_176))

      Repo.insert!(%Organization{payroll: largest})
      Repo.insert!(%Organization{payroll: smallest})

      assert Repo.aggregate(Organization, :sum, :payroll) == Money.add!(largest, smallest)
    end

    test "min, max and order_by tell amounts apart by their last digit", %{long: long} do
      more = %{long | amount: %{long.amount | coef: long.amount.coef + 1}}

      Repo.insert!(%Organization{payroll: more})
      Repo.insert!(%Organization{payroll: long})

      assert Repo.aggregate(Organization, :min, :payroll) == long
      assert Repo.aggregate(Organization, :max, :payroll) == more

      ordered = from(o in Organization, order_by: o.payroll, select: o.payroll)
      assert Repo.all(ordered) == [long, more]
    end

    test "avg of one long amount is that amount", %{long: long} do
      Repo.insert!(%Organization{payroll: long})
      assert Money.equal?(Repo.aggregate(Organization, :avg, :payroll), long)
    end
  end

  defp store(money) do
    Repo.delete_all(Organization)
    Repo.insert!(%Organization{payroll: money})
    Repo.one(from(o in Organization, select: o.payroll))
  end

  defp usd(amount) do
    Money.new(:USD, amount)
  end
end
