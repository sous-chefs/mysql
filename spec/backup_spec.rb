# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require_relative '../libraries/backup'

describe MysqlCookbook::Backup do
  around do |example|
    Dir.mktmpdir do |dir|
      @dir = File.realpath(dir)
      example.run
    end
  end

  def snapshot(date)
    described_class.new(@dir, 'app', date, 2)
  end

  it 'publishes private snapshots once and keeps unrelated files' do
    other = File.join(@dir, 'app-manual.sql')
    File.write(other, 'unmanaged')
    %w(20261220 20261221 20261222).each do |date|
      snapshot(date).create { |path| File.write(path, 'dump') }
    end
    expect(snapshot('20261222').current?).to be(true)
    expect(File.stat(snapshot('20261222').path).mode & 0o777).to eq(0o600)
    expect(File.read(other)).to eq('unmanaged')
    expect(File.exist?(snapshot('20261220').path)).to be(false)
    expect(File.exist?(snapshot('20261221').path)).to be(true)
    snapshot('20261222').create { raise 'must not overwrite' }
  end

  it 'publishes a private gzip snapshot and retains each format separately' do
    raw = snapshot('20261220')
    raw.create { |path| File.write(path, 'previous') }
    archives = %w(20261220 20261221).map do |date|
      backup = described_class.new(@dir, 'app', date, 1, gzip: true)
      backup.create { |path| File.write(path, 'CREATE TABLE events') }
      backup
    end
    first, last = archives
    expect(last.path).to end_with('.sql.gz')
    expect(File.stat(last.path).mode & 0o777).to eq(0o600)
    expect(Zlib::GzipReader.open(last.path, &:read)).to eq('CREATE TABLE events')
    expect(last.current?).to be(true)
    expect(File.exist?(first.path)).to be(false)
    expect(File.read(raw.path)).to eq('previous')
  end

  it 'refuses to prune older snapshots if the current archive is truncated' do
    previous = described_class.new(@dir, 'app', '20261220', 1, gzip: true)
    previous.create { |path| File.write(path, 'original') }
    latest = described_class.new(@dir, 'app', '20261221', 1, gzip: true)
    File.write(latest.path, File.binread(previous.path)[0...-4])
    expect { latest.create { raise 'must not overwrite' } }.to raise_error(Zlib::Error)
    expect(previous.current?).to be(false)
  end

  it 'rejects linked or shared destinations before pruning' do
    target = File.join(@dir, 'target')
    Dir.mkdir(target, 0o700)
    link = File.join(@dir, 'link')
    File.symlink(target, link)
    existing = File.join(target, 'chef-mysql-app-20261220.sql')
    File.write(existing, 'keep')
    expect { described_class.new(link, 'app', '20261223', 1).create { raise 'unexpected' } }.to raise_error(ArgumentError)
    File.chmod(0o777, target)
    expect { described_class.new(target, 'app', '20261223', 1).create { raise 'unexpected' } }.to raise_error(ArgumentError)
    expect(File.read(existing)).to eq('keep')
  end

  it 'cleans up incomplete dumps and preserves the previous backups' do
    %w(20261220 20261221).each { |date| snapshot(date).create { |path| File.write(path, 'ok') } }
    expect { snapshot('20261222').create { raise 'failed' } }.to raise_error('failed')
    expect { snapshot('20261222').create { |_| nil } }.to raise_error(/empty/)
    expect(Dir.children(@dir).length).to eq(2)
    expect(snapshot('20261222').current?).to be(false)
  end
end

describe 'mysql_backup table exclusions' do
  platform 'ubuntu', '24.04'
  step_into :mysql_backup
  recipe do
    mysql_backup 'reports' do
      directory_path '/var/backups/mysql'
      defaults_file '/root/mysql.cnf'
      exclude_tables %w(cache sessions cache)
      gzip true
    end
  end

  it 'passes one database-qualified argument per excluded table' do
    backup = instance_double(MysqlCookbook::Backup, current?: false, path: 'example.sql.gz')
    allow(MysqlCookbook::Backup).to receive(:new).with(anything, 'reports', anything, nil, gzip: true).and_return(backup)
    expect(backup).to receive(:create).and_yield('/tmp/example.sql')
    stubs_for_provider('mysql_backup[reports]') do |provider|
      expect(provider).to receive(:shell_out!).with('/usr/bin/mysqldump', '--defaults-file=/root/mysql.cnf', '--single-transaction',
                                                 '--result-file=/tmp/example.sql', '--ignore-table=reports.cache', '--ignore-table=reports.sessions',
                                                 'reports', timeout: 3600, sensitive: true)
    end
    chef_run
  end
end
