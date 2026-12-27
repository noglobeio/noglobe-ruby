# frozen_string_literal: true

require "fileutils"
require "securerandom"
require "time"
require "uri"
require_relative "connection"

module Noglobe
  # What Client#upload returns. +version_id+ and +expires_at+ may be nil.
  UploadResult = Struct.new(:etag, :version_id, :expires_at, keyword_init: true)

  # What Client#get_info returns. +version_id+ and +expires_at+ may be nil.
  ObjectInfo = Struct.new(:size, :content_type, :etag, :last_modified, :version_id, :expires_at, :metadata,
                          keyword_init: true)

  # A file in Client#list.
  ObjectEntry = Struct.new(:key, :size, :etag, :last_modified, keyword_init: true)

  # Files and links, for applications. One object can serve all threads.
  #
  # Every length of time is in seconds; those of ActiveSupport work too.
  class Client
    DAY = 86_400
    CONTENT_TYPES = {
      "pdf" => "application/pdf", "txt" => "text/plain; charset=utf-8", "csv" => "text/csv; charset=utf-8",
      "html" => "text/html; charset=utf-8", "json" => "application/json", "xml" => "application/xml",
      "zip" => "application/zip", "png" => "image/png", "jpg" => "image/jpeg", "jpeg" => "image/jpeg",
      "gif" => "image/gif", "webp" => "image/webp", "svg" => "image/svg+xml", "mp4" => "video/mp4",
      "mp3" => "audio/mpeg",
      "docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
      "xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    }.freeze
    PLAIN = /\A([!-~]([ -~]*[!-~])?)?\z/.freeze
    private_constant :DAY, :CONTENT_TYPES, :PLAIN

    # +endpoint+ is an address such as "https://files.example.com".
    # +public_endpoint+ is the address in links, if people reach the server
    # under another one. +ca_file+ is a PEM file with the certificate of an
    # authority of your own, trusted besides those of the system.
    def initialize(endpoint:, access_key:, secret_key:, region: "us-east-1", public_endpoint: nil, ca_file: nil)
      @connection = Connection.new(endpoint: endpoint, access_key: access_key, secret_key: secret_key,
                                   region: region, ca_file: ca_file)
      @public_url = public_endpoint ? Connection.url(public_endpoint, "public_endpoint") : @connection.url
    end

    # Stores a String or an IO, which is read from where it stands. An IO that
    # does not know its length, like a pipe, needs +size+ in bytes. If +size+
    # is wrong, that is an ArgumentError and nothing is stored.
    #
    # Without +content_type+ the ending of the key decides. The server deletes
    # the file after +expires_in+, 60 seconds to 3650 days. With
    # <tt>overwrite: false</tt> an existing file is an Error with the code
    # "PreconditionFailed".
    def upload(bucket, key, data, content_type: nil, metadata: {}, expires_in: nil, overwrite: true, size: nil)
      path = object_path(bucket, key)
      headers = { "content-type" => content_type(key, content_type) }
      metadata.each { |name, value| headers["x-amz-meta-#{name.to_s.downcase}"] = metadata_value(name.to_s, value.to_s) }
      headers["x-noglobe-expires-in"] = seconds(expires_in, 60, 3650 * DAY).to_s unless expires_in.nil?
      headers["if-none-match"] = "*" unless overwrite
      answer = @connection.perform("PUT", path, headers: headers, body: Body.new(data, size), repeat: overwrite)
      UploadResult.new(etag: answer["etag"], version_id: answer["x-amz-version-id"], expires_at: expires_at(answer)).freeze
    end

    # Stores the file at +path+; the options are those of #upload.
    def upload_file(bucket, key, path, **options)
      File.open(path, "rb") { |file| upload(bucket, key, file, **options) }
    end

    # Returns the content as a binary String. For large files give a block: it
    # gets the content in pieces.
    def download(bucket, key, &block)
      answer = @connection.perform("GET", object_path(bucket, key), &block)
      block ? nil : answer.body
    end

    # Writes the content into a file, which appears only when it is complete.
    def download_file(bucket, key, path)
      part = "#{path}.#{SecureRandom.uuid}.part"
      File.open(part, File::WRONLY | File::CREAT | File::EXCL | File::BINARY) do |file|
        download(bucket, key) { |piece| file.write(piece) }
        file.fsync
      end
      File.rename(part, path)
      nil
    ensure
      FileUtils.rm_f(part) if part
    end

    # Returns an ObjectInfo.
    def get_info(bucket, key)
      answer = @connection.perform("HEAD", object_path(bucket, key))
      metadata = answer.each_header.select { |name, _| name.start_with?("x-amz-meta-") }
      ObjectInfo.new(
        size: answer.content_length, content_type: answer["content-type"], etag: answer["etag"],
        last_modified: Time.httpdate(answer["last-modified"]), version_id: answer["x-amz-version-id"],
        expires_at: expires_at(answer), metadata: metadata.map { |name, value| [name[11..-1], value] }.to_h.freeze
      ).freeze
    end

    # Is there such a file? Every failure except 404 is an Error.
    def exists?(bucket, key)
      @connection.perform("HEAD", object_path(bucket, key))
      true
    rescue Error => e
      raise unless e.status == 404

      false
    end
    alias exist? exists?

    # Also succeeds if there is no such file.
    def delete(bucket, key)
      @connection.perform("DELETE", object_path(bucket, key))
      nil
    end

    # Every file whose key begins with +prefix+, as an ObjectEntry. Returns an
    # Enumerator without a block. The server is asked for the next page only
    # when it is needed.
    def list(bucket, prefix = "")
      path = bucket_path(bucket)
      return enum_for(:list, bucket, prefix) unless block_given?

      token = nil
      loop do
        query = { "encoding-type" => "url", "list-type" => 2, "max-keys" => 1000, "prefix" => prefix,
                  "continuation-token" => token }
        xml = @connection.perform("GET", path, query: query).body.force_encoding("UTF-8")
        xml.scan(%r{<Contents>(.*?)</Contents>}m) { |(entry)| yield object_entry(entry) }
        break unless Text.tag(xml, "IsTruncated") == "true"

        token = Text.tag(xml, "NextContinuationToken")
        raise IOError, "the list is cut off: the server gave no token for the rest" if token.to_s.empty?
      end
    end

    # A link that opens this file for anybody who has it, without an account,
    # until it ends: 1 second to 366 days. With +download_as+, browsers save
    # the file under that name instead of showing it. The server is not asked.
    def create_link(bucket, key, expires_in:, download_as: nil, now: Time.now)
      query = download_as ? { "response-content-disposition" => disposition(download_as) } : {}
      @connection.link(@public_url, "GET", object_path(bucket, key), seconds(expires_in, 1, 366 * DAY), query, now)
    end

    # A link that takes a PUT with the content, for 1 second to 7 days. Until
    # then it can be used again; the last upload stays.
    def create_upload_link(bucket, key, expires_in:)
      @connection.link(@public_url, "PUT", object_path(bucket, key), seconds(expires_in, 1, 7 * DAY), {}, Time.now)
    end

    # A signed HTML form for a browser to POST a file straight to +bucket+,
    # without the access key reaching the browser. Unlike +create_upload_link+
    # it carries a POST policy that limits the key prefix, the size and the
    # content type. Returns a hash with "url" and "fields". Computed without
    # asking the server.
    def create_upload_form(bucket, key_prefix: "", max_bytes: nil, expires_in: 3600, content_type: nil, now: Time.now)
      secs = seconds(expires_in, 1, 7 * DAY)
      @connection.upload_policy(@public_url, bucket, key_prefix, max_bytes, secs, content_type, now)
    end

    # Without the keys.
    def inspect
      "#<#{self.class} #{@connection}>"
    end

    private

    def bucket_path(bucket)
      raise ArgumentError, "this is not a bucket name" unless bucket.is_a?(String) && bucket.match?(/\A[a-z0-9][a-z0-9.-]+\z/)

      "/#{bucket}"
    end

    def object_path(bucket, key)
      raise ArgumentError, "the key is empty" unless key.is_a?(String) && !key.empty?

      parts = Text.utf8(key).split("/", -1)
      if parts.include?(".") || parts.include?("..")
        raise ArgumentError, 'a key cannot have "." or ".." between slashes'
      end

      "#{bucket_path(bucket)}/#{parts.map { |part| Text.encode(part) }.join("/")}"
    end

    # Takes whatever is a whole number of seconds: 60, 60.0, 1.minute.
    def seconds(value, least, most)
      whole = value.to_i if value.respond_to?(:to_i)
      return whole if whole == value && whole.between?(least, most)

      raise ArgumentError, "expires_in must be #{least} to #{most} seconds"
    end

    def content_type(key, given)
      type = given || CONTENT_TYPES.fetch(key[%r{\.([^./]+)\z}, 1].to_s.downcase, "application/octet-stream")
      raise ArgumentError, "content_type is not plain ASCII text" unless type.match?(PLAIN)

      type
    end

    def metadata_value(name, value)
      raise ArgumentError, "metadata: #{name.inspect} is not a name of letters, digits and -" unless name.match?(/\A[A-Za-z0-9-]+\z/)
      raise ArgumentError, "metadata: the value of #{name.inspect} is not plain ASCII text" unless value.match?(PLAIN)

      value
    end

    def disposition(name)
      ascii = Text.utf8(name).gsub(/[^A-Za-z0-9 ._-]/, "_")
      "attachment; filename=\"#{ascii}\"; filename*=UTF-8''#{Text.encode(name)}"
    end

    def expires_at(answer)
      unix = answer["x-noglobe-expires-at"]
      Time.at(unix.to_i).utc if unix
    end

    def object_entry(xml)
      ObjectEntry.new(
        key: URI.decode_www_form_component(Text.tag(xml, "Key")), size: Text.tag(xml, "Size").to_i,
        etag: Text.tag(xml, "ETag"), last_modified: Time.iso8601(Text.tag(xml, "LastModified"))
      ).freeze
    end
  end
end
