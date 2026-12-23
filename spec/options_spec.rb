# frozen_string_literal: true

require 'spec_helper'
require_relative '../libraries/sql_client'

describe 'SQL resource options' do
  platform 'ubuntu', '24.04'
  step_into :mysql_database, :mysql_user
  let(:client) { instance_double(MysqlCookbook::SqlClient) }

  context 'when managing schema defaults' do
    recipe do
      mysql_database 'reports' do
        encoding 'utf8mb4'
        local_instance 'blue'
        host
        port
        mysql_binary '/opt/bin/mysql'
        query_timeout 95
      end
    end
    it 'chooses a compatible collation and passes the selected endpoint' do
      expect(MysqlCookbook::SqlClient).to receive(:new).with(hash_including(socket: '/run/mysql-blue/mysqld.sock'), binary: '/opt/bin/mysql', timeout: 95).and_return(client)
      expect(client).to receive(:query).with(/SELECT DEFAULT/).and_return([])
      expect(client).to receive(:query).with(/CHARACTER SET `utf8mb4` COLLATE `utf8mb4_general_ci`/)
      chef_run
    end
  end

  context 'when the schema is already present' do
    recipe do
      mysql_database 'reports' do
        encoding 'utf8mb4'
        collation 'utf8mb4_bin'
        local_instance 'blue'
        socket '/tmp/custom.sock'
      end
    end
    it 'preserves explicit sockets and collation without an ALTER' do
      expect(MysqlCookbook::SqlClient).to receive(:new).with(hash_including(socket: '/tmp/custom.sock'), binary: '/usr/bin/mysql', timeout: 60).and_return(client)
      expect(client).to receive(:query).once.and_return([{ 'encoding' => 'utf8mb4', 'collation' => 'utf8mb4_bin' }])
      chef_run
    end
  end

  context 'when managing accounts with a remote endpoint' do
    recipe do
      mysql_user 'obsolete' do
        mysql_binary '/opt/mysql'
        query_timeout 22
        local_instance 'blue'
        ctrl_host 'db.example.org'
        action :drop
      end
    end
    it 'keeps the remote endpoint without a local socket' do
      expect(MysqlCookbook::SqlClient).to receive(:new).with(hash_including(host: 'db.example.org', socket: nil), binary: '/opt/mysql', timeout: 22).and_return(client)
      allow(client).to receive(:query).and_return([])
      chef_run
    end
  end

  context 'with explicit ports on local instances' do
    recipe do
      mysql_database 'reports' do
        local_instance 'blue'
        port 3310
        action :drop
      end
      mysql_user 'obsolete' do
        local_instance 'green'
        ctrl_port 3320
        action :drop
      end
    end

    it 'forces TCP so the vendor client respects each port' do
      [3310, 3320].each do |port|
        expect(MysqlCookbook::SqlClient).to receive(:new).with(hash_including(host: '127.0.0.1', port: port, socket: nil), anything).and_return(client)
      end
      allow(client).to receive(:query).and_return([])
      chef_run
    end
  end

  context 'when running guarded SQL' do
    recipe do
      %w(first second).each do |phase|
        mysql_database phase do
          database_name 'reports'
          action :query
          sql 'CREATE TABLE events (id INT)'
          skip_if_sql 'SHOW TABLES LIKE "events"'
        end
      end
    end
    it 'executes once across two declarations' do
      allow(MysqlCookbook::SqlClient).to receive(:new).and_return(client)
      expect(client).to receive(:query).with('SHOW TABLES LIKE "events"', database: 'reports').twice.and_return([], [{ 'name' => 'events' }])
      expect(client).to receive(:execute).with('CREATE TABLE events (id INT)', database: 'reports').once
      chef_run
    end
  end
end
