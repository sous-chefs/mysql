# frozen_string_literal: true

require 'date'

provides :mysql_backup
unified_mode true

property :database, String, name_property: true, regex: /\A[\w][\w.-]*\z/
property :directory_path, String, required: true, regex: %r{\A/.+}
property :defaults_file, String, required: true, regex: %r{\A/.+}
property :snapshot_date, String, default: lazy { Time.now.utc.strftime('%Y%m%d') }, regex: /\A\d{8}\z/
property :retain, Integer, callbacks: { 'must be positive' => :positive?.to_proc }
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

  backup = MysqlCookbook::Backup.new(new_resource.directory_path, new_resource.database, new_resource.snapshot_date, new_resource.retain)
  unless backup.current?
    converge_by "Back up #{new_resource.database} to #{backup.path}" do
      backup.create do |temporary|
        shell_out!(new_resource.dump_binary, "--defaults-file=#{new_resource.defaults_file}", '--single-transaction',
                   "--result-file=#{temporary}", new_resource.database, timeout: new_resource.timeout, sensitive: true)
      end
    end
  end
end
