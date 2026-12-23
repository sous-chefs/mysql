# frozen_string_literal: true

include_recipe node['mysql_test']['installation'] == 'package' ? 'test::repository' : 'test::binary'
include_recipe 'test::package_binary' if node['mysql_test']['installation'] == 'package'

cookbook_file '/root/mysql-test-diagnostics.rb' do
  source 'mysql_diagnostics.rb'
  mode '0700'
end

server_options = if node['mysql_test']['installation'] == 'package'
                   { 'basedir' => '/usr', 'plugin_dir' => platform_family?('debian') ? '/usr/lib/mysql/plugin' : '/usr/lib64/mysql/plugin', 'mysqlx' => 0 }
                 else
                   { 'basedir' => '/opt/mysql', 'mysqlx' => 0 }
                 end

mysql_service 'primary' do
  install_method 'none' unless node['mysql_test']['installation'] == 'package'
  mysqld_options server_options
  mysqld_binary '/opt/mysql-package/mysqld' if node['mysql_test']['installation'] == 'package'
  apparmor_mode 'validate'
  port 3307
  initial_root_password "Fixture-only-'quote\\slash!"
  bind_address '127.0.0.1'
  action [:create, :start]
end

mysql_service 'secondary' do
  install_method 'none'
  mysqld_options server_options
  mysqld_binary '/opt/mysql-package/mysqld' if node['mysql_test']['installation'] == 'package'
  apparmor_mode 'validate'
  run_user 'mysql_secondary'
  run_group 'mysql_secondary'
  port 3308
  initial_root_password "Secondary-'quote\\slash!\nline"
  bind_address '127.0.0.1'
  action [:create, :start]
end

mysql_database 'secondary_application' do
  local_instance 'secondary'
  password "Secondary-'quote\\slash!\nline"
  encoding 'utf8mb4'
  collation 'utf8mb4_0900_ai_ci'
end

mysql_client 'default' do
  only_if { node['mysql_test']['installation'] == 'package' }
end

mysql_database 'application' do
  local_instance 'primary'
  password "Fixture-only-'quote\\slash!"
  encoding 'utf8mb4'
end

mysql_database 'application events migration' do
  database_name 'application'
  local_instance 'primary'
  password "Fixture-only-'quote\\slash!"
  query_timeout 90
  skip_if_sql "SHOW TABLES LIKE 'events'"
  sql 'CREATE TABLE events (id INT)'
  action :query
end

mysql_user 'application' do
  password "Fixture-only-user-'quote\\slash!"
  local_instance 'primary'
  ctrl_password "Fixture-only-'quote\\slash!"
  action :create
end

mysql_user 'application grants' do
  username 'application'
  database_name 'application'
  privileges [:select, :insert]
  ctrl_socket '/run/mysql-primary/mysqld.sock'
  ctrl_password "Fixture-only-'quote\\slash!"
  action :grant
end

mysql_config 'primary' do
  config_name 'managed'
  instance 'primary'
  source 'hello.conf.erb'
  cookbook 'test'
end

file '/root/mysql-integration.cnf' do
  content "[client]\nuser=root\npassword=\"Fixture-only-'quote\\\\slash!\"\nsocket=/run/mysql-primary/mysqld.sock\n"
  mode '0600'
  sensitive true
end

mysql_client_config 'primary' do
  include_dir '/root/mysql-clients'
  options('client' => { 'user' => 'root', 'password' => "Fixture-only-'quote\\slash!", 'socket' => '/run/mysql-primary/mysqld.sock' })
end

mysql_client_config 'default-client-options' do
  instance 'primary'
  options('client' => { 'user' => 'root', 'password' => "Fixture-only-'quote\\slash!", 'socket' => '/run/mysql-primary/mysqld.sock' })
  notifies :restart, 'mysql_service[primary]', :immediately
end

mysql_backup 'application' do
  directory_path '/var/backups/mysql-test'
  defaults_file '/root/mysql-integration.cnf'
  dump_binary '/opt/mysql/bin/mysqldump' unless node['mysql_test']['installation'] == 'package'
  snapshot_date '20261223'
  retain 2
end
