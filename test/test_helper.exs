if System.get_env("MYSQL_HOST") do
  :ok = Money.SQL.MySQLRepo.setup()
  ExUnit.start()
else
  ExUnit.start(exclude: [:mysql])
end

{:ok, _pid} = Money.SQL.Repo.start_link()
:ok = Ecto.Adapters.SQL.Sandbox.mode(Money.SQL.Repo, :manual)

defmodule Money.SQL.RepoCase do
  use ExUnit.CaseTemplate

  using do
    quote do
      alias Money.SQL.Repo

      import Ecto
      import Ecto.Query
      import Money.SQL.RepoCase

      # and any other stuff
    end
  end

  setup tags do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Money.SQL.Repo)

    unless tags[:async] do
      Ecto.Adapters.SQL.Sandbox.mode(Money.SQL.Repo, {:shared, self()})
    end

    :ok
  end
end

defmodule Money.SQL.MySQLRepoCase do
  use ExUnit.CaseTemplate

  using do
    quote do
      alias Money.SQL.MySQLRepo, as: Repo
      alias Money.SQL.MySQLRepo.Organization

      import Ecto.Query

      @moduletag :mysql
    end
  end

  setup do
    Ecto.Adapters.SQL.Sandbox.checkout(Money.SQL.MySQLRepo)
  end
end
