# frozen_string_literal: true

require "yaml"
require_relative "context"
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
      # Create new index pool object or return existing. This Ractor's pool
      # (Relaton::Context): every Ractor gets its own.
      #
      # @return [Relaton::Index::Pool] index pool
      #
      def pool
        Relaton::Context.current.fetch(:index_pool) { Pool.new }
      end

      # Drop the pool; the next access builds a new one (the spec seam).
      def reset_pool!
        Relaton::Context.current.reset(:index_pool)
      end

      # This Ractor's configuration (Relaton::Context): every Ractor starts
      # from its own defaults unless it adopted a Context.seal snapshot.
      #
      # @return [Relaton::Index::Config] config object
      #
      def config
        Relaton::Context.current.fetch(:index_config) { Config.new }
      end

      # Drop the configuration; the next access builds it from the
      # defaults (the spec seam).
      def reset_configuration!
        Relaton::Context.current.reset(:index_config)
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
