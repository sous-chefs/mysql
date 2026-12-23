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
