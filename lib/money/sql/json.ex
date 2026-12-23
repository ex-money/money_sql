defmodule Money.SQL.JSON do
  @moduledoc """
  A Postgrex and MyXQL `:json_library` adapter over the Erlang `:json` module.

  `Money.Ecto.Map.Type` stores a money amount in a `jsonb` column, so
  Postgrex needs a JSON library to encode and decode it. Postgrex calls
  `encode_to_iodata!/1` and `decode!/1`, which the Erlang `:json` module
  does not provide under those names; this module supplies them.

  Configure it in your application:

      config :postgrex, :json_library, Money.SQL.JSON

  `:json` is built into OTP 27 and later. On OTP 26 add
  [json_polyfill](https://hex.pm/packages/json_polyfill), which provides
  it:

      {:json_polyfill, "~> 0.2 or ~> 1.0"}

  Postgrex reads this setting at compile time, so after changing it run
  `mix deps.compile postgrex --force` once.

  MyXQL calls `encode!/1` and `decode!/1` for a MySQL `json` column. It
  reads its setting when the application runs:

      config :myxql, :json_library, Money.SQL.JSON

  Any module exposing the functions the driver calls works here —
  Elixir 1.18's built-in `JSON` module does, as does `Jason`. This module
  exists so that the same configuration works on every Elixir and OTP
  version this library supports.

  ### What is encoded

  The driver uses this module for every `json` and `jsonb` column of the
  application, whatever it holds.

  * `nil` is encoded as `null`, and `null` is decoded as `nil`.

  * `Date`, `Time`, `NaiveDateTime`, `DateTime` and `Duration` structs are
    encoded as ISO 8601 strings, and a `Decimal` as a string with every
    digit. Ecto leaves these structs in an embed for the JSON library.

  * Any other term is encoded as the Erlang `:json` module encodes it,
    which for another struct is an object of all its fields.

  ### Data stored before version 2.3.1

  Versions 2.1.0 to 2.3.0 encoded `nil` as the string `"nil"`, in every
  `json` and `jsonb` column. Upgrading does not change what is stored: an
  embed whose money was `nil` still cannot be loaded, and a string field
  that was `nil` is loaded as `"nil"`.

  To repair it, back up the table and replace the string for each key that
  can be `nil`. This is for a `jsonb` column, at any depth, whether it
  holds one embed or a list of them:

      UPDATE organizations
      SET customers = replace(customers::text, '"revenue": "nil"', '"revenue": null')::jsonb
      WHERE customers::text LIKE '%"revenue": "nil"%';

  And this is for a `jsonb[]` column, which Ecto calls `{:array, :map}`:

      UPDATE organizations
      SET customers = ARRAY(
        SELECT replace(customer::text, '"revenue": "nil"', '"revenue": null')::jsonb
        FROM unnest(customers) WITH ORDINALITY AS list(customer, position)
        ORDER BY position
      )
      WHERE EXISTS (
        SELECT 1 FROM unnest(customers) AS customer
        WHERE customer::text LIKE '%"revenue": "nil"%'
      );

  Those versions also stored a `Date` or a `Decimal` in an embed as an
  object of the struct's fields, which has to be rewritten as a string.

  """

  @typedoc """
  A term that can be encoded as JSON, as defined by the Erlang `:json`
  module.
  """
  @type encodable :: :json.encode_value()

  @typedoc """
  A term decoded from JSON, as defined by the Erlang `:json` module, with
  `nil` for `null`.
  """
  @type decoded :: :json.decode_value() | nil

  @doc """
  Encodes a term as JSON iodata.

  ### Arguments

  * `term` is any term the Erlang `:json` module can encode, or a date,
    time, duration or decimal struct. `nil` is encoded as `null`.

  ### Returns

  * The encoded JSON as iodata.

  ### Examples

      iex> Money.SQL.JSON.encode_to_iodata!(%{"currency" => "USD"}) |> IO.iodata_to_binary()
      "{\\"currency\\":\\"USD\\"}"

      iex> Money.SQL.JSON.encode_to_iodata!([nil, ~D[2026-12-23]]) |> IO.iodata_to_binary()
      "[null,\\"2026-12-23\\"]"

  """
  @spec encode_to_iodata!(encodable()) :: iodata()
  def encode_to_iodata!(term) do
    :json.encode(term, &encode_value/2)
  end

  @doc """
  Encodes a term as a JSON string.

  ### Arguments

  * `term` is any term that `encode_to_iodata!/1` can encode.

  ### Returns

  * The encoded JSON as a string.

  ### Example

      iex> Money.SQL.JSON.encode!(%{"revenue" => nil})
      "{\\"revenue\\":null}"

  """
  @spec encode!(encodable()) :: String.t()
  def encode!(term) do
    term
    |> encode_to_iodata!()
    |> IO.iodata_to_binary()
  end

  @doc """
  Decodes JSON into a term.

  ### Arguments

  * `json` is a JSON string or iodata.

  ### Returns

  * The decoded term, in which `null` is `nil`. A string that is not one
    JSON value raises an `ErlangError`.

  ### Examples

      iex> Money.SQL.JSON.decode!(~s({"currency":"USD"}))
      %{"currency" => "USD"}

      iex> Money.SQL.JSON.decode!(~s({"revenue":null}))
      %{"revenue" => nil}

  """
  @spec decode!(iodata()) :: decoded()
  def decode!(json) do
    json = IO.iodata_to_binary(json)

    case :json.decode(json, :ok, %{null: nil}) do
      {term, :ok, ""} ->
        term

      # `:json.decode/3` returns what follows the value, where
      # `:json.decode/1` raises the error that names it.
      {_term, :ok, _rest} ->
        :json.decode(json)
    end
  end

  defp encode_value(nil, _encoder) do
    "null"
  end

  defp encode_value(%Decimal{} = decimal, _encoder) do
    decimal
    |> Decimal.to_string(:scientific, max_digits: :infinity)
    |> :json.encode_binary()
  end

  defp encode_value(%module{} = value, _encoder)
       when module in [Date, Time, NaiveDateTime, DateTime, Duration] do
    value
    |> module.to_iso8601()
    |> :json.encode_binary()
  end

  defp encode_value(value, encoder) do
    :json.encode_value(value, encoder)
  end
end
