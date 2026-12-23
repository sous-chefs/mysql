# frozen_string_literal: true

provides :mysql_database
unified_mode true

use '_partial/_sql'

property :database_name, String, name_property: true
property :host, [String, nil], desired_state: false
property :port, [Integer, nil], desired_state: false
property :user, [String, nil], default: 'root', desired_state: false
property :socket, [String, nil], desired_state: false
property :password, [String, nil], sensitive: true, desired_state: false
property :encoding, String, default: 'utf8'
property :collation, String, default: lazy { encoding == 'utf8mb4' ? 'utf8mb4_general_ci' : 'utf8_general_ci' }
property :skip_if_sql, String, sensitive: true, desired_state: false
property :sql, String, sensitive: true
property :instance, String, default: 'default'
property :ssl_mode, String, desired_state: false
property :ssl_ca, String, desired_state: false
property :ssl_cert, String, desired_state: false
property :ssl_key, String, sensitive: true, desired_state: false

action :create do
  charset = new_resource.encoding == 'utf8' ? 'utf8mb3' : new_resource.encoding
  collation = new_resource.collation.sub(/^utf8_/, 'utf8mb3_')
  current = client.query("SELECT DEFAULT_CHARACTER_SET_NAME AS encoding, DEFAULT_COLLATION_NAME AS collation FROM information_schema.SCHEMATA WHERE SCHEMA_NAME=#{quote(new_resource.database_name)}").first
  unless current && current['encoding'] == charset && current['collation'] == collation
    converge_by "Configure database #{new_resource.database_name}" do
      statement = current ? 'ALTER DATABASE' : 'CREATE DATABASE'
      client.query("#{statement} #{identifier(new_resource.database_name)} CHARACTER SET #{identifier(charset)} COLLATE #{identifier(collation)}")
    end
  end
end

action :drop do
  unless client.query("SELECT SCHEMA_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME=#{quote(new_resource.database_name)}").empty?
    converge_by "Drop database #{new_resource.database_name}" do
      client.query("DROP DATABASE #{identifier(new_resource.database_name)}")
    end
  end
end

action :query do
  raise ArgumentError, 'sql is required for action :query' unless new_resource.sql
  next if new_resource.skip_if_sql && !client.query(new_resource.skip_if_sql, database: new_resource.database_name).empty?

  converge_by "Execute SQL in database #{new_resource.database_name}" do
    client.execute(new_resource.sql, database: new_resource.database_name)
  end
end

action_class do
  def client
    @client ||= MysqlCookbook::SqlClient.new({ **new_resource.sql_endpoint(new_resource.host, new_resource.port, new_resource.socket), user: new_resource.user, password: new_resource.password, ssl_mode: new_resource.ssl_mode, ssl_ca: new_resource.ssl_ca, ssl_cert: new_resource.ssl_cert, ssl_key: new_resource.ssl_key }, binary: new_resource.mysql_binary, timeout: new_resource.query_timeout)
  end

  def quote(value)
    MysqlCookbook::SqlClient.quote(value)
  end

  def identifier(value)
    MysqlCookbook::SqlClient.identifier(value)
  end
end
