# frozen_string_literal: true

module Relaton
  module Core
    # Query-string and HTML escaping without the CGI library (relaton#902):
    # CGI's EscapeExt reads the class variable @@accept_charset, which a
    # non-main Ractor cannot access. These reproduce the CGI forms the gem
    # used: `escape` leaves A-Za-z0-9_.-~ unescaped (a space becomes `+`),
    # and `unescape_html` expands the five named entities CGI knows plus
    # numeric character references.
    module Escape
      extend self

      UNESCAPED = /[^ a-zA-Z0-9_.\-~]+/.freeze
      HTML_ESCAPES = {
        "&" => "&amp;", "<" => "&lt;", ">" => "&gt;",
        '"' => "&quot;", "'" => "&#39;"
      }.freeze
      HTML_UNESCAPES = {
        "amp" => "&", "lt" => "<", "gt" => ">", "quot" => '"', "apos" => "'"
      }.freeze
      HTML_ENTITY = /&(?:#x([0-9a-fA-F]+)|#(\d+)|(amp|lt|gt|quot|apos));/.freeze

      # @param string [String, nil]
      # @return [String]
      def escape(string)
        string.to_s.gsub(UNESCAPED) do |chunk|
          chunk.bytes.map { |b| format("%%%02X", b) }.join
        end.tr(" ", "+")
      end

      # @param string [String, nil]
      # @return [String]
      def unescape(string)
        str = string.to_s
        str.b.tr("+", " ").gsub(/%([0-9a-fA-F]{2})/) { $1.hex.chr }
           .force_encoding(str.encoding)
      end

      # @param string [String, nil]
      # @return [String]
      def escape_html(string)
        string.to_s.gsub(/[&<>"']/, HTML_ESCAPES)
      end

      # @param string [String, nil]
      # @return [String]
      def unescape_html(string)
        string.to_s.gsub(HTML_ENTITY) do
          if $1 then [$1.hex].pack("U")
          elsif $2 then [$2.to_i].pack("U")
          else HTML_UNESCAPES[$3]
          end
        end
      end
    end
  end
end
