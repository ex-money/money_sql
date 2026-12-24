# Changelog

**Note** That `money_sql` is supported on Elixir 1.17 and later only.

## Money_SQL v2.4.0

This is the changelog for Money_SQL v2.4.0 released on December 24th, 2026.

### Fixed

* `Money.Ecto.Query.API.Map.MySQL` compares, sums and averages amounts to 30 decimal places. It cast them to unsigned integers, so `0.25` was 0, `-1.50` was 18446744073709551615 and `1E+3` was 1.

* `Money.Ecto.Query.API.Map.MySQL` returns the amount of `sum/2` and `avg/1` as a string and that of `amount/1` as a `Decimal`, as the Postgres map adapter does. A sum of no rows, or one whose first row is `nil`, no longer raises when it is cast.

### Added

* `Money.SQL.JSON.encode!/1` encodes a term as a JSON string. MyXQL calls it, so `Money.SQL.JSON` can now be its `:json_library`.

## Money_SQL v2.3.1

This is the changelog for Money_SQL v2.3.1 released on December 23rd, 2026.

If your application sets `config :postgrex, :json_library, Money.SQL.JSON`, read [what earlier versions stored](https://hexdocs.pm/ex_money_sql/Money.SQL.JSON.html#module-data-stored-before-version-2-3-1): upgrading does not repair it.

### Fixed

* `Money.Ecto.Map.Type.load/3` loads an amount with more than 34 significant digits, such as a sum in ex_money 6.5, which could be saved but not loaded again. Thanks to @jeffhuen for the report and the fix in #49.

* `Money.Ecto.Map.Type.dump/3` writes an amount of any number of digits, where it raised above 6179. An amount whose exponent is outside -6176 to 6176 is refused when it is dumped, not only when it is loaded.

* `Money.SQL.JSON` encodes `nil` as `null` and decodes `null` as `nil`, where it used the string `"nil"` and the atom `:null`. An embed with a `nil` money could be saved but not loaded again.

* `Money.SQL.JSON` encodes dates, times and durations as ISO 8601 strings and a `Decimal` as a string. In an embed they raised, or were stored as an object of the struct's fields.

* `Money.Ecto.Query.API.Map.Postgres` handles amounts with a fraction or above 2147483647, which raised. `amount/1` returns a `Decimal`, as the composite adapter does, and `sum/2` and `avg/1` return the amount as a string.

* `Money.Ecto.Query.API.Map.Postgres.sum/2` returns `nil` when there is nothing to sum, as the composite adapter does. It raised when cast to the field's type.

## Money_SQL v2.3.0

This is the changelog for Money_SQL v2.3.0 released on December 22nd, 2026.

### Changed

* Requires `localize_sql ~> 2.1` and `ex_money ~> 6.5`. The database types and the generated SQL are unchanged, so no migration is needed; an application that also uses `localize_sql` directly should read its [changelog](https://hexdocs.pm/localize_sql/changelog.html).

### Fixed

* `Money.Ecto.Composite.Type.equal?/2,3` and `Money.Ecto.Map.Type.equal?/2,3` accept `nil` and any other term, where with ex_money 6.5 they raised `ArgumentError` when a changeset set a money on a new record or cleared one. Thanks to @stefanluptak for the fix in #47.

* `Money.Ecto.Composite.Type.load/3` returns `:error` for a value whose currency is not a string, such as a composite with a `NULL` currency, where it raised `FunctionClauseError`.

* `Money.Ecto.Composite.Type` and `Money.Ecto.Map.Type` refuse to dump a money with no currency, or whose amount is not a finite decimal. Such a money could be saved but not loaded again.

* `cast/2` treats such a money as a map with the same keys, so a `nil` amount casts to `nil` and an infinite amount is a changeset error.

* `Money.Validate.validate_money/3` adds a changeset error for a `NaN` or `nil` amount, which raised with ex_money 6.4 and earlier. An unknown option raises an error that lists the supported ones.

* The error for a missing `money_with_currency` type names the right task, `mix money.gen.postgres.money_with_currency`.

## Money_SQL v2.2.0

This is the changelog for Money_SQL v2.2.0 released on October 30th, 2026.

### Changed

* Requires `ex_money ~> 6.3`, which reads money strings with Localize 1.5, and `localize_sql ~> 1.1`. The database types and the generated SQL are unchanged, so no migration is needed.

### Fixed

* `Money.Ecto.Composite.Type.cast/2` and `Money.Ecto.Map.Type.cast/2` return a changeset error for an error `Money.new/3` or `Money.parse/2` returns as an exception struct, such as an invalid `:locale` or, with ex_money 6.3, a locale whose data is not installed. They raised `CaseClauseError`, since they matched only Money's `{module, message}` tuples. Thanks to @rubas for the report and the fix in #46.

## Money_SQL v2.1.0

This is the changelog for Money_SQL v2.1.0 released on July 31st, 2026.

### Changed

* `Money.DDL` now generates its SQL from `Localize.Ecto.TaggedDecimal.DDL` in [localize_sql](https://hex.pm/packages/localize_sql) instead of reading bundled `.sql` files. A money amount is a tagged decimal — a currency code paired with an amount — so it shares the composite type, aggregate and operator machinery with units rather than defining its own.

* The public API is unchanged, as are the `money_with_currency` type, every generated function name and the SQLSTATE (`22033`) raised on a currency mismatch, so an existing database needs no migration.

* Requires `ex_money ~> 6.2` (raised from `~> 6.0`) and the new `localize_sql ~> 1.0`. `postgrex` is now a declared dev and test dependency rather than an undeclared transitive one.

* The bundled `.sql` files that `Money.DDL` used to read are removed, since the SQL is now generated. Editing one had no effect on the emitted migration. `priv/SQL/postgres/get_currency_code_type.sql` remains — `Money.Migration` still reads it to detect whether an existing `money_with_currency` type uses `varchar` or `char(3)`.

* A GitHub Actions workflow runs the test suite against PostgreSQL across Elixir 1.17–1.20 and OTP 26–29, with formatting, Credo, coverage, dialyzer and documentation checks on the canonical entry. `config/test.exs` now reads its database settings from the libpq environment variables, so the same configuration serves CI and local development.

* `Money.SQL.JSON` adapts the Erlang `:json` module to the interface Postgrex expects of a `:json_library`, so `config :postgrex, :json_library, Money.SQL.JSON` works on every supported Elixir and OTP version. The previously suggested `JSON` module requires Elixir 1.18, which this library does not: it supports 1.17.

### Fixed

* The generated unary `-` operator now names `money_negate`, the function it defines; it previously named `money_neg`, so the migration failed. No mix task emitted it, so it was dormant.

* `test_coverage` named ExCoveralls without depending on it, so `mix test --cover` failed. `excoveralls` is now a test dependency and coverage is enforced at 90%.

* The two doctests in `Money.DDL` never compiled — their escapes were interpreted by the surrounding heredoc, producing invalid syntax. They now use `~S` heredocs and run.

* The `sum`, `min` and `max` combine functions no longer reference an undeclared variable in their currency-mismatch branch, which would raise inside a parallel aggregate rather than reporting the mismatch.

* `min` and `max` are created with `CREATE OR REPLACE AGGREGATE`, so re-running the migration succeeds as it already did for `sum`.

* The generated infix `-` operator no longer declares `commutator = -`; subtraction is not commutative.

* `Money.Migration` matches the query result structurally rather than as a `Postgrex.Result` struct, so the module compiles when `postgrex` is not loaded.

## Money_SQL v2.0.0

This is the changelog for Money_SQL v2.0.0 released on April 24th, 2026.

### Breaking changes

* The public API has not changed - just the dependency matrix. There should be no upgrade issues for current users beyond the changes in `ex_money` 6.0.

* Supported on Elixir 1.17 or later only.

* Requires `ex_money ~> 6.0`, which replaces the `ex_cldr` family of dependencies with the unified [localize](https://hex.pm/packages/localize) package. As a result, the CLDR backend module (e.g. `MyApp.Cldr`) and the `:default_cldr_backend` configuration key are no longer used. Configure locales via `config :localize` instead. See the [ex_money 6.0 migration guide](https://hexdocs.pm/ex_money/readme.html#migration-from-5-x-to-6-0) for details.

* The error message format for `Money.UnknownCurrencyError` now follows the `ex_money 6.0` convention (for example `"The currency :AAA is not known."`). Tests asserting on the previous message text will need to be updated.

* `jason` is no longer a declared dependency. Postgrex defaults to `Jason` for `json`/`jsonb` columns; configure `config :postgrex, :json_library, JSON` (Elixir 1.18+) and run `mix deps.compile postgrex --force` once since Postgrex captures this setting at compile time.

## Money_SQL v1.12.0

This is the changelog for Money_SQL v1.12.0 released on January 15th, 2026.

### Enhancements

* Adds `avg` SQL function for both Postgres and MySQL. Thanks very much to @peaceful-james for the PR. Closes #44.

## Money_SQL v1.11.1

This is the changelog for Money_SQL v1.11.1 released on November 8th, 2025.

### Bug Fixes

* Allow casting of (very old) type values from the database for `Money.Ecto.Map.Type`. Thanks to @peaceful-james for the PR. Closes #43.

## Money_SQL v1.11.0

This is the changelog for Money_SQL v1.11.0 released on January 24th, 2024.

### Enhancements

* When dumping a `Money.Ecto.Composite.Type`, detect if `dump/3` is being called by `Ecto.Type.embedded_dump/2`. If it is, then return a map that can be serialized to JSON. If it isn't (most cases) then return the tuple to be serialized to Postgres.  See [papertrail issue](https://github.com/izelnakri/paper_trail/issues/230).

## Money_SQL v1.10.2

This is the changelog for Money_SQL v1.10.2 released on December 13th, 2023.

### Bug Fixes

* Don't propagate some Ecto schema fields in `Money.Ecto.Composite.Type.init/2`. This change deletes additional `Ecto.Schema.field/3` options so they don't get loaded as format_options. Thanks to @axelclark for the PR. Closes #40.

* Fix Changelog headings and whitespace. Thanks to @c4710n for the PR. Closes #39.

## Money_SQL v1.10.1

This is the changelog for Money_SQL v1.10.1 released on November 3rd, 2023.

### Bug Fixes

* Fix compilation warnings on Elixir 1.16.

* Fix migration generator for `money_with_currency` type. Thanks to @bigardone for the issue and PR. Closes #37, closes #38.

## Money_SQL v1.10.0

This is the changelog for Money_SQL v1.10.0 released on October 30th, 2023.

### Bug Fixes

* The mix tasks that generate database function migrations (`money.gen.postgres.sum_function`, `money.gen.postgres.plus_operator` and `money.gen.postgres.min_max_functions`) need to be aware of the type of the `money_with_currency` "currency_code" element in a Postgres database. In releases of `ex_money_sql` up to 1.7.1 the type was `char(3)`. In later releases is changed to the more canonical `varchar`.  In turn, the database functions need to know the type for the internal accumulator. It is possible, as illustrated in issue #36, to have generated the `money_with_currency` "currency_code" type as `char(3)` and then move to a later release of `ex_money_sql`. In which case the money database function migrations would fail because they were built with `varchar` accumulators.  This release will detect the underlying type of the `money_with_currency` "currency_code" element and adjust the migration accordingly. Thanks to @bigardone for the report and motivation to get this done. Closes #36.

### Enhancements

* Adds database functions for unary negation and the operation `-`. Thanks to @zachdaniel for the PR.

## Money_SQL v1.9.3

This is the changelog for Money_SQL v1.9.2 released on October 1st, 2023.

### Bug Fixes

* Return an error if loading invalid amounts such as `Inf` and `NaN`. Thanks to @dhedlund for the report and PR. Closes #34.

## Money_SQL v1.9.2

This is the changelog for Money_SQL v1.9.2 released on June 17th, 2022.

### Embedded Schema Configuration

Please ensure that if you are using Ecto [embedded schemas](https://hexdocs.pm/ecto/embedded-schemas.html) that include a `money` type that it is configured with the type `Money.Ecto.Map.Type`, **NOT** `Money.Ecto.Composite.Type`.

In previous releases the misconfiguration of the type worked by accident. In this release and subsequent releases you will likely see an exception like `** (Protocol.UndefinedError) protocol Jason.Encoder not implemented for {"USD", Decimal.new("50.00")} of type Tuple`. This is most likely an indication of type misconfiguration in an embedded schema.

### Bug Fixes

* Fixes dumping and loading of `Money.Ecto.Map.Type` when used in embedded schemas. Many thanks to @redrabbit for the issue and the PR.  Closes #32.

## Money_SQL v1.9.1

This is the changelog for Money_SQL v1.9.1 released on May 12th, 2022.

### Bug Fixes

* Fixes casting a map when the `"amount"` is `nil`. Thanks to @treere for the report and PR. Closes #30.

## Money_SQL v1.9.0

This is the changelog for Money_SQL v1.9.0 released on April 28th, 2022.

### Enhancements

* Adds `Money.Ecto.Query.API` query helpers to simplify Ecto queries involving money columns. Thanks very much to @am-kantox for the excellent suggestion and PR.

## Money_SQL v1.8.0

This is the changelog for Money_SQL v1.8.0 released on December 26th, 2022.

### Enhancements

* Adds migrations and SQL functions to support `min` and `max` aggregate functions for Postgres when using the `money_with_currency` composite data type.  The new mix task is `money.gen.postgres.min_max_functions`.

* Renames the migration task `money.gen.postgres.aggregate_functions` to `money.gen.postgres.sum_function` to better reflect its intent. This change affects only new installations. It has no effect on pre-existing generated migrations.

## Money_SQL v1.7.3

This is the changelog for Money_SQL v1.7.3 released on December 18th, 2022.

### Bug Fixes

* When loading money from the database with the `Money.Ecto.Map.Type` type, do not do localized parsing of the amount. The amount is always saved using `Decimal.to_string/1` and therefore is not localized. It must not be parsed with localization on loading.

## Money_SQL v1.7.2

This is the changelog for Money_SQL v1.7.2 released on August 27th, 2022.

### Change in data type

* The "amount" component of `money_with_currency` in a Postgres database is now `varchar` instead of `char(3)`. This is both more canonical in a Postgres database and allows for the use of Digial Tokens (crypto currencies) which have a code greater than 3 characters long.

### Bug Fixes

* Makes the aggregate functions parallel-safe which provides up to 100% speed improvement. Thanks to @milangupta1 for the PR.

## Money_SQL v1.7.1

This is the changelog for Money_SQL v1.7.1 released on July 8th, 2022.

### Bug Fixes

* Fixes casting a money map when the currency is `nil`. Thanks to @frahugo for the report. Closes #24.

## Money_SQL v1.7.0

This is the changelog for Money_SQL v1.7.0 released on May 21st, 2022.

### Enhancements

* Adds the module `Money.Validation` to provide [Ecto Changeset validations](https://hexdocs.pm/ecto/Ecto.Changeset.html#module-validations-and-constraints). In particular it adds `Money.Validation.validate_money/3` which behaves exactly like `Ecto.Changeset.validate_number/3` only for `t:Money.t/0` types.

## Money_SQL v1.6.0

This is the changelog for Money_SQL v1.6.0 released on December 31st, 2021.

**Note** That `money_sql` is now supported on Elixir 1.10 and later only.

### Enhancements

* `t:Money.Ecto.Composite.Type` and `t:Money.Ecto.Map.Type` now return the exception module when there is an error in `cast/1`. For example:

```elixir
iex> Money.Ecto.Composite.Type.cast("") ==
{:error,
 [
   exception: Money.InvalidAmountError,
   message: "Amount cannot be converted to a number: \"\""
 ]}
 ```
 The expected exceptions are:

   * `Money.InvalidAmountError`
   * `Money.UnknownCurrencyError`
   * `Money.ParseError`

Thanks to @DaTrader for the enhancement request.

## Money_SQL v1.5.2

This is the changelog for Money_SQL v1.5.2 released on December 13th, 2021.

**Note** That `money_sql` is now supported on Elixir 1.10 and later only.

### Bug Fixes

* Fixes `c:Ecto.ParameterizedType.embed_as/2` callback for the `Ecto.ParameterizedType` behaviour. Thanks to @nseantanly for the report and the PR.

## Money_SQL v1.5.1

This is the changelog for Money_SQL v1.5.1 released on December 8th, 2021.

**Note** That `money_sql` is now supported on Elixir 1.10 and later only.

### Bug Fixes

* Implements `c:Ecto.ParameterizedType.equal?/3` callback for the `Ecto.ParameterizedType` behaviour. Thanks to @namhoangyojee for the report and the PR.

* Adds `@impl Ecto.ParamaterizedType` to the relevant callbacks.

## Money_SQL v1.5.0

This is the changelog for Money_SQL v1.5.0 released on September 25th, 2021.

#### Enhancements

* Adds a `+` operator for the Postgres type `:money_with_currency`

* The name of the migration to create the `:money_with_currency` type has shortened to be `money.gen.postgres.money_with_currency`

## Money_SQL v1.4.5

This is the changelog for Money_SQL v1.4.5 released on June 3rd, 2021.

#### Bug Fixes

* Remove conditional compilation in `Money.Ecto.Composite.Type` - the type is always `Ecto.ParameterizedType`.

## Money_SQL v1.4.4

This is the changelog for Money_SQL v1.4.4 released on March 18th, 2021.

#### Bug Fixes

* Don't use `is_struct/1` guard to support compatibility on older Elixir releases

## Money_SQL v1.4.3

This is the changelog for Money_SQL v1.4.3 released on February 17th, 2021.

#### Bug Fixes

* Don't propogate a `:default` option into the `t:Money` from the schema. Fixes #14. Thanks to @emaiax.

## Money_SQL v1.4.2

This is the changelog for Money_SQL v1.4.2 released on February 12th, 2021.

#### Bug Fixes

* Dumping/loading `nil` returns `{:ok, nil}`.  Thanks to @morinap.

## Money_SQL v1.4.1

This is the changelog for Money_SQL v1.4.1 released on February 11th, 2021.

#### Bug Fixes

* Casting `nil` returns `{:ok, nil}`.  Thanks to @morinap.

## Money_SQL v1.4.0

This is the changelog for Money_SQL v1.4.0 released on February 10th, 2021.

#### Bug Fixes

* Fix parsing error handling in `Money.Ecto.Composite.Type.cast/2`. Thanks to @NikitaAvvakumov. Closes #10.

* Fix casting localized amounts. Thanks to @olivermt. Closes #11.

#### Enhancements

* Changes `Money.Ecto.Composite.Type` and `Money.Ecto.Map.Type` to be `ParameterizedType`. As a result, Ecto 3.5 or later is required. This change allows configuration of format options for the `:money_with_currency` to added as parameters in the Ecto schema.  For the example schema:
```elixir
defmodule Organization do
  use Ecto.Schema

  @primary_key false
  schema "organizations" do
    field :payroll,         Money.Ecto.Composite.Type
    field :tax,             Money.Ecto.Composite.Type, fractional_digits: 4
    field :name,            :string
    field :employee_count,  :integer
    timestamps()
  end
end
```
The field `:tax` will be instantiated as a `Money.t` with `:format_options` of `fractional_digits: 4`.

## Money_SQL v1.3.1

This is the changelog for Money_SQL v1.3.1 released on September 30th, 2020.

#### Bug Fixes

* Fixes compatibility with both `Decimal` version `1.x` and `2.x`. Thanks to @doughsay and @coladarci for the report. Closes #8.

## Money_SQL v1.3.0

This is the changelog for Money_SQL v1.3.0 released on January 30th, 2020.

#### Enhancements

* Updates to `ex_money` version `5.0`. Thanks to @morgz

## Money_SQL v1.2.1

This is the changelog for Money_SQL v1.2.1 released on November 3rd, 2019.

#### Bug Fixes

* Fixes `Money.Ecto.Composite.Type` and `Money.Ecto.Map.Type` by ensuring the `load/1` and `cast/1` callbacks conform to their typespecs.  Thanks to @bgracie. Closes #4 and #5.

* Fixes the migration templates for `money.gen.postgres.aggregate_functions` to use `numeric` intermediate types rather than `numeric(20,8)`. For current installations it should be enough to run `mix money.gen.postgres.aggregate_functions` again followed by `mix ecto.migrate` to install the corrected aggregate function.

## Money_SQL v1.2.0

This is the changelog for Money_SQL v1.2.0 released on November 2nd, 2019.

#### Bug Fixes

* Removes the precision specification from intermediate results of the `sum` aggregate function for Postgres.

#### Enhancements

* Adds `equal?/2` callbacks to the `Money.Ecto.Composite.Type` and `Money.Ecto.Map.Type` for `ecto_sql` version 3.2

## Money_SQL v1.1.0

This is the changelog for Money_SQL v1.1.0 released on August 22nd, 2019.

#### Enhancements

* Renames the migration that generator that creates the Postgres composite type to be more meaningful.

#### Bug Fixes

* Correctly generate and execute migrations.  Fixes #1 and #2.  Thanks to @davidsulc, @KungPaoChicken.

## Money_SQL v1.0.0

This is the changelog for Money_SQL v1.0.0 released on July 8th, 2019.

#### Enhancements

* Initial release.  Extracted from [ex_money](https://hex.pm/packages/ex_money)
