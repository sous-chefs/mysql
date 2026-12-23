# mysql_database

Create or alter a schema's character set and collation, drop it, or run explicit SQL. Actions: `:create` (default), `:drop`, `:query`.

`database_name` defaults to the resource name. `encoding` defaults to `utf8`, and `collation` to `utf8_general_ci`; MySQL's `utf8mb3` aliases are normalised for idempotency. Prefer explicitly selecting `utf8mb4` for new applications. Existing contents are not converted by changing the schema defaults.

Connection properties are `host` (`localhost`), `port` (`3306`), `user` (`root`), sensitive `password`, and optional `socket`. Without a socket, the vendor client's normal host/socket selection applies. Use `local_instance` or an explicit socket for named instances. Optional TLS properties are `ssl_mode`, `ssl_ca`, `ssl_cert`, sensitive `ssl_key`. `instance` remains a compatibility property; it does not replace an explicit connection endpoint.

Create/drop compare structured server metadata. Identifiers and SQL literals are quoted independently. `sql` is sensitive and required for `:query`; it executes unchanged on every converge unless guarded. Add an application-specific guard when appropriate. SQL errors report an error number without exposing the query or credentials.

## SQL options

Setting `encoding 'utf8mb4'` without an explicit collation selects `utf8mb4_general_ci`.
Explicit collations take precedence. Existing table contents are unchanged.

Use `local_instance 'blue'` for the standard socket at `/run/mysql-blue/mysqld.sock`.
Explicit socket, host or port settings take precedence. Use `mysql_binary` to select a
vendor client outside /usr/bin/mysql and `query_timeout` to change the positive per-command
timeout in seconds (default 60).

The optional `skip_if_sql` guard skips a query when a read against the same database returns
at least one row. A row containing zero still counts. Failures stop the action.

```ruby
mysql_database 'reports' do
  local_instance 'blue'
  skip_if_sql "SHOW TABLES LIKE 'events'"
  sql 'CREATE TABLE events (id INT)'
  action :query
end
```

When local_instance is set, a port without a remote host or socket selects TCP on
127.0.0.1. The client would otherwise ignore the port when connecting over a local socket.

The connection defaults to localhost and port 3306. Unset host and port properties
return nil when inspected directly so explicit endpoints can take precedence.
