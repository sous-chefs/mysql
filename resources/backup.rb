# frozen_string_literal: true

require 'date'

provides :mysql_backup
unified_mode true

property :database, String, name_property: true, regex: /\A[\w][\w.-]*\z/
property :directory_path, String, required: true, regex: %r{\A/.+}
property :defaults_file, String, required: true, regex: %r{\A/.+}
property :snapshot_date, String, default: lazy { Time.now.utc.strftime('%Y%m%d') }, regex: /\A\d{8}\z/
property :retain, Integer, callbacks: { 'must be positive' => :positive?.to_proc }
property :gzip, [true, false], default: false
property :exclude_tables, Array, default: lazy { [] },
                                 callbacks: { 'must contain unqualified table names' => proc { |tables| tables.all? { |t| t.is_a?(String) && t.match?(/\A[\w-]+\z/) } } }
property :dump_binary, String, default: '/usr/bin/mysqldump'
property :timeout, Integer, default: 3600

action :create do
  Date.strptime(new_resource.snapshot_date, '%Y%m%d')
  directory new_resource.directory_path do
    recursive true
    mode '0700'
    owner 'root'
    group 'root'
    not_if { ::Dir.exist?(new_resource.directory_path) }
  end

  backup = MysqlCookbook::Backup.new(new_resource.directory_path, new_resource.database, new_resource.snapshot_date, new_resource.retain, gzip: new_resource.gzip)
  unless backup.current?
    converge_by "Back up #{new_resource.database} to #{backup.path}" do
      backup.create do |temporary|
        exclusions = new_resource.exclude_tables.uniq.map { |table| "--ignore-table=#{new_resource.database}.#{table}" }
        shell_out!(new_resource.dump_binary, "--defaults-file=#{new_resource.defaults_file}", '--single-transaction',
                   "--result-file=#{temporary}", *exclusions, new_resource.database, timeout: new_resource.timeout, sensitive: true)
      end
    end
  end
end
