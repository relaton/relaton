# frozen_string_literal: true

module Relaton
  module Doi
    # The shared remote cache's key (relaton#910), mirrored from the server's
    # `canonicalizeRemoteKey` (relaton-api-js, `src/remote/keys.ts`).
    #
    # One logical entry per remote identity, however the caller spelled it:
    # `doi:10.1002/9781118653128`, `https://doi.org/10.1002/…`,
    # `http://dx.doi.org/10.1002/…` and the bare `10.1002/…` are one key
    # here, exactly as they are on the server — the request path this builds
    # names the entry the server holds, so a miss on one spelling is never
    # answered for another.
    #
    # The key is *not* the flavor's cache key. {Relaton::Doi.doi_of} gives the
    # identifier the agency APIs take, in the case it was printed in, and
    # `Pubid::Doi` keys the local store; this gives the identity the shared
    # cache is keyed by: a DOI is case-insensitive (DOI Handbook, "DOI name
    # syntax"), so `10.1002/Xyz` and `10.1002/xyz` are one entry there.
    module Key
      # The adapter namespace; a future remote adapter adds its own.
      NAMESPACE = "doi"

      # The longest identifier this key will hold. A real DOI is far shorter.
      IDENTIFIER_MAX = 512

      # `10.<4-9 digit registry directory>/<suffix>`, the suffix non-empty.
      DOI_RE = /\A10\.\d{4,9}\/\S+\z/i.freeze

      # The spellings a caller, a bibliography or a cache key may carry.
      URL_PREFIX_RE = %r{\Ahttps?://(?:dx\.)?doi\.org/}i.freeze
      SCHEME_PREFIX_RE = /\Adoi:/i.freeze

      # A DOI suffix may hold almost anything, but never whitespace or a
      # reserved URL character: those come from a truncated paste, not a DOI.
      UNSAFE_RE = /[\s<>"{}|^`\\]/

      module_function

      #
      # The bare DOI of any form a caller writes, lower-cased.
      #
      # A URL form ends at its query or fragment, and a directory-style
      # trailing slash is the URL's, not the identifier's. A `doi:` scheme is
      # dropped in any case, and `doi: 10.…` — a space after the colon — is
      # the same DOI as `doi:10.…`.
      #
      # @param input [String] the reference, a docid or a cache key
      # @return [String, nil] `10.1002/9781118653128`, or nil when the input
      #   is not a DOI
      #
      def doi_of(input)
        text = input.to_s.strip
        return nil if text.empty? || text.length > IDENTIFIER_MAX

        text = url_identifier(text) || text.sub(SCHEME_PREFIX_RE, "")
        # Neither `rstrip("/")` (a Ruby 4.0 argument; 3.4 takes none) nor a
        # `/+\z` pattern (an unanchored quantifier over a run of slashes is
        # quadratic on a caller's string -- CodeQL's polynomial-ReDoS rule):
        # drop the trailing slashes one at a time, from the end.
        text = text.strip
        text = text[0...-1] while text.end_with?("/")
        text = text.strip
        return nil if text.empty? || UNSAFE_RE.match?(text)
        return nil unless DOI_RE.match?(text)

        text.downcase
      end

      #
      # The canonical key of a reference, `<namespace>:<identifier>`.
      #
      # @param input [String] the reference, a docid or a cache key
      # @return [String, nil] `doi:10.1002/9781118653128`, or nil when the
      #   input is not a DOI (the ordinary dataset-key case)
      #
      def key(input)
        identifier = doi_of(input) or return
        "#{NAMESPACE}:#{identifier}"
      end

      # @return [String, nil] the identifier of a `doi.org` URL form, or nil
      #   when the input is not one
      def url_identifier(text)
        return unless URL_PREFIX_RE.match?(text)

        # After `https://`, the authority is not part of the identifier, and
        # neither is a query or a fragment.
        after_authority = text[(text.index("://") + 3)..].sub(%r{\A[^/]*/}, "")
        after_authority[/[^?#]*/]
      end
    end
  end
end
