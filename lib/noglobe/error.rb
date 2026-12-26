# frozen_string_literal: true

module Noglobe
  # The server refused a request.
  class Error < StandardError
    # The HTTP status, and a stable code such as "NoSuchKey" or "AccessDenied".
    attr_reader :status, :code
    # Finds the request in the log of the server.
    attr_reader :request_id

    def initialize(status, code, message, request_id = "")
      super(message)
      @status = status
      @code = code
      @request_id = request_id
    end
  end
end
