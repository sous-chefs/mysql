# frozen_string_literal: true

require 'spec_helper'

describe 'configuration file lifecycle' do
  platform 'ubuntu', '24.04'
  step_into :mysql_client_config, :mysql_config

  recipe do
    mysql_client_config 'old' do
      action :delete
    end
    mysql_config 'app' do
      mode '0600'
      source 'hello.conf.erb'
      cookbook 'test'
    end
  end

  it 'deletes client files without options and applies custom server modes' do
    is_expected.to delete_file('/etc/mysql/conf.d/old.cnf')
    is_expected.to create_template('/etc/mysql/conf.d/app.cnf').with(mode: '0600')
  end

  it 'rejects unexpected path components for both resources' do
    %i(mysql_client_config mysql_config).each do |type|
      resource = Chef::Resource.resource_for_node(type, chef_run.node).new('test')
      expect { resource.config_name('../other') }.to raise_error(Chef::Exceptions::ValidationFailed)
    end
  end
end

describe 'mysql_service restart validation' do
  platform 'ubuntu', '24.04'
  step_into :mysql_service
  recipe do
    mysql_service 'reports' do
      validate_before_restart node['verify']
      action :restart
    end
  end

  before do
    stubs_for_provider('mysql_service[reports]') do |provider|
      allow(provider).to receive(:mysql_ready?).and_return(true)
      allow(provider).to receive(:shell_out!).with('/usr/sbin/mysqld', '--defaults-file=/etc/mysql-reports/my.cnf', '--validate-config', anything).and_raise('invalid config')
    end
  end

  context 'validation enabled' do
    default_attributes['verify'] = true
    it 'fails before restart' do
      expect { chef_run }.to raise_error(RuntimeError, /invalid config/)
    end
  end

  context 'validation disabled' do
    default_attributes['verify'] = false
    it { is_expected.to restart_service('mysql-reports') }
  end
end
