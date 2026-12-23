defmodule Mix.Tasks.Money.Gen.PostgresTest do
  # The tasks are sent to a temporary directory by the repo's configuration,
  # which is global.
  use Money.SQL.RepoCase, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Money.Gen.Postgres

  # In the order in which they are run.
  @tasks [
    {Postgres.MoneyWithCurrency, "add_money_with_currency_type_to_postgres"},
    {Postgres.SumFunction, "add_postgres_money_sum_function"},
    {Postgres.AvgFunction, "add_postgres_money_avg_function"},
    {Postgres.PlusOperator, "add_postgres_money_plus_operator"},
    {Postgres.MinMaxFunctions, "add_postgres_money_minmax_functions"}
  ]

  @moduletag :tmp_dir

  setup %{tmp_dir: directory} do
    config = Application.fetch_env!(:ex_money_sql, Repo)
    priv = Path.relative_to_cwd(directory)

    Application.put_env(:ex_money_sql, Repo, Keyword.put(config, :priv, priv))
    on_exit(fn -> Application.put_env(:ex_money_sql, Repo, config) end)
  end

  for {task, name} <- @tasks do
    test "#{inspect(task)} writes one timestamped migration", %{tmp_dir: directory} do
      file = generate(unquote(task), unquote(name), directory)

      assert Path.basename(file) =~ ~r/^\d{14}_#{unquote(name)}\.exs$/
      assert [^file] = Path.wildcard(Path.join(directory, "**/*.exs"))

      assert File.read!(file) =~
               "defmodule Money.SQL.Repo.Migrations.#{Macro.camelize(unquote(name))}"
    end
  end

  # The sandbox undoes all of this when the test ends. Results are read as
  # text since Postgrex knows the type by the identity it had before.
  test "the migrations build a working database and undo it", %{tmp_dir: directory} do
    migrations = for {task, name} <- @tasks, do: compile(generate(task, name, directory), name)

    installed = objects()
    Repo.query!("DROP TABLE organizations")

    for migration <- Enum.reverse(migrations) do
      run(migration, :down)
    end

    assert objects() == []

    for migration <- migrations do
      run(migration, :up)
    end

    assert objects() == installed
    assert length(installed) > length(@tasks)

    long = "1033.33333333333333333333333333333333"

    assert aggregate("sum(m)", [long, "0.00000000000000000000000000000001"]) ==
             "(USD,1033.33333333333333333333333333333334)"

    assert aggregate("min(m)", [long, "1033.4"]) == "(USD,#{long})"
    assert aggregate("max(m)", [long, "1033.3"]) == "(USD,#{long})"
    assert aggregate("max(m + m)", ["0.5"]) == "(USD,1.0)"
    assert "(USD,1.5" <> _zeros = aggregate("avg(m)", ["1", "2"])
  end

  defp generate(task, name, directory) do
    capture_io(fn -> task.run(["-r", inspect(Repo)]) end)
    [file] = Path.wildcard(Path.join(directory, "migrations/*_#{name}.exs"))
    file
  end

  # The migration the suite itself ran may be loaded under the same name.
  defp compile(file, name) do
    module = Module.concat([Repo, Migrations, Macro.camelize(name)])
    :code.purge(module)
    :code.delete(module)

    assert [{^module, _binary}] = Code.compile_file(file)
    module
  end

  defp run(migration, direction) do
    options = [log: false, log_migrations_sql: false]

    Ecto.Migration.Runner.run(
      Repo,
      Repo.config(),
      1,
      migration,
      :forward,
      direction,
      direction,
      options
    )
  end

  defp aggregate(expression, amounts) do
    rows = Enum.map_join(amounts, ", ", &"(ROW('USD', #{&1})::money_with_currency)")

    %{rows: [[result]]} =
      Repo.query!("SELECT (#{expression})::text FROM (VALUES #{rows}) AS t(m)")

    result
  end

  # The type and every function, aggregate and operator that handles it.
  defp objects do
    %{rows: rows} =
      Repo.query!("""
      SELECT typname::text FROM pg_type
      WHERE typname LIKE 'money\\_%' AND typnamespace = 'public'::regnamespace
      UNION ALL
      SELECT oid::regprocedure::text FROM pg_proc
      WHERE oid::regprocedure::text LIKE '%money%' AND pronamespace = 'public'::regnamespace
      UNION ALL
      SELECT oid::regoperator::text FROM pg_operator
      WHERE oid::regoperator::text LIKE '%money%' AND oprnamespace = 'public'::regnamespace
      ORDER BY 1
      """)

    rows
  end
end
