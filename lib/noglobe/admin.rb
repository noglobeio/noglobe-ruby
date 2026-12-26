# frozen_string_literal: true

require "json"
require_relative "calls"
require_relative "connection"

module Noglobe
  # Buckets, users, access keys, policies and the cluster: one method for each
  # call of the management API, see Calls. Names in the path come first,
  # everything else by keyword. Answers are hashes with strings as keys. One
  # object can serve all threads.
  class Admin
    include Calls

    # +endpoint+ is the address of the console, +ca_file+ a PEM file with the
    # certificate of an authority of your own.
    def initialize(endpoint:, access_key:, secret_key:, region: "us-east-1", ca_file: nil)
      @connection = Connection.new(endpoint: endpoint, access_key: access_key, secret_key: secret_key,
                                   region: region, ca_file: ca_file)
    end

    # Any call of the management API, for example
    # <tt>request("GET", "/buckets")</tt>. +body+ is sent as JSON.
    def request(method, path, query: {}, body: nil)
      json = body.nil? ? {} : { headers: { "content-type" => "application/json" }, body: Body.new(JSON.generate(body)) }
      method = method.to_s.upcase
      answer = @connection.perform(method, "/_noglobe/v1#{path}", query: query, repeat: method == "GET", **json)
      text = answer.body.to_s
      JSON.parse(text.force_encoding("UTF-8")) unless text.empty?
    end

    # Without the keys.
    def inspect
      "#<#{self.class} #{@connection}>"
    end

    private

    # The methods in Calls use these two. What is nil was not given.
    def call(method, path, query: {}, body: nil)
      request(method, path, query: query, body: body&.compact)
    end

    def path(template, *names)
      template.gsub(/\{\w+\}/) do |place|
        name = names.shift
        raise ArgumentError, "#{place[1..-2]} is missing" unless name.is_a?(String) && !name.empty?

        Text.encode(name)
      end
    end
  end
end
