# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"
require_relative "noglobe/calls"

# Client for the management API of noglobe.
module Noglobe
  # An answer that is not a success. +code+ is stable, e.g. +AccessDenied+.
  class Error < StandardError
    attr_reader :status, :code

    def initialize(status, code, message)
      super("#{message} (#{code}, HTTP #{status})")
      @status = status
      @code = code
    end
  end

  # The code for a TOTP secret in base32 at a time.
  def self.totp(secret, at = Time.now)
    bits = secret.upcase.delete(" =-").each_char.map do |c|
      n = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".index(c) or raise ArgumentError, "the TOTP secret is not base32"
      n.to_s(2).rjust(5, "0")
    end.join
    key = [bits[0, bits.size / 8 * 8]].pack("B*")
    h = OpenSSL::HMAC.digest("SHA1", key, [at.to_i / 30].pack("Q>"))
    n = h[h.getbyte(19) & 15, 4].unpack1("N") & 0x7fffffff
    format("%06d", n % 1_000_000)
  end

  # <tt>Noglobe::Client.new("https://storage.example.com")</tt>; not for use by
  # several threads at the same time. For objects, use the AWS SDK with the
  # settings from #s3_options.
  class Client
    include Calls

    # +ca_file+ names a certificate authority of your own, +timeout+ is how
    # many seconds the server may be silent.
    def initialize(address, ca_file: nil, timeout: 60)
      @url = URI.parse(address)
      if !@url.is_a?(URI::HTTP) || @url.host.to_s.empty? || @url.userinfo
        raise ArgumentError, "the address must look like https://storage.example.com"
      end
      port = @url.port == @url.default_port ? "" : ":#{@url.port}"
      @origin = "#{@url.scheme}://#{@url.host}#{port}"
      @ca_file = ca_file
      @timeout = timeout
      @cookie = @csrf = nil
    end

    # Sign in. An account with a second factor needs one of the last three.
    def login(user, password, totp_secret: nil, code: nil, recovery_code: nil)
      s = call("POST", "/auth/login", body: { "user" => user, "password" => password })
      return s unless s["status"] == "mfa_required"

      code = Noglobe.totp(totp_secret) if totp_secret
      raise Error.new(401, "MfaRequired", "this account needs a second factor") unless code || recovery_code

      factor = code ? { "code" => code } : { "recovery_code" => recovery_code }
      call("POST", "/auth/mfa", body: factor)
    end

    # End the session.
    def logout
      call("POST", "/auth/logout", body: {})
      @cookie = @csrf = nil
    end

    # Arguments for <tt>Aws::S3::Client.new(**options)</tt>.
    def s3_options(key, region: "us-east-1")
      { endpoint: @origin, region: region, force_path_style: true,
        access_key_id: key["access_key_id"], secret_access_key: key["secret_key"] }
    end

    def inspect
      "#<#{self.class} #{@origin}>"
    end

    private

    def escape(value)
      URI.encode_www_form_component(value).gsub("+", "%20")
    end

    # Also escapes braces, so that a value is never taken for a place in the path.
    def path(template, *values)
      values.each do |v|
        raise ArgumentError, "empty name in #{template}" if v.to_s.empty?

        from = template.index("{")
        template = template[0, from] + escape(v.to_s) + template[(template.index("}") + 1)..-1]
      end
      template
    end

    def call(method, path, query: {}, body: nil, data: nil, raw: false, &block)
      given = query.reject { |_, v| v.nil? }.map { |k, v| "#{k}=#{escape(v.to_s)}" }.join("&")
      # Objects come as they are stored, not unpacked on the way.
      headers = { "Origin" => @origin, "Accept-Encoding" => "identity" }
      headers["Cookie"] = @cookie if @cookie
      headers["X-CSRF-Token"] = @csrf if @csrf && method != "GET"
      target = "/_noglobe/v1#{path}#{"?" unless given.empty?}#{given}"
      request = Net::HTTPGenericRequest.new(method, method != "GET", true, target, headers)
      fill(request, body, data) if method != "GET"
      http.start { |h| h.request(request) { |r| return read(r, raw, &block) } }
    end

    def http
      h = Net::HTTP.new(@url.hostname, @url.port)
      h.use_ssl = @url.scheme == "https"
      h.ca_file = @ca_file if @ca_file
      h.open_timeout = 10
      h.read_timeout = h.write_timeout = @timeout
      # What was read of an upload cannot be sent a second time.
      h.max_retries = 0
      h
    end

    def fill(request, body, data)
      if data.nil?
        request["Content-Type"] = "application/json"
        request.body = body ? JSON.generate(body.reject { |_, v| v.nil? }) : ""
      else
        request["Content-Type"] = "application/octet-stream"
        if data.is_a?(String)
          request.body = data
        elsif data.respond_to?(:size) && data.respond_to?(:pos)
          request.body_stream = data
          request["Content-Length"] = (data.size - data.pos).to_s
        else
          raise ArgumentError, "the server needs to know the length; use a String, a File or a StringIO"
        end
      end
    end

    def read(response, raw, &block)
      cookie = response.get_fields("Set-Cookie")
      @cookie = cookie.first.split(";", 2).first if cookie
      ok = response.is_a?(Net::HTTPSuccess)
      if ok && raw
        return response.read_body unless block

        response.read_body(&block)
        return nil
      end
      text = response.read_body.to_s
      answer = parse(text)
      fail_with(response.code.to_i, text, answer) unless ok
      @csrf = answer["csrf_token"] if answer.is_a?(Hash) && answer["csrf_token"]
      answer
    end

    def parse(text)
      text.empty? ? nil : JSON.parse(text)
    rescue JSON::ParserError
      nil # Not an answer of noglobe, perhaps that of a proxy.
    end

    def fail_with(status, text, answer)
      answer = {} unless answer.is_a?(Hash)
      message = answer["message"] || text.dup.force_encoding("UTF-8").scrub("?")[0, 200]
      raise Error.new(status, answer["error"] || "Unknown", message)
    end
  end
end
