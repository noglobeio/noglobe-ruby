# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = "noglobe"
  s.version = "0.4.0"
  s.summary = "Client for the management API of noglobe"
  s.description = "Buckets, users, access keys, policies, replication and the cluster of noglobe, " \
                  "S3-compatible object storage for your own servers."
  s.authors = ["noglobe"]
  s.homepage = "https://noglobe.io"
  s.license = "Apache-2.0"
  s.required_ruby_version = ">= 2.6"
  s.files = Dir["lib/**/*.rb"] + %w[README.md LICENSE]
  s.metadata = {
    "source_code_uri" => "https://github.com/noglobeio/noglobe-ruby",
    "documentation_uri" => "https://noglobe.io/docs/console-api.html",
    "bug_tracker_uri" => "https://github.com/noglobeio/noglobe/issues"
  }
end
