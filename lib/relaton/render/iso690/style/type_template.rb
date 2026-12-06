# frozen_string_literal: true

module Relaton
  module Render
    module Iso690
      class Style
        # TypeTemplate: the template variant for one bibliographic item
        # type, selected by data lookup (relaton-models TypeTemplate).
        class TypeTemplate < Lutaml::Model::Serializable
          attribute :type, :string
          attribute :template, :string
          attribute :series, :string
          attribute :title, :string
          # Per-slot form overrides for the production and the
          # authorizer: wrappers over the element's own render, so a
          # kind can carry its slot's separator in the form
          # (", {{production}}" over the engine's ". " glue)
          attribute :production, :string
          attribute :authorizer, :string
          attribute :home, :boolean
          attribute :fallbacks, :hash, default: -> { {} }
          # The short-cite template for this kind; absent falls back to
          # the reference template in short mode
          attribute :short, :string
          # Render the style's no_place label when the publisher has no
          # place (the book-family templates of some flavors)
          attribute :no_place, :boolean
          # The creator a kind takes when the record names none: the
          # tables of maps, programs, archives and datasets require a
          # creator, and the organisation behind the resource is its
          # publisher in the data (publisher_name | publisher_abbrev)
          attribute :creator_fallback, :string

          key_value do
            map "type", to: :type
            map "template", to: :template
            map "series", to: :series
            map "title", to: :title
            map "production", to: :production
            map "authorizer", to: :authorizer
            map "home", to: :home
            map "fallbacks", to: :fallbacks
            map "short", to: :short
            map "noPlace", to: :no_place
            map "creatorFallback", to: :creator_fallback
          end
        end
      end
    end
  end
end
