require "csv"
require_relative "../../core/http_agent"
require_relative "../../context"

module Relaton
  module Ccsds
    class IsoReferences
      # Per-Ractor: a process-global Singleton raises Ractor::IsolationError
      # in a non-main Ractor; each Ractor builds its own copy
      # (Relaton::Context).
      def self.instance
        Relaton::Context.current.fetch(:ccsds_iso_references) { new }
      end

      ISO_CSV_URL = "https://isopublicstorageprod.blob.core.windows.net/opendata/_latest"\
                    "/iso_deliverables_metadata/csv/iso_deliverables_metadata.csv".freeze

      def [](key)
        data[key]
      end

      private

      def data
        @data ||= begin
          csv = Relaton::Core::HttpAgent.new.get(ISO_CSV_URL).body
          rows = CSV.parse(csv, headers: true)
          rows.each_with_object({}) do |row, h|
            h[row["id"]] = row["reference"]
          end
        end
      end
    end
  end
end
