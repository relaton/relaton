module Relaton
  module Ansi
    # The ANSI catalogue. ANSI publishes none a machine can read
    # (webstore.ansi.org answers a script with a challenge), so every
    # lookup is a miss: `Db` then asks the co-publishers' flavors
    # (`Processor#copublishers`), which hold the ANSI-designated documents.
    module Bibliography
      module_function

      # @param code [String, Pubid::Ansi::Identifier]
      # @param date [String, nil] year
      # @param opts [Hash]
      # @return [nil]
      def get(code, date, opts)
        nil
      end
    end
  end
end
