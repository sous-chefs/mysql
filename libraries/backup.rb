# frozen_string_literal: true

require 'tempfile'
require 'zlib'

module MysqlCookbook
  class Backup
    attr_reader :path

    def initialize(directory, database, date, retain, gzip: false)
      @directory = File.expand_path(directory)
      @prefix = "chef-mysql-#{database}-"
      @extension = gzip ? '.sql.gz' : '.sql'
      @gzip = gzip
      @path = File.join(@directory, "#{@prefix}#{date}#{@extension}")
      @retain = retain
    end

    def current?
      return false unless File.exist?(@directory)
      verify_directory!
      valid_snapshot? && expired.empty?
    end

    def create
      verify_directory!
      unless File.exist?(path)
        Tempfile.create(['.mysql-', '.tmp'], @directory) do |tmp|
          tmp.close
          yield tmp.path
          raise 'Refusing to publish empty MySQL backup' unless File.size?(tmp.path)
          File.chmod(0600, tmp.path)
          if @gzip
            publish_gzip(tmp.path)
          else
            File.link(tmp.path, path)
          end
        end
      end
      raise 'Expected a nonempty regular snapshot' unless valid_snapshot?
      expired.each { |old| File.delete(old) }
    end

    private

    def valid_snapshot?
      return false unless File.file?(path) && !File.symlink?(path) && File.size?(path)
      return true unless @gzip

      verify_gzip(path)
    end

    def verify_gzip(file)
      Zlib::GzipReader.open(file) do |input|
        bytes = IO.copy_stream(input, File::NULL)
        raise 'Empty gzip snapshot' if bytes.zero?
      end
      true
    end

    def publish_gzip(source)
      Tempfile.create(['.mysql-', '.gz'], @directory) do |output|
        Zlib::GzipWriter.wrap(output) do |gzip|
          IO.copy_stream(source, gzip)
        end
        verify_gzip(output.path)
        File.link(output.path, path)
      end
    end

    def verify_directory!
      stat = File.lstat(@directory)
      unless stat.directory? && stat.uid == Process.euid && (stat.mode & 0o077).zero? && File.realpath(@directory) == @directory
        raise ArgumentError, 'Expected a private backup directory owned by the Chef user without symlinks'
      end
    end

    def expired
      return [] unless @retain

      names = Dir.children(@directory).select { |name| name.match?(/\A#{Regexp.escape(@prefix)}\d{8}#{Regexp.escape(@extension)}\z/) }
      names.sort.reverse.map { |name| File.join(@directory, name) }
           .select { |file| File.file?(file) && !File.symlink?(file) && file != path }
           .drop(@retain - 1)
    end
  end
end
