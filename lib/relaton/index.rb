# frozen_string_literal: true

require "yaml"
require_relative "ractor_support"
require "zip"
require "open-uri"
require_relative "logger"

require_relative "version"
require_relative "core/request_error"
require_relative "index/file_storage"
require_relative "index/config"
require_relative "index/util"
require_relative "index/pool"
require_relative "index/file_io"
require_relative "index/shard_source"
require_relative "index/sqlite_backend"
require_relative "index/type"

module Relaton
  module Index
    autoload :DatasetLock, "relaton/index/dataset_lock"
    autoload :Family, "relaton/index/family"

    class Error < StandardError; end

    class << self
      #
      # Proxy for Pool#type
      #
      def find_or_create(type, **args)
        pool.type(type, **args)
      end

      def close(type)
        pool.remove type
      end

      #
      # Create new index pool object or return existing. A non-main Ractor
      # cannot access the module's instance variable, so it gets its own
      # pool; the main Ractor keeps the process-wide memo.
      #
      # @return [Relaton::Index::Pool] index pool
      #
      def pool
        return Relaton::RactorSupport.fetch(:index_pool) { Pool.new } unless
          Relaton::RactorSupport.main_ractor?

        @pool ||= Pool.new
      end

      # Create new config object or return existing. A non-main Ractor
      # starts from its own default configuration; the main Ractor keeps
      # the process-wide memo.
      #
      # @return [Relaton::Index::Config] config object
      #
      def config
        return Relaton::RactorSupport.fetch(:index_config) { Config.new } unless
          Relaton::RactorSupport.main_ractor?

        @config ||= Config.new
      end

      #
      # Configure Relaton::Index
      #
      # @return [void]
      #
      def configure
        yield config
      end
    end
  end
end
