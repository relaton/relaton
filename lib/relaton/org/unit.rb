# frozen_string_literal: true

require "lutaml/model"

module Relaton
  module Org
    # The record of one organizational unit of a standards body
    # (relaton/relaton#661, relaton/relaton#669): what it is, how its body
    # identifies it, how it is named, what status it had and when, under which
    # parents, with which members, posts, liaisons and charter, what happened to
    # it, and where each of those facts was read. Every mutable fact carries the
    # interval it holds for, so one record keeps a unit's identity across a
    # renaming (BIPM's CCDS to CCTF), a merger (ITU-T's SG 9 and SG 16 into
    # SG 21) and a reparenting.
    #
    #   Relaton::Org::Unit.from_xml(File.read("cie-jtc-08.xml")).to_yaml
    #   unit.diagnostics   # the assignments no scheme supports
    #   unit.validate!     # the same, raised
    class Unit < Lutaml::Model::Serializable
      autoload :Validity, "relaton/org/unit/validity"
      autoload :UnitRef, "relaton/org/unit/unit_ref"
      autoload :Agent, "relaton/org/unit/agent"
      autoload :DocumentRef, "relaton/org/unit/document_ref"
      autoload :Source, "relaton/org/unit/source"
      autoload :Kind, "relaton/org/unit/kind"
      autoload :Identifier, "relaton/org/unit/identifier"
      autoload :Name, "relaton/org/unit/name"
      autoload :StatusAssignment, "relaton/org/unit/status_assignment"
      autoload :Parentage, "relaton/org/unit/parentage"
      autoload :Membership, "relaton/org/unit/membership"
      autoload :Post, "relaton/org/unit/post"
      autoload :Secretariat, "relaton/org/unit/secretariat"
      autoload :Liaison, "relaton/org/unit/liaison"
      autoload :Charter, "relaton/org/unit/charter"
      autoload :Scope, "relaton/org/unit/scope"
      autoload :Contact, "relaton/org/unit/contact"
      autoload :Event, "relaton/org/unit/event"
      autoload :Checks, "relaton/org/unit/checks"

      # A date as a body states it, at the precision it states it: a year, a
      # year and a month, a full date, or a full date with a time of day.
      DATE_PATTERN = /\A\d{4}(-\d{2}(-\d{2}(T\d{2}:\d{2}(:\d{2})?Z)?)?)?\z/

      include Checks

      attribute :id, :string
      attribute :sdo, Agent
      attribute :kind, Kind
      attribute :identifiers, Identifier, collection: true,
                                          initialize_empty: true
      attribute :names, Name, collection: true, initialize_empty: true
      attribute :abbreviations, Name, collection: true, initialize_empty: true
      attribute :status, StatusAssignment, collection: true,
                                           initialize_empty: true
      attribute :parents, Parentage, collection: true, initialize_empty: true
      attribute :members, Membership, collection: true, initialize_empty: true
      attribute :posts, Post, collection: true, initialize_empty: true
      attribute :secretariats, Secretariat, collection: true,
                                            initialize_empty: true
      attribute :liaisons, Liaison, collection: true, initialize_empty: true
      attribute :charter, Charter
      attribute :scope, Scope, collection: true, initialize_empty: true
      attribute :contacts, Contact, collection: true, initialize_empty: true
      attribute :events, Event, collection: true, initialize_empty: true
      attribute :sources, Source, collection: true, initialize_empty: true

      xml do
        root "unit"

        map_attribute "id", to: :id
        map_element "sdo", to: :sdo
        map_element "kind", to: :kind
        map_element "identifier", to: :identifiers
        map_element "name", to: :names
        map_element "abbreviation", to: :abbreviations
        map_element "status", to: :status
        map_element "parent", to: :parents
        map_element "membership", to: :members
        map_element "post", to: :posts
        map_element "secretariat", to: :secretariats
        map_element "liaison", to: :liaisons
        map_element "charter", to: :charter
        map_element "scope", to: :scope
        map_element "contact", to: :contacts
        map_element "event", to: :events
        map_element "source", to: :sources
      end

      key_value do
        map "id", to: :id
        map "sdo", to: :sdo
        map "kind", to: :kind
        map "identifiers", to: :identifiers
        map "names", to: :names
        map "abbreviations", to: :abbreviations
        map "status", to: :status
        map "parents", to: :parents
        map "members", to: :members
        map "posts", to: :posts
        map "secretariats", to: :secretariats
        map "liaisons", to: :liaisons
        map "charter", to: :charter
        map "scope", to: :scope
        map "contacts", to: :contacts
        map "events", to: :events
        map "sources", to: :sources
      end
    end
  end
end
