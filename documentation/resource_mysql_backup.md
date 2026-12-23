# mysql_backup

Create a local SQL dump of a single database with the vendor mysqldump client.
Use a dedicated root-owned mode-0700 directory without symlinks and a private MySQL options file.
Install the client separately. For example, schedule this resource through a daily Chef run.

```ruby
mysql_backup 'reports' do
  directory_path '/var/backups/mysql/primary'
  defaults_file '/root/mysql-primary.cnf'
  retain 7
end
```

The database defaults to the resource name. Override it with `database`.
Use a different directory for each server. The default date is UTC today.
Set `snapshot_date` to YYYYMMDD to choose a different identifier.
The resource writes `chef-mysql-DATABASE-YYYYMMDD.sql` once per date.
New snapshots use mode 0600. An existing snapshot is never replaced.
Failed or empty dumps leave previous snapshots intact.

The default is to keep all snapshots. Set `retain` to a positive integer to keep
the selected snapshot and the most recent remaining dates up to that count.
Reserve the filename pattern for this resource. Retention deletes matching older files.
Test restores separately. Single-transaction dumps require transactional tables
for a consistent view and do not protect against concurrent schema changes.

Set `dump_binary` to override /usr/bin/mysqldump or `timeout` to change the
3600-second limit. Credentials belong in the options file.

## Compressed backups and exclusions

```ruby
mysql_backup 'reports' do
  directory_path '/var/backups/mysql/primary'
  defaults_file '/root/mysql-primary.cnf'
  gzip true
  exclude_tables %w(cache sessions)
  retain 7
end
```

Set `gzip true` to stream the completed dump into a private `.sql.gz` file.
Allow temporary space for both the SQL and compressed files. Chef reads the
gzip stream to verify its integrity before publication and on later converges.
A corrupt archive stops retention. This check does not test SQL restores.
Retention applies independently to compressed and uncompressed snapshots.

`exclude_tables` defaults to an empty list. Supply unqualified table names
using letters, digits, underscores or hyphens. Each named table is omitted
entirely, including its definition. Changing the list leaves an existing
snapshot for the selected date and format untouched.
