module Relaton
  module Gb
    class CCS < Bib::ICS
      xml { root "ccs" }

      # The CCS text comes from the Chinese CCS vocabulary (Cnccs). A code
      # that is also listed in the ISO ICS table — the GB portal prints an
      # ICS code in its CCS column for a few documents — takes the Isoics
      # description, the same text populate_text_from_isoics fills on
      # deserialization, so a record built with CCS.new(code:) serializes
      # like the one read back from YAML.
      def text
        val = @text
        return val if val && !val.empty?
        return nil unless code.is_a?(String) && !code.empty?

        Cnccs.fetch(code)&.description ||
          (Isoics.fetch(code)&.description if Bib::ICS.isoics_listed?(code))
      end

      # GB CCS codes (e.g. "L80") come from the Chinese CCS vocabulary
      # (Cnccs), not the ISO ICS table. The inherited
      # Bib::ICS#populate_text_from_isoics calls Isoics.fetch, whose
      # constructor printed `[isoics] code "…" not found in ICS list` to
      # stderr for every GB CCS code (relaton#977). Report a code that has
      # no ISO ICS entry as a Precono diagnostic (RELATON_GB_ISOICS)
      # instead of printing it; a code that is listed keeps the inherited
      # lookup. One diagnostic per code per object: the setter and the end
      # of XML deserialization both call this hook.
      def populate_text_from_isoics
        return unless code.is_a?(String) && !code.empty?
        return if @text.is_a?(String) && !@text.empty?

        if Bib::ICS.isoics_listed?(code)
          super
        elsif @isoics_report_code != code
          @isoics_report_code = code
          Relaton::Diagnostics.gb_isoics_not_found(code)
        end
      end
    end
  end
end
