# frozen_string_literal: true

property :mysql_binary, String, default: '/usr/bin/mysql', desired_state: false
property :query_timeout, Integer, default: 60, callbacks: { 'must be positive' => proc(&:positive?) }, desired_state: false
property :local_instance, String, regex: /\A[a-zA-Z0-9][a-zA-Z0-9_.-]*\z/, desired_state: false

def sql_endpoint(host, port, socket)
  return { host: host || 'localhost', port: port || 3306, socket: socket } unless local_instance

  if socket
    raise ArgumentError, 'Cannot combine a local socket and remote host' unless [nil, 'localhost'].include?(host)
  elsif port && [nil, 'localhost'].include?(host)
    # The vendor client ignores the port on a localhost socket connection.
    host = '127.0.0.1'
  elsif host.nil?
    socket = if local_instance == 'default'
               platform_family?('debian') ? '/run/mysqld/mysqld.sock' : '/run/mysql/mysqld.sock'
             else
               "/run/mysql-#{local_instance}/mysqld.sock"
             end
  end
  { host: host || 'localhost', port: port || 3306, socket: socket }
end
