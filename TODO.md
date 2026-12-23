# TODO

Work on `ex_money_sql` is tracked here.

## Open

* [ ] **Mixed currencies in the map adapters** — `sum/2` and `avg/1` of `Money.Ecto.Query.API.Map.Postgres` and `Money.Ecto.Query.API.Map.MySQL` return `nil` for more than one currency, where the composite type raises. The error is silent, and cannot be told from a sum of no rows.

* [ ] **`avg` in the map adapters** — `avg(field)` in a query is Ecto's own `avg/1`, which does not work on a JSON column, so the adapter's has to be called by its full name. On a composite column `avg(field)` works.

## Blocked

* [ ] **Selecting a long amount in MySQL** — `amount/1` in a `select` raises for 10,000 or more; then remove the note in `Money.Ecto.Query.API`. Blocked on a MyXQL release with [elixir-ecto/myxql#225](https://github.com/elixir-ecto/myxql/pull/225).

## Done

* [x] **Exact amounts in MySQL queries** — the MySQL query adapter uses `DECIMAL(65, 30)`, and its tests run on a MySQL server in CI. 2026-12-24, v2.4.0.

* [x] **Exact amounts in JSON columns** — `Money.Ecto.Map.Type`, `Money.SQL.JSON` and the Postgres map query adapter keep every digit, `nil` and the structs Ecto leaves in an embed. 2026-12-23, v2.3.1.

* [x] **localize_sql 2.x** — requires localize_sql 2.1 and ex_money 6.5, and the Ecto types refuse to save a money that could not be loaded. 2026-12-22, v2.3.0.

* [x] **Ecto types on ex_money 6.5** — `equal?/3` accepts any term, `load/3` refuses a `NULL` currency, and CI tests the latest dependencies weekly. 2026-12-22, v2.3.0.

* [x] **Changeset errors for exception structs** — the Ecto casts return a changeset error instead of raising when `Money.new/3` or `Money.parse/2` return an exception struct. 2026-10-30, v2.2.0.
