# Query statistics for PgHero (/admin/pghero/queries). The server must also load the library at
# start-up (shared_preload_libraries=pg_stat_statements: docker-compose.yml, deploy/k8s/postgres.yaml);
# without that the extension exists but cannot be read, and PgHero says so instead of failing.
class EnablePgStatStatements < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pg_stat_statements"
  end
end
