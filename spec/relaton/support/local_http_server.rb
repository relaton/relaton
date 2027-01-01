# frozen_string_literal: true

require "socket"
require "uri"

# A minimal HTTP/1.1 keep-alive server for the connection-reuse specs
# (relaton#1010). It answers every request from a block and counts the TCP
# connections accepted, so a spec can assert that sequential requests share
# one connection (or that a drop reconnects). A block returning `:drop`
# closes the connection without answering.
class LocalHttpServer
  attr_reader :port

  def initialize(&handler)
    @handler = handler
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @mutex = Mutex.new
    @accepts = 0
    @requests = []
    @sockets = []
    @running = true
    @thread = Thread.new { accept_loop }
  end

  def accepts
    @mutex.synchronize { @accepts }
  end

  def requests
    @mutex.synchronize { @requests.dup }
  end

  def close
    @running = false
    @server.close unless @server.closed?
    @mutex.synchronize do
      @sockets.each { |socket| socket.close unless socket.closed? }
    end
    @thread.join(2)
  rescue IOError
    nil
  end

  private

  def accept_loop
    while @running
      socket = begin
        @server.accept
      rescue IOError, Errno::EBADF
        break
      end
      @mutex.synchronize do
        @accepts += 1
        @sockets << socket
      end
      Thread.new(socket) { |accepted| serve accepted }
    end
  end

  def serve(socket)
    while @running
      request = read_request(socket)
      break unless request

      @mutex.synchronize { @requests << request }
      answer = @handler.call(request)
      break if answer == :drop

      status, headers, body = answer
      write_response socket, status, headers, body, request
      break if request[:headers]["connection"].to_s.casecmp?("close")
    end
  rescue IOError, SystemCallError
    nil
  ensure
    socket.close unless socket.closed?
  end

  def read_request(socket)
    line = socket.gets
    return if line.nil? || line.start_with?("\r\n", "\n")

    method, target, = line.split(" ")
    headers = {}
    while (header = socket.gets)
      break if header == "\r\n" || header == "\n"

      name, value = header.split(":", 2)
      headers[name.to_s.downcase] = value.to_s.strip
    end
    length = headers["content-length"].to_i
    body = length.positive? ? socket.read(length) : nil
    { method: method, target: target, headers: headers, body: body }
  end

  def write_response(socket, status, headers, body, request)
    body = body.to_s
    reason = { 200 => "OK", 404 => "Not Found", 500 => "Internal Server Error",
               503 => "Service Unavailable" }[status.to_i] || "OK"
    connection = request[:headers]["connection"].to_s.casecmp?("close") ?
      "close" : "keep-alive"
    lines = ["HTTP/1.1 #{status} #{reason}",
             "Content-Length: #{body.bytesize}",
             "Connection: #{connection}"]
    headers.each { |name, value| lines << "#{name}: #{value}" }
    socket.write(lines.join("\r\n") + "\r\n\r\n" + body)
  end
end
