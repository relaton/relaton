# frozen_string_literal: true


require_relative "../jis"
require_relative "scraper"

module Relaton
  module Jis
    class DataFetcher < Core::DataFetcher
      URL = "https://webdesk.jsa.or.jp/books/"

      # The Webdesk lists a crawl reads, in this order: the JIS search, then
      # the JWES group list (WES standards, relaton-jis#18). Webdesk keeps the
      # open list in the session, and the list page and its paging
      # (`W11M0070`) read that list. So the lists are read one after the
      # other, and a session refresh opens the current list again.
      LISTS = %w[JIS JWES].freeze

      def initialize(output, format)
        super
        @queue = SizedQueue.new 10
        @threads = create_thread_pool 5
        @mutex = Mutex.new
        # URLs of the documents that did not fetch; see #prune_unwritten.
        @failed_docs = []
      end

      def log_error(msg)
        Util.error msg
      end

      # The pubid index-v2, the only index a crawl writes. relaton-data-jis
      # rebuilds the legacy string index-v1 from data/ in its own crawler.
      def index
        @index ||= Relaton::Index.find_or_create(
          :jis, file: "#{INDEXFILE}.yaml", pubid_class: ::Pubid::Jis::Identifier
        )
      end

      # Parse a primary docidentifier string into a pubid identifier; nil (with
      # a warning) if pubid can't parse it, so a single bad id never aborts the
      # crawl or corrupts the index.
      def pubid(id)
        ::Pubid::Jis::Identifier.parse id
      rescue StandardError => e
        Util.warn "Failed to parse `#{id}` with pubid: #{e.message}"
        nil
      end

      def to_yaml(bib)
        Item.to_yaml bib
      end

      def to_xml(bib)
        Bibdata.to_xml bib
      end

      def to_bibxml(bib)
        bib.to_rfcxml
      end

      def create_thread_pool(size)
        Array.new(size) do
          Thread.new do
            until (url = @queue.shift) == :END
              fetch_doc url
            end
          end
        end
      end

      def fetch_doc(url) # rubocop:disable Metrics/MethodLength
        attempts = 0
        begin
          bib = Scraper.new(url, @errors).fetch
        rescue StandardError => e
          attempts += 1
          if attempts < 5
            sleep 2
            retry
          else
            Util.warn "URL: #{url}"
            Util.warn "#{e.message}\n#{e.backtrace[0..6].join("\n")}"
            @mutex.synchronize { @failed_docs << url }
          end
        else
          save_doc bib, url
        end
      end

      # relaton-data-jis crawls with `prune: true`: it keeps data/, and after
      # #fetch, #prune_unwritten deletes each file the run did not write. So a
      # list that does not open, or stops part way (#get_next_page), raises:
      # the crawl job fails before the prune and publishes nothing.
      def fetch(_source = nil)
        failed = begin
          LISTS.find { |list| !fetch_list(list) }
        ensure
          end_threads_and_wait
        end
        raise Error, "Webdesk list #{failed} did not open" if failed

        index.save
        report_errors
      end

      # Queue every document of one list. False if the list does not open.
      def fetch_list(list)
        @list = list
        @initial_time = nil
        return false unless initial_post

        parse_page agent.get("#{URL}W11M0070/index")
        true
      end

      # Open the current list in the session, unless it was opened less than
      # 10 minutes ago.
      def initial_post
        return true if @initial_time && Time.now - @initial_time < 600

        status = @list == "JWES" ? open_group_list(@list) : open_jis_search
        @initial_time = Time.now
        status || Util.warn("No results found for #{@list}")
      end

      def open_jis_search
        body = { record: 0, dantai: "JIS", searchtype2: 1,
                 status_1: 1, status_2: 2 } # rubocop:disable Naming/VariableNumber
        resp = agent.post "#{URL}W11M0270/index", body
        keep_session resp
        Relaton::Json.parse_external(resp.body)["status"]
      end

      # A group list from the "domestic group publications" page. The link
      # redirects to the list page, which states the count of documents.
      def open_group_list(dantai)
        page = agent.get "#{URL}W11S0260/getSearchAllListByLink" \
                         "?dantai_cd=#{dantai}&display=KOKUNAI"
        keep_session page
        script = page.at_xpath('//script[contains(.,"var count =")]')
        script&.text.to_s[/var count = (\d+);/, 1].to_i.positive?
      end

      def agent
        @agent ||= Relaton::Core::HttpAgent.new
      end

      # The open list lives in Webdesk's PHP session, which the answer that
      # opened the list names in its `PHPSESSID` cookie. The agent keeps no
      # cookie jar, so the session is carried by hand: a request that comes
      # without it is a new session, which answers the list page empty
      # (`var count = 0`, no documents) and pages `getAddList` through another
      # list. A refresh that sets no new cookie keeps the session it has.
      def keep_session(page)
        set_cookie = page.response["set-cookie"]
        return unless set_cookie

        cookies = Array(set_cookie).map { |cookie| cookie.split(";").first }
        agent.request_headers = agent.request_headers.merge(
          "Cookie" => cookies.join("; "),
        )
      end

      def parse_page(resp)
        while resp
          xpath = '//div[@class="blockGenaral"]/a'
          resp.xpath(xpath).each { |a| @queue << a[:href] }
          offset = parse_offset resp
          break if offset >= count

          resp = get_next_page(offset)
        end
      end

      # The offset the next page starts at. The first page of a list carries
      # the count and the paging button; every `getAddList` page carries the
      # offset of the page after it. A page that states neither is not a list
      # page — Webdesk answers an empty list when the request names no session
      # (see #keep_session) — and the crawl stops here rather than queueing
      # nothing: in prune mode the unread documents would be deleted.
      def parse_offset(resp) # rubocop:disable Metrics/AbcSize
        if resp.at_xpath('//*[@id="btnPaging"]') # first page
          xpath = '//script[contains(.,"var count =")]'
          @count = resp.at_xpath(xpath).text.match(/var count = (\d+);/)[1]
          return resp.at_xpath("//*[@id='offset']")[:value].to_i
        end

        script = resp.at_xpath("//script")&.text.to_s
        offset = script[/\("offset"\)\.value = '(\d+)'/, 1]
        return offset.to_i if offset

        raise Error, "Webdesk list #{@list} states no next offset: " \
                     "the session does not hold the open list"
      end

      def end_threads_and_wait
        @threads.size.times { @queue << :END }
        @queue.close
        @threads.each(&:join)
      end

      def count
        @count.to_i
      end

      # The next page of the current list. Raises when the page does not
      # come, because a list that stops part way leaves its unread documents
      # unwritten, and the prune would delete them.
      def get_next_page(offset) # rubocop:disable Metrics/MethodLength
        attempts = 0
        begin
          unless initial_post
            raise Error, "Webdesk list #{@list} did not open again " \
                         "at offset #{offset}"
          end

          agent.post "#{URL}W11M0070/getAddList",
                     search_type: "JIS", offset: offset
        rescue Error
          raise
        rescue StandardError => e
          attempts += 1
          if attempts < 5
            sleep 2
            retry
          end
          raise Error, "Webdesk list #{@list} stopped at offset " \
                       "#{offset}: #{e.message}"
        end
      end

      # Prune only after a complete crawl: a document that did not fetch was
      # not written, and the prune would delete its file.
      def prune_unwritten(min_ratio: 0.9)
        unless @failed_docs.empty?
          warn "prune skipped: #{@failed_docs.size} document(s) did not fetch"
          return []
        end

        super
      end

      def save_doc(bib, url) # rubocop:disable Metrics/MethodLength,Metrics/AbcSize
        return unless bib

        id = bib.docidentifier.find(&:primary).content
        @mutex.synchronize do
          # Two distinct ids can sanitize to one filename, in which case the
          # second document used to be dropped. Give it a path of its own; a
          # genuine duplicate (same id) still resolves to one path and is still
          # skipped. Inside the lock: unique_output_file reserves state.
          file = unique_output_file id
          # A reserved path only ever belongs to one id, so a hit here is the
          # same document again. Checked FIRST: a disambiguated path stays !=
          # output_file forever, so gating this on that comparison would make a
          # repeat of a disambiguated id skip the skip and overwrite itself.
          if @files.include?(file)
            Util.warn "File #{file} already exists. Duplication URL: #{url}"
            next
          end

          Util.warn "File #{output_file id} already exists; writing #{file} instead" if file != output_file(id)
          @files << file
          File.write file, serialize(bib), encoding: "UTF-8"
          record_written file
          pid = pubid id
          index.add_or_update pid, file if pid
        end
      end
    end
  end
end
