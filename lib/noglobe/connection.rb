# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"
require_relative "body"
require_relative "error"
require_relative "text"

module Noglobe
  # Signs and sends requests; what Client and Admin have in common.
  class Connection
    NO_BODY = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    SIGNED = /\A(host|content-type|x-(amz|noglobe)-.*)\z/.freeze
    ATTEMPTS = 3
    BUSY = [500, 502, 503, 504].freeze
    BROKEN = [SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError, Net::OpenTimeout, Net::ReadTimeout,
              Net::WriteTimeout, Net::ProtocolError, Net::HTTPBadResponse].freeze
    CODES = { 403 => "AccessDenied", 404 => "NotFound", 412 => "PreconditionFailed" }.freeze
    MAX_IDLE = 8

    # A server that refuses a large upload may answer and close before it has
    # read everything. The answer says why; newer Rubies look for it themselves.
    class Request < Net::HTTPGenericRequest
      def exec(*)
        super
      rescue Errno::EPIPE
        nil
      end
    end

    # An address without path, query and user.
    def self.url(address, name)
      url = URI.parse(address.to_s)
      plain = url.is_a?(URI::HTTP) && !url.host.to_s.empty? && ["", "/"].include?(url.path) &&
              !url.userinfo && !url.query && !url.fragment
      raise ArgumentError, "#{name} must be like https://files.example.com" unless plain

      url
    rescue URI::Error
      raise ArgumentError, "#{name} must be like https://files.example.com"
    end

    # The host as it is signed: with the port unless it is the usual one.
    def self.host(url)
      url.port == url.default_port ? url.host.downcase : "#{url.host.downcase}:#{url.port}"
    end

    # What the system trusts, and the authorities in a PEM file.
    def self.trust(ca_file)
      store = OpenSSL::X509::Store.new
      store.set_default_paths
      store.add_file(ca_file.to_s)
      store
    rescue OpenSSL::X509::StoreError
      raise ArgumentError, "ca_file: there are no certificates in #{ca_file}"
    end

    attr_reader :url

    def initialize(endpoint:, access_key:, secret_key:, region:, ca_file:)
      { access_key: access_key, secret_key: secret_key }.each do |name, value|
        raise ArgumentError, "#{name} is missing" unless value.is_a?(String) && !value.empty?
      end
      @url = Connection.url(endpoint, "endpoint")
      @host = Connection.host(@url)
      @access_key = access_key
      @secret_key = secret_key
      @region = region
      @trust = ca_file && Connection.trust(ca_file)
      @day_key = nil
      @idle = []
      @pid = Process.pid
      @mutex = Mutex.new
    end

    # Sends a request and returns the answer with its content. With a block,
    # the content goes there in pieces instead; nothing is repeated once the
    # block got something.
    def perform(method, path, query: {}, headers: {}, body: nil, repeat: true)
      repeat &&= body.nil? || body.again?
      started = false
      pieces = proc { |piece| started = true; yield piece } if block_given?
      attempt = 1
      begin
        request = signed(method, path, Text.query(query), headers, body)
        answer = exchange(request, reuse: repeat && attempt == 1, &pieces)
        return answer if answer.is_a?(Net::HTTPSuccess)

        raise failure(answer)
      rescue Error, *BROKEN => e
        raise if !repeat || started || attempt == ATTEMPTS || (e.is_a?(Error) && !BUSY.include?(e.status))

        sleep(0.2 * 3**(attempt - 1) * rand(0.5..1.5))
        attempt += 1
        retry
      end
    end

    # A signed address, computed without asking the server.
    def link(url, method, path, seconds, query, now)
      time = timestamp(now)
      query = Text.query(query.merge(
        "X-Amz-Algorithm" => "AWS4-HMAC-SHA256", "X-Amz-Credential" => "#{@access_key}/#{scope(time)}",
        "X-Amz-Date" => time, "X-Amz-Expires" => seconds, "X-Amz-SignedHeaders" => "host"
      ))
      host = Connection.host(url)
      signature = sign(time, [method, path, query, "host:#{host}\n", "host", "UNSIGNED-PAYLOAD"])
      "#{url.scheme}://#{host}#{path}?#{query}&X-Amz-Signature=#{signature}"
    end

    def to_s
      "#{@url.scheme}://#{@host}"
    end

    # Without the keys.
    def inspect
      "#<#{self.class} #{self}>"
    end

    # Rails would write every variable into JSON, the secret key too.
    def as_json(*)
      { "endpoint" => to_s, "region" => @region }
    end

    # The signed fields of a browser POST upload form, computed without asking
    # the server.
    def upload_policy(url, bucket, key_prefix, max_bytes, seconds, content_type, now)
      time = timestamp(now)
      expiration = (now.getutc + seconds).strftime("%Y-%m-%dT%H:%M:%SZ")
      conditions = [{ "bucket" => bucket }, ["starts-with", "$key", key_prefix]]
      conditions << ["content-length-range", 0, max_bytes] unless max_bytes.nil?
      conditions << { "Content-Type" => content_type } unless content_type.nil?
      policy = [JSON.generate("expiration" => expiration, "conditions" => conditions)].pack("m0")
      signature = OpenSSL::HMAC.hexdigest("SHA256", day_key(time[0, 8]), policy)
      fields = {
        "key" => "#{key_prefix}${filename}",
        "x-amz-algorithm" => "AWS4-HMAC-SHA256",
        "x-amz-credential" => "#{@access_key}/#{scope(time)}",
        "x-amz-date" => time,
        "policy" => policy,
        "x-amz-signature" => signature
      }
      fields["Content-Type"] = content_type unless content_type.nil?
      { "url" => "#{url.scheme}://#{Connection.host(url)}/#{bucket}", "fields" => fields }
    end

    private

    def signed(method, path, query, headers, body)
      time = timestamp(Time.now)
      hash = body ? body.sha256 : NO_BODY
      headers = headers.merge("host" => @host, "x-amz-content-sha256" => hash, "x-amz-date" => time)
      names = headers.keys.grep(SIGNED).sort
      # Several spaces count as one in a signature.
      lines = names.map { |name| "#{name}:#{headers[name].split.join(" ")}\n" }.join
      signature = sign(time, [method, path, query, lines, names.join(";"), hash])
      headers["authorization"] = "AWS4-HMAC-SHA256 Credential=#{@access_key}/#{scope(time)}, " \
                                 "SignedHeaders=#{names.join(";")}, Signature=#{signature}"
      headers["accept-encoding"] = "identity" # or net/http would unpack the content
      build(method, query.empty? ? path : "#{path}?#{query}", headers, body)
    end

    def build(method, target, headers, body)
      sends = !body.nil? || %w[PUT POST PATCH].include?(method)
      headers["content-length"] = (body ? body.size : 0).to_s if sends
      request = Request.new(method, sends, method != "HEAD", target, headers)
      if body
        body.rewind
        request.body_stream = body
      end
      request
    end

    def sign(time, parts)
      canonical = OpenSSL::Digest.new("SHA256").hexdigest(parts.join("\n"))
      OpenSSL::HMAC.hexdigest("SHA256", day_key(time[0, 8]), "AWS4-HMAC-SHA256\n#{time}\n#{scope(time)}\n#{canonical}")
    end

    # The key is the same for a whole day. Day and key are replaced together,
    # so no thread sees one without the other.
    def day_key(day)
      known, key = @day_key
      return key if known == day

      key = [day, @region, "s3", "aws4_request"].reduce("AWS4#{@secret_key}") do |k, part|
        OpenSSL::HMAC.digest("SHA256", k, part)
      end
      @day_key = [day, key].freeze
      key
    end

    def scope(time)
      "#{time[0, 8]}/#{@region}/s3/aws4_request"
    end

    def timestamp(time)
      time.getutc.strftime("%Y%m%dT%H%M%SZ")
    end

    # One request and its answer. The connection is used again only if the
    # answer was read to its end. The server may have closed a used one in the
    # meantime, so what cannot be repeated gets a new one.
    def exchange(request, reuse:, &block)
      http = (idle if reuse) || connect
      complete = false
      answer = http.request(request) { |response| read(request, response, &block) }
      complete = true
      answer
    ensure
      complete ? keep(http) : close(http)
    end

    def read(request, response, &block)
      size = 0
      if block && response.is_a?(Net::HTTPSuccess)
        response.read_body do |piece|
          size += piece.bytesize
          block.call(piece)
        end
      else
        size = response.read_body.to_s.bytesize
      end
      return unless request.response_body_permitted? && response.is_a?(Net::HTTPSuccess)

      # net/http does not complain about a connection that ended too early.
      whole = response.content_length || (response.chunked? ? size : 0)
      raise EOFError, "the answer is not complete" if size != whole
    end

    def connect
      http = Net::HTTP.new(@url.hostname, @url.port)
      http.use_ssl = @url.scheme == "https"
      http.cert_store = @trust if @trust
      http.open_timeout = 10
      http.read_timeout = http.write_timeout = 60
      http.max_retries = 0 # perform knows what may be repeated
      http.start
    end

    # A connection that nobody uses. Those from before a fork belong to the
    # other process.
    def idle
      @mutex.synchronize do
        @idle.clear if @pid != Process.pid
        @pid = Process.pid
        @idle.pop
      end
    end

    def keep(http)
      kept = @mutex.synchronize { @pid == Process.pid && @idle.size < MAX_IDLE && @idle.push(http) }
      close(http) unless kept
    end

    def close(http)
      http.finish if http&.started?
    end

    # What the server says is wrong: XML from the S3 API, JSON from the other.
    def failure(answer)
      status = answer.code.to_i
      text = answer.body.to_s.dup.force_encoding("UTF-8").scrub("?")
      code, message = json_error(text) || [Text.tag(text, "Code"), Text.tag(text, "Message")]
      message ||= answer.message.to_s.empty? ? "status #{status}" : answer.message
      Error.new(status, code || CODES.fetch(status, "Unknown"), message, answer["x-amz-request-id"].to_s)
    end

    def json_error(text)
      answer = JSON.parse(text)
      answer.values_at("error", "message") if answer.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end
  end
  private_constant :Connection
end
