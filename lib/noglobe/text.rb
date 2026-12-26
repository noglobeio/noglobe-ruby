# frozen_string_literal: true

module Noglobe
  # How names are written in addresses, and values read from XML.
  module Text
    ENTITIES = { "lt" => "<", "gt" => ">", "quot" => '"', "apos" => "'", "amp" => "&" }.freeze

    module_function

    # Everything except A-Z a-z 0-9 - . _ ~ as %XX.
    def encode(value)
      utf8(value).gsub(/[^A-Za-z0-9\-._~]/) { |c| c.bytes.map { |b| format("%%%02X", b) }.join }
    end

    def query(values)
      pairs = values.reject { |_, v| v.nil? }.map { |k, v| [encode(k.to_s), encode(v.to_s)] }
      pairs.sort.map { |pair| pair.join("=") }.join("&")
    end

    def utf8(value)
      text = value.encoding == Encoding::BINARY ? value.dup.force_encoding("UTF-8") : value.encode("UTF-8")
      raise ArgumentError, "this text is not valid UTF-8" unless text.valid_encoding?

      text
    rescue EncodingError
      raise ArgumentError, "this text cannot be written in UTF-8"
    end

    # The content of the first <name> element, or nil.
    def tag(xml, name)
      content = xml[%r{<#{name}>([^<]*)</#{name}>}, 1]
      content&.gsub(/&(?:#(\d+)|#x(\h+)|(\w+));/i) do |all|
        number = $1&.to_i || $2&.hex
        number ? [number].pack("U") : ENTITIES.fetch($3, all)
      end
    end
  end
  private_constant :Text
end
