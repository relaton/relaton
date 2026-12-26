# frozen_string_literal: true

require "net/http"
require "moxml"
require_relative "moxml_document_order"
require "stringio"
require "uri"
require "zlib"

module Relaton
  module Core
    # The online scrapers' HTTP + HTML layer (relaton#861): a small Net::HTTP
    # client behind the agent interface the scraper code used to get from
    # Mechanize, and a page that parses the HTML into a Moxml document and
    # answers the Nokogiri-style queries the code is written against
    # (`at_xpath`, `xpath`, `search`, `at`, `text`, `[]`).
    #
    # Mechanize was the gem's only path to Nokogiri; the XML stack is Moxml.
    class HttpError < StandardError
      # @return [String, nil] the HTTP status code ("404"); nil for a
      #   transport problem (connection, timeout, redirect loop)
      attr_reader :response_code
      # @return [HttpPage, nil] the response page, when there was one
      attr_reader :page

      def initialize(response_code = nil, page = nil, message = nil)
        @response_code = response_code&.to_s
        @page = page
        super(message || (response_code ? "HTTP #{response_code}" : "request failed"))
      end
    end

    # A fetched HTML page: the body, the final URI and the response headers
    # (lower-case keys), with the document parsed on first query.
    class HttpPage
      # @return [String]
      attr_reader :body
      # @return [URI::Generic, nil]
      attr_reader :uri
      # @return [Hash{String => String}] lower-case header names
      attr_reader :response
      # @return [String] the HTTP status code ("200", "304", ...)
      attr_reader :status

      # @param body [String]
      # @param uri [URI::Generic, String, nil]
      # @param status [String, Integer]
      # @param response [Hash]
      def initialize(body, uri: nil, status: 200, response: {})
        @body = body.to_s
        @uri = uri.is_a?(String) ? URI.parse(uri) : uri
        @status = status.to_s
        @response = response
      end

      # @return [String] the HTTP status code
      def code = status

      # @return [Moxml::Document]
      def document
        @document ||= Moxml.new.parse_html(body)
      end
      alias parser document

      def xpath(expr, ns = nil) ordered(document.xpath(expr, ns)) end

      def at_xpath(expr, ns = nil) first_of(xpath(expr, ns)) end

      def search(expr, ns = nil) ordered(document.search(expr, ns)) end

      def css(expr) ordered(document.css(expr)) end
      def at_css(expr) first_of(css(expr)) end

      # Nokogiri's #at takes either an XPath expression or a CSS selector.
      def at(expr, ns = nil) at_xpath(expr, ns) end

      def text = document.text
      def content = body

      private

      # Moxml 0.6.64 returns this page's multi-step XPath result in reverse
      # document order (the compiler's document_order pass misses that
      # path); Nokogiri's was document order. Re-sort every node-set;
      # scalars (count(), string()) pass through.
      def ordered(result)
        result.respond_to?(:document_order) ? result.document_order : result
      end

      def first_of(result)
        result.respond_to?(:first) ? result.first : result
      end
    end

    # A Net::HTTP-backed agent with the option surface the scrapers used
    # (`user_agent_alias`, `user_agent`, `request_headers`, `open_timeout`,
    # `read_timeout`). Redirects are followed up to MAX_REDIRECTS; a non-2xx
    # final answer raises HttpError carrying the page.
    class HttpAgent
      # Browser User-Agent strings the scrapers ask for by alias.
      USER_AGENTS = {
        "Mac Safari" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                        "AppleWebKit/605.1.15 (KHTML, like Gecko) " \
                        "Version/17.0 Safari/605.1.15",
        "Mac Firefox" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 15.8; rv:160.0) " \
                         "Gecko/20100101 Firefox/160.0",
        "Linux Firefox" => "Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:160.0) " \
                           "Gecko/20100101 Firefox/160.0",
        "Windows Chrome" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) " \
                            "AppleWebKit/537.36 (KHTML, like Gecko) " \
                            "Chrome/157.0.0.0 Safari/537.36",
        "Windows Edge" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) " \
                          "AppleWebKit/537.36 (KHTML, like Gecko) " \
                          "Chrome/157.0.0.0 Safari/537.36 Edg/157.0.4341.60",
      }.freeze

      REDIRECT_CODES = [301, 302, 303, 307, 308].freeze
      MAX_REDIRECTS = 10

      attr_accessor :open_timeout, :read_timeout, :user_agent_alias
      attr_reader :request_headers

      # A fresh agent carries no cookies (relaton#931). Mechanize kept a jar,
      # so a request after an answer that set a session cookie stayed in that
      # session; the Net::HTTP client that replaced it did not, and any flavor
      # whose server keeps the list in a server-side session answered an empty
      # one (JIS Webdesk, relaton#927).
      def initialize
        @request_headers = {}
        @open_timeout = nil
        @read_timeout = nil
        @user_agent = nil
        @cookies = {}
        yield self if block_given?
      end

      # @param value [String] a User-Agent string
      def user_agent=(value)
        @user_agent = value
      end

      # @return [String, nil] the UA string: the explicit one, the alias's
      #   string, or the alias name itself
      def user_agent
        @user_agent || USER_AGENTS[@user_agent_alias] || @user_agent_alias
      end

      def request_headers=(headers)
        @request_headers = headers || {}
      end

      # The cookies this agent holds, by host — a copy, so a reader cannot
      # write into the jar. This is what the next request to a host carries in
      # its `Cookie` header (relaton#931).
      #
      # @return [Hash{String => Hash{String => String}}] host => name => value
      def cookies
        @cookies.transform_values(&:dup)
      end

      # @param url [String, URI]
      # @return [HttpPage]
      def get(url)
        request(:get, url)
      end

      # @param url [String, URI]
      # @param body [String, Hash, nil] a Hash is sent as a form (url-encoded)
      # @return [HttpPage]
      def post(url, body = nil)
        body = URI.encode_www_form(body) if body.is_a?(Hash)
        request(:post, url, body: body)
      end

      # Nothing to release: each request builds its own Net::HTTP connection
      # and no response history is kept. The seam stays for the callers' pools.
      def shutdown; end

      private

      def request(method, url, body: nil)
        uri = url.is_a?(URI) ? url : URI.parse(url.to_s)
        redirects = MAX_REDIRECTS
        loop do
          response = perform(method, uri, body)
          code = response.code.to_i
          headers = response_headers(response)
          store_cookies(uri, headers)
          if REDIRECT_CODES.include?(code)
            location = headers["location"]
            if location
              raise HttpError.new(code, page_for(response, uri, headers), "too many redirects") if redirects <= 0

              uri = URI.join(uri.to_s, unescape_location(location))
              redirects -= 1
              if code == 303 || (method == :post && [301, 302].include?(code))
                method = :get
                body = nil
              end
              next
            end
          end

          page = page_for(response, uri, headers)
          raise HttpError.new(code, page) if code >= 400

          return page
        end
      rescue HttpError
        raise
      end

      # Oracle APEX HTML-escapes the Location header (`&#38;` between query
      # parameters); browsers and Mechanize read it as `&`.
      def unescape_location(location)
        location.to_s.gsub(/&(?:amp|#38|#x26);/i, "&")
      end

      # Net::HTTP rather than Faraday: Faraday's process-global class state
      # (default options, middleware registry, Header key map) cannot be
      # read from a non-main Ractor (relaton#902); Net::HTTP is stdlib and
      # has no such global mutable state per request.
      def perform(method, uri, body)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == "https"
        http.open_timeout = open_timeout if open_timeout
        http.read_timeout = read_timeout if read_timeout
        http.request(build_request(method, uri, body))
      end

      def build_request(method, uri, body)
        request = (method == :post ? Net::HTTP::Post : Net::HTTP::Get).new(uri)
        request_headers_for(uri, body).each { |name, value| request[name.to_s] = value.to_s }
        request.body = body if body
        request
      end

      def request_headers_for(uri, body = nil)
        headers = request_headers.dup
        ua = user_agent
        headers["User-Agent"] = ua if ua
        # A caller's own `Cookie` header wins: the jar adds one only where none
        # was spelled out.
        cookie = cookie_header(uri)
        headers["Cookie"] = cookie if cookie && headers.keys.none? { |k| k.to_s.casecmp?("cookie") }
        if body && headers.keys.none? { |k| k.to_s.casecmp?("content-type") }
          headers["Content-Type"] = "application/x-www-form-urlencoded"
        end
        headers
      end

      # The cookies this agent holds for the host it is about to talk to, as
      # one `Cookie` header value.
      #
      # @param uri [URI::Generic]
      # @return [String, nil] nil when the host set none
      def cookie_header(uri)
        jar = @cookies[uri.host.to_s.downcase]
        return if jar.nil? || jar.empty?

        jar.map { |name, value| "#{name}=#{value}" }.join("; ")
      end

      # Remember what an answer's `Set-Cookie` sets, per host, so the next
      # request to that host stays in the session the server opened
      # (relaton#931). **Host-only**: a cookie is keyed by the host that set
      # it and is sent to no other, so nothing leaks across hosts. Only the
      # name/value pair is read — `Path`, `Expires`, `Secure`, `SameSite` are
      # not interpreted, because this jar holds one crawl's session and dies
      # with the agent; an empty value clears its name, as browsers read a
      # `Set-Cookie: name=; Max-Age=0`.
      #
      # @param uri [URI::Generic] the request's own URI
      # @param headers [Hash] the answer's headers ({#response_headers})
      # @return [void]
      def store_cookies(uri, headers)
        set_cookie = headers["set-cookie"]
        return unless set_cookie

        jar = (@cookies[uri.host.to_s.downcase] ||= {})
        Array(set_cookie).each do |cookie|
          pair = cookie.to_s.split(";", 2).first.to_s
          name, value = pair.split("=", 2)
          next if name.to_s.empty?

          value.to_s.empty? ? jar.delete(name) : jar[name] = value
        end
      end

      # The response headers the callers read: lower-case names, one value as
      # a String, several as an Array (set-cookie).
      def response_headers(response)
        response.to_hash.each_with_object({}) do |(name, values), out|
          out[name.downcase] = values.length == 1 ? values.first : values
        end
      end

      def page_for(response, uri, headers = response_headers(response))
        body = decode_body(response.body.to_s, headers)
        HttpPage.new(body, uri: uri, status: response.code,
                     response: headers)
      end

      GZIP_MAGIC = "\x1f\x8b".b.freeze
      CHARSET_RE = /charset\s*=\s*["']?([\w-]+)/i.freeze

      # The response body as text: undo the transport gzip some hosts send
      # (which Net::HTTP's automatic decompression does not always do), and
      # tag the result UTF-8 when its bytes are valid UTF-8.
      # Bytes that are not valid UTF-8 take the charset the response header or
      # the HTML <meta> declares (an ISO-8859-1 page parsed as UTF-8 turns its
      # non-ASCII bytes into U+FFFD); with no usable charset they stay raw.
      def decode_body(body, headers = {})
        bytes = body.b
        if bytes.start_with?(GZIP_MAGIC)
          bytes = Zlib::GzipReader.new(StringIO.new(bytes)).read
        end
        text = bytes.dup.force_encoding(Encoding::UTF_8)
        return text if text.valid_encoding?

        transcode_body(bytes, charset_declared(headers, bytes))
      end

      def charset_declared(headers, bytes)
        content_type = headers["content-type"]
        content_type = content_type.join("; ") if content_type.is_a?(Array)
        content_type.to_s[CHARSET_RE, 1] ||
          bytes.byteslice(0, 4096).to_s.force_encoding(Encoding::BINARY)[CHARSET_RE, 1]
      end

      def transcode_body(bytes, charset)
        return bytes unless charset

        encoding = Encoding.find(charset)
        return bytes if encoding == Encoding::UTF_8 || encoding == Encoding::ASCII_8BIT

        bytes.dup.force_encoding(encoding).encode(Encoding::UTF_8)
      rescue ArgumentError, Encoding::InvalidByteSequenceError,
             Encoding::UndefinedConversionError
        bytes
      end
    end
  end
end
