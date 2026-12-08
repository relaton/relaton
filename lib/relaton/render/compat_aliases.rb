# frozen_string_literal: true

module Relaton
  module Render
    # The ISO 690 render machinery lives under Relaton::Render::Iso690
    # since the relaton-render consolidation; these top-level constants
    # remain as aliases for the released flavours that extend them
    # (metanorma-iho, -gb, -bipm, -plateau). A subclass of an aliased
    # constant is a subclass of the Iso690 class, so a flavour keeps
    # loading and its extensions keep applying without a release; the
    # aliases go away once every flavour declares the new nesting.
    Element = Iso690::Element
    Elements = Iso690::Elements
    Fields = Iso690::Fields
    Grammar = Iso690::Grammar
    I18n = Iso690::I18n
    IndexRenderer = Iso690::IndexRenderer
    IdentifierKinds = Iso690::IdentifierKinds
    Kinds = Iso690::Kinds
    Parser = Iso690::Parser
    Punctuation = Iso690::Punctuation
    Renderer = Iso690::Renderer
    Rules = Iso690::Rules
    Style = Iso690::Style
    CslImport = Iso690::CslImport
    Template = Iso690::Template
  end
end
