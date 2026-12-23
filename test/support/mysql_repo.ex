defmodule Money.SQL.MySQLRepo do
  @moduledoc false

  # The repo for the tests tagged `:mysql`, which run when `MYSQL_HOST`
  # is set. It is not one of the `:ecto_repos`, so the `test` alias does
  # not need a MySQL server.
  use Ecto.Repo,
    otp_app: :ex_money_sql,
    adapter: Ecto.Adapters.MyXQL

  alias Ecto.Adapters.MyXQL
  alias Ecto.Adapters.SQL.Sandbox

  defmodule CreateOrganizations do
    @moduledoc false
    use Ecto.Migration

    def change do
      create table(:organizations) do
        add(:name, :string)
        add(:payroll, :map)
      end
    end
  end

  defmodule Organization do
    @moduledoc false
    use Ecto.Schema

    schema "organizations" do
      field(:name, :string)
      field(:payroll, Money.Ecto.Map.Type)
    end
  end

  # Creates the database afresh and starts the repo on it.
  def setup do
    _ = MyXQL.storage_down(config())
    :ok = MyXQL.storage_up(config())
    {:ok, _pid} = start_link()
    :ok = Ecto.Migrator.up(__MODULE__, 1, CreateOrganizations, log: false)
    Sandbox.mode(__MODULE__, :manual)
  end
end
