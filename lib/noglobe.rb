# frozen_string_literal: true

require_relative "noglobe/error"
require_relative "noglobe/client"
require_relative "noglobe/admin"

# noglobe object storage: Client is for files and links, Admin for buckets,
# users, access keys, policies and the cluster. How they behave:
# clients/DESIGN.md in the noglobe repository.
module Noglobe
end
