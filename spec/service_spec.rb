# frozen_string_literal: true

require 'spec_helper'
require_relative '../libraries/service_settings'

describe MysqlCookbook::ServiceSettings do
  before do
    @time = 0.0
    allow(described_class).to receive(:now) { @time }
    allow(described_class).to receive(:sleep) { |duration| @time += duration }
  end

  it 'stops after the first successful probe' do
    responses = [false, true, false]
    expect(described_class.ready?(60, 0.5) { responses.shift }).to be(true)
    expect(responses).to eq([false])
    expect(@time).to eq(0.5)
  end

  it 'counts slow probes and caps the final probe to the remaining time' do
    limits = []
    result = described_class.ready?(7, 1) do |limit|
      limits << limit
      @time += limit
      false
    end
    expect(result).to be(false)
    expect(limits).to eq([5, 1])
    expect(@time).to eq(7)
  end

  it 'caps sleeping at the deadline and allows a longer startup when requested' do
    expect(described_class.ready?(1, 2) { false }).to be(false)
    expect(@time).to eq(1)
    expect(described_class.ready?(90, 5) { @time >= 75 }).to be(true)
    expect(@time).to eq(76)
  end

  it 'merges string or symbol settings independently for each instance' do
    expect(described_class.directives('LimitNOFILE' => 1234, TimeoutStartSec: 90)).to include(LimitNOFILE: '1234', TimeoutStartSec: '90')
    expect(described_class.directives({})).to include(LimitNOFILE: '65535', TimeoutStartSec: '300')
  end

  it 'protects instance identity and command lines from override' do
    expect { described_class.directives(ExecStart: 'other') }.to raise_error(ArgumentError)
    expect { described_class.directives(User: 'other') }.to raise_error(ArgumentError)
    expect { described_class.directives('LimitNOFILE' => "100\nUser=other") }.to raise_error(ArgumentError)
  end
end

describe 'mysql_service options' do
  platform 'ubuntu', '24.04'
  recipe do
    mysql_service 'primary' do
      action :nothing
    end
  end

  it 'defaults to sixty seconds and half-second intervals and rejects invalid settings' do
    instance = chef_run.find_resource(:mysql_service, 'primary')
    expect(instance.readiness_timeout).to eq(60)
    expect(instance.readiness_interval).to eq(0.5)
    expect(instance.systemd_overrides).to eq({})
    expect { instance.readiness_timeout(0) }.to raise_error(Chef::Exceptions::ValidationFailed)
    expect { instance.readiness_interval(-1) }.to raise_error(Chef::Exceptions::ValidationFailed)
    expect { instance.systemd_overrides(ExecStart: 'other') }.to raise_error(ArgumentError)
  end
end

describe 'mysql_service systemd units' do
  platform 'ubuntu', '24.04'
  step_into :mysql_service
  recipe do
    mysql_service 'reporting' do
      install_method 'none'
      mysqld_binary '/opt/chefspec-fixture/bin/mysqld'
      systemd_overrides 'LimitNOFILE' => 131072
    end
    mysql_service 'other' do
      install_method 'none'
      mysqld_binary '/opt/chefspec-fixture/bin/mysqld'
    end
  end

  it 'renders only the requested unit with the new limit' do
    allow_any_instance_of(Chef::Provider).to receive(:systemd?).and_return(true)
    first = chef_run.find_resource(:systemd_unit, 'mysql-reporting.service')
    other = chef_run.find_resource(:systemd_unit, 'mysql-other.service')
    expect(first.content[:Service][:LimitNOFILE]).to eq('131072')
    expect(other.content[:Service][:LimitNOFILE]).to eq('65535')
    expect(first.content[:Service][:ExecStart]).to include('--upgrade=NONE')
  end
end
