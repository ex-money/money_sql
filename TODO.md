# TODO

Work on `ex_money_sql` is tracked here. There are no open items; the 2.2.1 release makes the Ecto types work with ex_money 6.5.

## Done

* [x] **Ecto types on ex_money 6.5** — `equal?/3` accepts any term, `load/3` refuses a `NULL` currency, and CI tests the latest dependencies weekly. 2026-12-22, v2.2.1.

* [x] **Changeset errors for exception structs** — the Ecto casts return a changeset error instead of raising when `Money.new/3` or `Money.parse/2` return an exception struct. 2026-10-30, v2.2.0.
