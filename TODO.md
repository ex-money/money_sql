# TODO

Work on `ex_money_sql` is tracked here. There are no open items; the 2.3.0 release moves the library onto localize_sql 2.1 and ex_money 6.5.

## Done

* [x] **localize_sql 2.x** — requires localize_sql 2.1 and ex_money 6.5, and the Ecto types refuse to save a money that could not be loaded. 2026-12-22, v2.3.0.

* [x] **Ecto types on ex_money 6.5** — `equal?/3` accepts any term, `load/3` refuses a `NULL` currency, and CI tests the latest dependencies weekly. 2026-12-22, v2.3.0.

* [x] **Changeset errors for exception structs** — the Ecto casts return a changeset error instead of raising when `Money.new/3` or `Money.parse/2` return an exception struct. 2026-10-30, v2.2.0.
