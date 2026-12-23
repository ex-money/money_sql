defmodule Money.Query.API.Map.Postgres.Test do
  use Money.SQL.RepoCase
  use Money.Ecto.Query.API, adapter: Money.Ecto.Query.API.Map.Postgres

  describe "Query.API helpers" do
    setup do
      [m_usd: Money.new(:USD, 100), m_aud: Money.new(:AUD, 50), m_eur: Money.new(:EUR, 100)]
      |> tap(fn [m_usd: m_usd, m_aud: m_aud, m_eur: m_eur] ->
        {:ok, _} = Repo.insert(%Organization{revenue: m_eur, name: "EU"})
        {:ok, _} = Repo.insert(%Organization{revenue: m_usd, name: "UE"})
        {:ok, _} = Repo.insert(%Organization{revenue: m_usd, name: "UE"})
        {:ok, _} = Repo.insert(%Organization{revenue: m_aud, name: "EU"})
        {:ok, _} = Repo.insert(%Organization{revenue: m_aud, name: "EU"})
        {:ok, _} = Repo.insert(%Organization{revenue: m_aud, name: "AU"})
        {:ok, _} = Repo.insert(%Organization{revenue: nil, name: "EU"})
      end)
    end

    test "select by currency(-ies)", %{m_aud: m_aud, m_usd: m_usd, m_eur: m_eur} do
      same_currency =
        Organization
        |> where([o], currency_eq(o.revenue, :AUD))
        |> select([o], o.revenue)
        |> Repo.all()

      assert [^m_aud, ^m_aud, ^m_aud] = same_currency

      two_currencies =
        from(o in Organization, where: currency_in(o.revenue, [:USD, :EUR]), select: o.revenue)
        |> Repo.all()

      assert [^m_eur, ^m_usd, ^m_usd] = Enum.sort(two_currencies)
    end

    test "sum by currencies", %{m_eur: m_eur} do
      eu_standard =
        Organization
        |> where([o], o.name == ^"EU")
        |> group_by([o], [currency_code(o.revenue)])
        |> select([o], sum(o.revenue, true))

      eu_helpers =
        Organization
        |> total_by([o], o.revenue)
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
        |> group_by([o], [currency_code(o.revenue)])
        |> select([o], sum(o.revenue, true))

      aud_eu_helpers =
        Organization
        |> total_by([o], o.revenue, :AUD)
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
        |> where([o], amount_eq(o.revenue, 100))
        |> select([o], o.revenue)
        |> Repo.all()

      assert [^m_eur, ^m_usd, ^m_usd] = Enum.sort(no_currency_filter)

      currency_filter =
        Organization
        |> where([o], currency_eq(o.revenue, "USD"))
        |> where([o], amount_eq(o.revenue, 100))
        |> select([o], o.revenue)
        |> Repo.all()

      assert [^m_usd, ^m_usd] = currency_filter

      currency_filter =
        Organization
        |> where([o], money_eq(o.revenue, Money.new!(100, :USD)))
        |> select([o], o.revenue)
        |> Repo.all()

      assert [^m_usd, ^m_usd] = currency_filter
    end

    test "select by amounts", %{m_usd: m_usd, m_eur: m_eur} do
      no_currency_filter =
        Organization
        |> where([o], amount_in(o.revenue, 90..110))
        |> select([o], o.revenue)
        |> Repo.all()

      assert [^m_eur, ^m_usd, ^m_usd] = Enum.sort(no_currency_filter)

      currency_filter =
        Organization
        |> where([o], currency_eq(o.revenue, "USD"))
        |> where([o], amount_in(o.revenue, 100..90//-1))
        |> select([o], o.revenue)
        |> Repo.all()

      assert [^m_usd, ^m_usd] = currency_filter
    end
  end

  # The amount is stored as a string, so the adapter has to cast it, and
  # has to return an aggregate in a form that keeps its digits.
  describe "an amount that is not a small whole number" do
    @amounts ["-1.50", "0.25", "3000000000", "1033.33333333333333333333333333333333"]

    setup do
      for amount <- @amounts do
        Repo.insert!(%Organization{revenue: usd(amount), name: "US"})
      end

      :ok
    end

    test "is selected as the decimal it is" do
      amounts = Repo.all(from(o in Organization, select: amount(o.revenue)))
      assert Enum.sort(amounts, Decimal) == @amounts |> Enum.map(&decimal/1) |> Enum.sort(Decimal)
    end

    test "is compared exactly" do
      long = "1033.33333333333333333333333333333333"

      assert [money] = revenues(where(Organization, [o], money_eq(o.revenue, usd(long))))
      assert money == usd(long)

      below = usd("1033.33333333333333333333333333333332")
      assert revenues(where(Organization, [o], money_eq(o.revenue, below))) == []

      assert revenues(where(Organization, [o], amount_ge(o.revenue, 1034))) == [usd("3000000000")]
      assert revenues(where(Organization, [o], amount_le(o.revenue, 0))) == [usd("-1.50")]

      quarter = Decimal.new("0.25")

      assert revenues(where(Organization, [o], amount_in(o.revenue, {quarter, 1}))) == [
               usd("0.25")
             ]
    end

    test "is summed exactly" do
      total = usd("3000001032.08333333333333333333333333333333")

      assert Organization |> total_by([o], o.revenue) |> Repo.all() == [total]
      assert Organization |> total_by([o], o.revenue, :USD) |> Repo.one() == total

      assert Repo.one(from(o in Organization, select: sum(o.revenue, false))) ==
               %{"currency" => "USD", "amount" => "3000001032.08333333333333333333333333333333"}
    end
  end

  describe "aggregates" do
    test "a sum is exact at the limits of what Money calculates" do
      largest = Money.new(:USD, Decimal.new(1, 1, 6_144))
      smallest = Money.new(:USD, Decimal.new(1, 1, -6_176))

      Repo.insert!(%Organization{revenue: largest})
      Repo.insert!(%Organization{revenue: smallest})

      sum = Repo.one(from(o in Organization, select: sum(o.revenue, true)))
      assert Money.equal?(sum, Money.add!(largest, smallest))
    end

    test "a sum of no records, or only of nil, is nil" do
      query = from(o in Organization, select: sum(o.revenue, true))
      assert Repo.one(query) == nil

      Repo.insert!(%Organization{revenue: nil})
      assert Repo.one(query) == nil
    end

    test "a sum of more than one currency is nil" do
      Repo.insert!(%Organization{revenue: Money.new(:USD, 1)})
      Repo.insert!(%Organization{revenue: Money.new(:AUD, 1)})

      assert Repo.one(from(o in Organization, select: sum(o.revenue, true))) == nil
    end

    # Ecto's own `avg/1` takes precedence over an imported one, so the
    # adapter's is called by its full name.
    test "an average is a money when it is cast to the field" do
      Repo.insert!(%Organization{revenue: usd("0.25")})
      Repo.insert!(%Organization{revenue: usd("1.50")})

      query =
        from(o in Organization,
          select: type(Money.Ecto.Query.API.Map.Postgres.avg(o.revenue), o.revenue)
        )

      assert %Money{currency: :USD} = average = Repo.one(query)
      assert Money.equal?(average, usd("0.875"))
    end
  end

  defp revenues(query) do
    query
    |> select([o], o.revenue)
    |> Repo.all()
  end

  defp usd(amount) do
    Money.new(:USD, decimal(amount))
  end

  defp decimal(amount) do
    Decimal.new(amount, max_digits: :infinity)
  end
end
