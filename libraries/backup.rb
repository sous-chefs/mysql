# frozen_string_literal: true

require 'tempfile'

module MysqlCookbook
  class Backup
    attr_reader :path

    def initialize(directory, database, date, retain)
      @directory = File.expand_path(directory)
      @prefix = "chef-mysql-#{database}-"
      @path = File.join(@directory, "#{@prefix}#{date}.sql")
      @retain = retain
    end

    def current?
      return false unless File.exist?(@directory)
      verify_directory!
      File.file?(path) && !File.symlink?(path) && File.size?(path) && expired.empty?
    end

    def create
      verify_directory!
      unless File.exist?(path)
        Tempfile.create(['.mysql-', '.tmp'], @directory) do |tmp|
          tmp.close
          yield tmp.path
          raise 'Refusing to publish empty MySQL backup' unless File.size?(tmp.path)
          File.chmod(0600, tmp.path)
          File.link(tmp.path, path)
        end
      end
      raise 'Expected a nonempty regular snapshot' unless File.file?(path) && !File.symlink?(path) && File.size?(path)
      expired.each { |old| File.delete(old) }
    end

    private

    def verify_directory!
      stat = File.lstat(@directory)
      unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o077).zero? && File.realpath(@directory) == @directory
        raise ArgumentError, 'Expected a private backup directory owned by the Chef user without symlinks'
      end
    end

    def expired
      return [] unless @retain

      names = Dir.children(@directory).select { |name| name.match?(/\A#{Regexp.escape(@prefix)}\d{8}\.sql\z/) }
      names.sort.reverse.map { |name| File.join(@directory, name) }
           .select { |file| File.file?(file) && !File.symlink?(file) && file != path }
           .drop(@retain - 1)
    end
  end
end
