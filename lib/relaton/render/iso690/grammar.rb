# frozen_string_literal: true

require_relative "../../shareable"

module Relaton
  module Render
    module Iso690
      # ISO 690:2021 clause 8: the data elements of each type of
      # information resource, in the order the standard's tables give
      # them. This is the grammar both directions work over — a style
      # places the elements in this order (templates), and a reference
      # string is read back in it (Parser). An element the engine does
      # not yet model carries no slot; its row stays, as the charter.
      #
      # The date of citation closes every type that carries a network
      # location: 7.7 requires the date viewed to follow the link used,
      # wherever the type's table lists it.
      module Grammar
        Element = Struct.new(:name, :clause, :requirement, :slot,
                             keyword_init: true)

        REQUIRED = :required
        OPTIONAL = :optional
        # "Required if …" in the table's Status column
        CONDITIONAL = :conditional

        # rubocop:disable Layout/LineLength
        TABLES = Relaton::Shareable.deep_freeze({
          "monograph" => ["8.2", "Monographs", [
            ["Name of creator(s)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Medium designation", "7.5", CONDITIONAL, :medium],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Series title and number", "7.10", CONDITIONAL, :series],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Date of update/revision", "7.7", CONDITIONAL, :updated],
            ["Standard identifier (ISBN, etc.)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "component_part" => ["8.3", "Component parts within monographs", [
            ["Name of creator(s) (of the component part)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the component part", "7.3", REQUIRED, :title],
            ["Additional information for component part", "8.3", OPTIONAL, nil],
            ["In:", "7.4", REQUIRED, :component_part],
            ["Name of creator(s) (of the host item)", "7.2", REQUIRED, :component_part],
            ["Title of the host item", "7.3", REQUIRED, :component_part],
            ["Medium designation", "7.5", CONDITIONAL, :medium],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Subsidiary creator of the host item", "7.2", OPTIONAL, :contributor],
            ["Series title and number", "7.10", CONDITIONAL, :series],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Numeration (of volume, etc., containing the component part)", "7.9", REQUIRED, :extent],
            ["Range of page number(s) (of the component part)", "7.9", REQUIRED, :extent],
            ["Date of update/revision", "7.7", CONDITIONAL, :updated],
            ["Standard identifier (ISBN, etc.)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Network location and access (URL)", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "continuing" => ["8.4", "Continuing resources: the whole serial or an issue", [
            ["Title of the serial", "7.3", REQUIRED, :title],
            ["Medium designation", "7.5", CONDITIONAL, :medium],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Numeration", "7.9", CONDITIONAL, :extent],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Standard identifier (ISSN)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Network location and access", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "serial_part" => ["8.4", "Component parts within serials", [
            ["Name of creator(s) (of the cited component part)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of component part", "7.3", REQUIRED, :title],
            ["Additional information for component part", "8.4", OPTIONAL, nil],
            ["Title (key title, abbreviated key title) of the host serial", "7.3", REQUIRED, :component_part],
            ["Medium designation", "7.5", CONDITIONAL, :medium],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Numeration (of volume, etc., containing the component part)", "7.9", CONDITIONAL, :extent],
            ["Page number range (of the component part)", "7.9", CONDITIONAL, :extent],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Standard identifier (ISSN, etc.)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier (DOI, etc.)", "7.11", CONDITIONAL, :identifier],
            ["Network location and access", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            # 7.7: the date viewed follows the link used
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          # 8.10's NOTE makes the date the exception to the component-part
          # order, and its examples cite it last ("... Patentschrift
          # 608626. 1979-01-15."): the patent number precedes the date
          "patent" => ["8.10", "Patents", [
            ["Patent applicant(s)", "7.2", REQUIRED, :creator],
            ["Patent application country", "8.10", REQUIRED, nil],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Subsidiary creator (inventor)", "7.2", OPTIONAL, :contributor],
            ["Patent number", "8.10", CONDITIONAL, :identifier],
            ["Date of application", "7.7", CONDITIONAL, nil],
            ["Date of issuance", "7.7", CONDITIONAL, :date],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "report" => ["8.11", "Reports in series and similar information resources", [
            ["Name of creator(s)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of component part", "7.3", REQUIRED, :title],
            ["Additional information for component part", "7.15", OPTIONAL, nil],
            ["Medium designation", "7.5", CONDITIONAL, :medium],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Series title and number (the In: / title of the host serial rows)", "7.10", REQUIRED, :series],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Numeration (of volume, etc., containing the component part)", "7.9", REQUIRED, :extent],
            ["Page number range (of the component part)", "7.9", REQUIRED, :extent],
            ["Standard identifier", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Network location and access", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          # 8.11 "Standards": the reports order, with the designation
          # leading the title (8.11.1) and the standard's status or
          # category cited as additional information after it ("RFC 3979
          # ... [online]. Best Current Practice. S. BRADNER (ed.). 2005.")
          "standard" => ["8.11", "Standards", [
            ["Name of creator(s)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Designation and title of the standard", "7.3", REQUIRED, :title],
            ["Medium designation", "7.5", CONDITIONAL, :medium],
            ["Status or category of the standard", "8.11.1", OPTIONAL, :status],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Place and publisher", "7.8", CONDITIONAL, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Series title and number", "7.10", CONDITIONAL, :series],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Numeration", "7.9", CONDITIONAL, :extent],
            ["Standard identifier (ISSN, ISBN, DOI beside the designation)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "webdoc" => ["8.14", "Web sites and their component parts", [
            ["Name of creator(s) (of the cited resource)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Page title", "7.3", REQUIRED, :title],
            ["Web site title", "7.3", REQUIRED, :component_part],
            ["Version", "7.6", CONDITIONAL, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Place and publisher", "7.8", OPTIONAL, :production],
            ["Date of publication", "7.7", OPTIONAL, :date],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Date of update/revision", "7.7", CONDITIONAL, :updated],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Standard identifier", "7.11", CONDITIONAL, :identifier],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Archive location(s) (URI)", "8.14", OPTIONAL, nil],
            ["Archive date and time", "8.14", OPTIONAL, nil],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          # Types whose kinds the engine does not yet render (their wire
          # types fall to the online kind): the tables are the charter
          # for those kinds.
          "program" => ["8.5", "Computer programs, electronic databases and online services", [
            ["Name of creator(s) (of the cited resource)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Program title", "7.3", REQUIRED, :title],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition, version, revision", "7.6", OPTIONAL, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Copyright", "7.15", OPTIONAL, :rights],
            ["License", "7.15", OPTIONAL, :rights],
            ["Date of update/revision", "7.7", CONDITIONAL, :updated],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["System requirements", "8.5", OPTIONAL, nil],
            ["File size", "7.15", CONDITIONAL, :size],
            ["Date of citation", "7.7", CONDITIONAL, :access],
            ["Relationships", "7.14", CONDITIONAL, :relation],
          ]],
          "cartographic" => ["8.6", "Cartographic materials", [
            ["Name of creator(s) (of the cited resource)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Map series designation", "7.10", CONDITIONAL, :series],
            ["Subject area", "8.6", CONDITIONAL, nil],
            ["Scale", "8.6", CONDITIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Series title and number", "7.10", CONDITIONAL, :series],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Size", "7.15", CONDITIONAL, :size],
            ["Projection", "8.6", OPTIONAL, nil],
            ["Prime meridian", "8.6", OPTIONAL, nil],
            ["Reference systems (grids and navigational lattices)", "8.6", OPTIONAL, nil],
            ["Spectral characteristics", "8.6", OPTIONAL, nil],
            ["Terrain (relief) and colours", "8.6", OPTIONAL, nil],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Date of update/revision", "7.7", CONDITIONAL, :updated],
            ["Standard identifier (ISBN, etc.)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Date of citation", "7.7", CONDITIONAL, :access],
            ["Relationships", "7.14", CONDITIONAL, :relation],
          ]],
          "audiovisual" => ["8.7", "Audiovisual and music-related resources", [
            ["Name of creator(s) (of the cited resource)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Content, Medium and/or Carrier", "7.5", CONDITIONAL, :medium],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", REQUIRED, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Series title and number", "7.10", CONDITIONAL, :series],
            ["Place and publisher / distributor", "7.8", CONDITIONAL, :production],
            ["Date of publication", "7.7", CONDITIONAL, :date],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Date of restoration/revision", "7.7", CONDITIONAL, :updated],
            ["Standard identifier (ISAN, etc.)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Playback requirements", "8.7", OPTIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "graphic" => ["8.8", "Artistic works, performances and recordings of them", [
            ["Name of creator(s) (of the cited resource)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Medium designation", "7.5", CONDITIONAL, :medium],
            ["Size", "7.15", CONDITIONAL, :size],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Series title and number", "7.10", CONDITIONAL, :series],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Date of update/revision", "7.7", CONDITIONAL, :updated],
            ["Catalogue and catalogue number", "8.8", OPTIONAL, nil],
            ["Standard identifier", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "music" => ["8.9", "Music resources", [
            ["Name of creator(s) (of the cited resource)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title with opus number", "7.3", CONDITIONAL, :title],
            ["Media type", "7.5", CONDITIONAL, :medium],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Edition and version", "7.6", CONDITIONAL, :edition],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Series title and number", "7.10", CONDITIONAL, :series],
            ["Place and publisher", "7.8", REQUIRED, :production],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Rights metadata", "7.15", OPTIONAL, :rights],
            ["Date of update/revision", "7.7", CONDITIONAL, :updated],
            ["Standard identifier (ISRC, etc.)", "7.11", CONDITIONAL, :identifier],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "archival" => ["8.12", "Unpublished materials, including archival materials and manuscripts", [
            ["Name of creator(s)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Medium designation", "7.5", REQUIRED, :medium],
            ["Name of the fonds / collection", "8.12", CONDITIONAL, nil],
            ["Name and location of the host archive", "8.12", CONDITIONAL, :production],
            ["Date of publication", "7.7", CONDITIONAL, :date],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Network location and access", "7.12", CONDITIONAL, :location],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "dataset" => ["8.13", "Datasets and data repositories", [
            ["Name of creator(s)", "7.2", CONDITIONAL, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Edition and version", "7.6", OPTIONAL, :edition],
            ["Medium designation", "7.5", REQUIRED, :medium],
            ["Name of the host archive", "8.13", CONDITIONAL, :component_part],
            ["Date of publication", "7.7", REQUIRED, :date],
            ["Copyright", "7.15", OPTIONAL, :rights],
            ["License", "7.15", OPTIONAL, :rights],
            ["Data source", "8.13", OPTIONAL, nil],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", REQUIRED, :identifier],
            ["Usage instructions", "8.13", OPTIONAL, nil],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Data used", "8.13", CONDITIONAL, nil],
            ["Provenance", "8.13", OPTIONAL, nil],
            ["Location and access (URI)", "7.12", OPTIONAL, :location],
            ["File size", "7.15", CONDITIONAL, :size],
            ["Date of citation", "7.7", CONDITIONAL, :access],
          ]],
          "social" => ["8.15", "Social media posts", [
            ["Name of poster(s)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of posters' public identities", "7.2", OPTIONAL, :creator],
            ["Title of message", "7.3", REQUIRED, :title],
            ["Service name", "8.15", CONDITIONAL, :component_part],
            ["Medium designation", "7.5", REQUIRED, :medium],
            ["Date message was sent", "7.7", REQUIRED, :date],
            ["Time message was sent", "7.7", CONDITIONAL, nil],
            ["Creator of original content(s)", "7.2", CONDITIONAL, :contributor],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Distributor or online host", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Archive location(s) (URI)", "8.14", OPTIONAL, nil],
            ["Archive date and time", "8.14", OPTIONAL, nil],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Relationships", "7.14", CONDITIONAL, :relation],
            ["Date / time viewed", "7.7", REQUIRED, :access],
          ]],
          "unpublished" => ["8.16", "Unpublished works", [
            ["Name of creator(s)", "7.2", REQUIRED, :creator],
            ["Standard identifiers of creators' public identities", "7.2", OPTIONAL, :creator],
            ["Title of the item", "7.3", REQUIRED, :title],
            ["Subsidiary titles", "7.3", OPTIONAL, nil],
            ["Resource type", "7.5", REQUIRED, :medium],
            ["Subsidiary creator", "7.2", OPTIONAL, :contributor],
            ["Date of creation", "7.7", CONDITIONAL, :date],
            ["Service or host archive", "8.16", CONDITIONAL, :component_part],
            ["Physical location", "7.12", CONDITIONAL, nil],
            ["Persistent identifier", "7.11", CONDITIONAL, :identifier],
            ["Location and access (URI)", "7.12", CONDITIONAL, :location],
            ["Date of citation", "7.7", CONDITIONAL, :access],
            ["Relationships", "7.14", CONDITIONAL, :relation],
          ]],
        })
        # rubocop:enable Layout/LineLength

        class << self
          def kinds
            TABLES.keys
          end

          def clause_of(kind)
            TABLES.dig(kind.to_s, 0)
          end

          def title_of(kind)
            TABLES.dig(kind.to_s, 1)
          end

          # The table's elements in order
          def elements(kind)
            TABLES.fetch(kind.to_s)[2].map do |name, clause, requirement, slot|
              Element.new(name: name, clause: clause, requirement: requirement,
                          slot: slot)
            end
          end

          # The slots the engine renders for the kind, in the table's
          # order, each named once (a slot may serve adjacent rows: the
          # numeration and the pages, the standard and the persistent
          # identifier)
          def slots(kind)
            elements(kind).filter_map(&:slot).uniq
          end

          # The slots the engine renders for rows the table marks
          # Required
          def required_slots(kind)
            elements(kind).select { |e| e.requirement == REQUIRED }
              .filter_map(&:slot).uniq
          end

          # The clause 7 subclause an element of the kind renders by
          def clause_for(kind, slot)
            elements(kind).find { |e| e.slot == slot }&.clause
          end
        end
      end
    end
  end
end
