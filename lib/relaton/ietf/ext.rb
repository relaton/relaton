require_relative "doctype"
require_relative "processing_instructions"

module Relaton
  module Ietf
    class Ext < Bib::Ext
      attribute :doctype, Doctype
      # The acronyms and the names of every area the IETF datatracker lists
      # (https://datatracker.ietf.org/api/v1/group/group/?type=area&format=json),
      # followed by the area names without the "Area" suffix that
      # grammar/relaton-ietf.rng lists and that records carry.
      attribute :area, :string, collection: true, values: %W[
        app art gen int ipng mgt ops ops-old osi rai rtg sap sec sub tsv usv wit
        Applications\sArea Applications\sand\sReal-Time\sArea General\sArea
        Internet\sArea IP:\sNext\sGeneration\sArea Network\sManagement\sArea
        Operational\sRequirements\sArea Operations\sand\sManagement\sArea
        OSI\sIntegration\sArea Real-time\sApplications\sand\sInfrastructure\sArea
        Routing\sArea Security\sArea Service\sApplications\sArea Sub-IP\sArea
        Transport\sArea User\sServices\sArea Web\sand\sInternet\sTransport
        Applications\sand\sReal-Time General Internet Operations\sand\sManagement
        Routing Security Transport
      ]
      attribute :stream, :string, values: %w[IAB IETF Independent IRTF Legacy Editorial]
      attribute :ipr, :string
      attribute :pi, ProcessingInstructions
      attribute :consensus, :string
      attribute :index_include, :string
      attribute :ipr_extract, :string
      attribute :sort_refs, :string
      attribute :sym_refs, :string
      attribute :toc_include, :string
      attribute :toc_depth, :string
      attribute :show_on_front_page, :string

      xml do
        map_element "area", to: :area
        map_element "stream", to: :stream
        map_element "ipr", to: :ipr
        map_element "pi", to: :pi
        map_element "consensus", to: :consensus
        map_element "indexInclude", to: :index_include
        map_element "iprExtract", to: :ipr_extract
        map_element "sortRefs", to: :sort_refs
        map_element "symRefs", to: :sym_refs
        map_element "tocInclude", to: :toc_include
        map_element "tocDepth", to: :toc_depth
        map_element "showOnFrontPage", to: :show_on_front_page
      end

      key_value do
        map_element "schema_version", to: :schema_version, render_default: true
        map_element "doctype", to: :doctype
        map_element "subdoctype", to: :subdoctype
        map_element "flavor", to: :flavor
        map_element "ics", to: :ics
        map_element "structuredidentifier", to: :structuredidentifier
        map_element "area", to: :area
        map_element "stream", to: :stream
        map_element "ipr", to: :ipr
        map_element "pi", to: :pi
        map_element "consensus", to: :consensus
        map_element "index_include", to: :index_include
        map_element "ipr_extract", to: :ipr_extract
        map_element "sort_refs", to: :sort_refs
        map_element "sym_refs", to: :sym_refs
        map_element "toc_include", to: :toc_include
        map_element "toc_depth", to: :toc_depth
        map_element "show_on_front_page", to: :show_on_front_page
      end

      def get_schema_version = Relaton.schema_versions["relaton-model-ietf"]
    end
  end
end
