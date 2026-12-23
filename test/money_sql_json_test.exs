defmodule Money.SQL.JSONTest do
  use ExUnit.Case, async: true

  doctest Money.SQL.JSON

  describe "the postgrex json_library contract" do
    test "exposes the two functions postgrex calls" do
      assert function_exported?(Money.SQL.JSON, :encode_to_iodata!, 1)
      assert function_exported?(Money.SQL.JSON, :decode!, 1)
    end

    test "a money map round trips as postgrex stores it" do
      {:ok, dumped} = Money.Ecto.Map.Type.dump(Money.new(:USD, 100), nil, [])

      decoded =
        dumped
        |> Money.SQL.JSON.encode_to_iodata!()
        |> Money.SQL.JSON.decode!()

      assert decoded == %{"currency" => "USD", "amount" => "100"}
    end

    test "decodes iodata as well as a binary" do
      assert Money.SQL.JSON.decode!([~s({"a":), ~s(1})]) == %{"a" => 1}
    end

    test "encode!/1 returns the same JSON as a binary, for myxql" do
      for term <- [nil, %{"revenue" => nil}, [~D[2026-12-23], Decimal.new("1.10")], "é"] do
        json = Money.SQL.JSON.encode!(term)
        assert is_binary(json)
        assert json == IO.iodata_to_binary(Money.SQL.JSON.encode_to_iodata!(term))
      end
    end

    test "encoding returns iodata rather than a binary" do
      assert Money.SQL.JSON.encode_to_iodata!(%{"a" => 1}) |> :erlang.iolist_to_binary() ==
               ~s({"a":1})
    end
  end

  # Postgrex uses the adapter for every `json` and `jsonb` column of the
  # host application, so it is given whatever Ecto dumps for a map or an
  # embed, not only a money.
  describe "nil and null" do
    test "nil is encoded as null wherever it is" do
      assert encode(nil) == "null"
      assert encode(%{"a" => nil}) == ~s({"a":null})
      assert encode([nil, [nil], %{"a" => %{"b" => nil}}]) == ~s([null,[null],{"a":{"b":null}}])
    end

    test "null is decoded as nil wherever it is" do
      assert Money.SQL.JSON.decode!("null") == nil
      assert Money.SQL.JSON.decode!(~s({"a":null})) == %{"a" => nil}
      assert Money.SQL.JSON.decode!(~s([null,[null],{"a":null}])) == [nil, [nil], %{"a" => nil}]
    end

    test "the string nil and the atom :null keep their meaning" do
      assert encode("nil") == ~s("nil")
      assert Money.SQL.JSON.decode!(~s("nil")) == "nil"
      assert encode(:null) == "null"
    end

    test "true, false and other atoms are unchanged" do
      assert encode([true, false, :usd]) == ~s([true,false,"usd"])
      assert Money.SQL.JSON.decode!("[true,false]") == [true, false]
    end
  end

  describe "the structs Ecto leaves in an embed" do
    test "dates and times are encoded in ISO 8601" do
      assert encode(~D[2026-12-23]) == ~s("2026-12-23")
      assert encode(~T[01:02:03.456]) == ~s("01:02:03.456")
      assert encode(~N[2026-12-23 01:02:03]) == ~s("2026-12-23T01:02:03")
      assert encode(~U[2026-12-23 01:02:03Z]) == ~s("2026-12-23T01:02:03Z")
      assert encode(Duration.new!(day: 1, hour: 2)) == ~s("P1DT2H")
      assert encode(%{"on" => [~D[2026-12-23], nil]}) == ~s({"on":["2026-12-23",null]})
    end

    test "a decimal is encoded as a string that keeps every digit" do
      assert encode(Decimal.new("1.50")) == ~s("1.50")

      # One digit more than `Decimal.to_string/1` writes by default.
      digits = String.duplicate("9", 6_180)
      assert encode(Decimal.new(1, String.to_integer(digits), 0)) == ~s("#{digits}")
    end
  end

  describe "values at the limits" do
    test "integers of any size round trip" do
      for integer <- [0, -1, 2 ** 31, 2 ** 63, -(2 ** 64), 10 ** 40 + 1] do
        assert integer |> encode() |> Money.SQL.JSON.decode!() == integer
      end
    end

    test "strings with characters JSON escapes round trip" do
      for string <- ["", "\"", "\\", "\n\t\0", "é€😀", "null"] do
        assert string |> encode() |> Money.SQL.JSON.decode!() == string
      end
    end
  end

  describe "decode!/1 of a string that is not one JSON value" do
    test "allows surrounding white space" do
      assert Money.SQL.JSON.decode!(~s( {"a":1} \n)) == %{"a" => 1}
      assert Money.SQL.JSON.decode!("1 ") == 1
    end

    test "raises" do
      for json <- ["", " ", "nul", ~s({"a":1), ~s({"a":1} x), "1 2", "null null"] do
        assert_raise ErlangError, fn -> Money.SQL.JSON.decode!(json) end
      end
    end
  end

  defp encode(term) do
    term
    |> Money.SQL.JSON.encode_to_iodata!()
    |> IO.iodata_to_binary()
  end
end
