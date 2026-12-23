# frozen_string_literal: true

module MysqlCookbook
  module ServiceSettings
    def self.directives(overrides)
      defaults = { TimeoutStartSec: '300', TimeoutStopSec: '300', LimitNOFILE: '65535' }
      overrides.each do |key, value|
        directive = defaults.keys.find { |name| name.to_s == key.to_s }
        raise ArgumentError, "Unsupported MySQL service override #{key}" unless directive
        raise ArgumentError, "#{key} must be a positive integer" unless value.to_s.match?(/\A[1-9]\d*\z/)
        defaults[directive] = value.to_s
      end
      defaults
    end

    def self.now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def self.ready?(timeout, interval)
      deadline = now + timeout
      loop do
        remaining = deadline - now
        return false unless remaining.positive?
        return true if yield [5, remaining].min
        remaining = deadline - now
        return false unless remaining.positive?
        sleep [interval, remaining].min
      end
    end
  end
end
