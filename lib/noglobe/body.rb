# frozen_string_literal: true

require "openssl"
require "stringio"

module Noglobe
  # What a request sends: +size+ bytes of an IO, from where it stands. Never
  # more than a piece of it is in memory.
  class Body
    PIECE = 1 << 18

    attr_reader :size, :sha256

    def initialize(data, size = nil)
      @io = data.is_a?(String) ? StringIO.new(data) : data
      raise ArgumentError, "data must be a String or an IO" unless @io.respond_to?(:read)

      @start = start
      @given = !size.nil?
      size ||= [@io.size - @start, 0].max if @start && @io.respond_to?(:size)
      unless size.is_a?(Integer) && size >= 0
        raise ArgumentError, "an IO that does not know its length needs size: in bytes"
      end

      @size = @left = size
      complete if size.zero?
      @sha256 = @start ? digest : "UNSIGNED-PAYLOAD"
    end

    # Can it be sent a second time?
    def again?
      !@start.nil?
    end

    def rewind
      return unless @start

      @io.respond_to?(:seek) ? @io.seek(@start) : @io.rewind
      @left = @size
    end

    # Used by IO.copy_stream, which takes the piece from the buffer.
    def read(length, buffer = +"")
      return if @left.zero?

      piece = @io.read([length, @left].min)
      # Not an EOFError: copy_stream would take that for the regular end.
      raise ArgumentError, "the data is shorter than its size" if piece.nil? || piece.empty?

      @left -= piece.bytesize
      complete if @left.zero?
      buffer.replace(piece)
    end

    private

    # Where the data begins, or nil if it can be read only once, like a pipe.
    def start
      return @io.pos if @io.respond_to?(:seek)

      # An uploaded file of Rails can only go back to its beginning.
      0 if @io.respond_to?(:rewind) && @io.respond_to?(:size)
    rescue Errno::ESPIPE
      nil
    end

    # Is a size that was given the right one? Asked before the last piece is
    # sent, so the server never has all of a wrong upload. A file that grows
    # meanwhile, like a log, is sent as long as it was at the beginning.
    def complete
      raise ArgumentError, "the data is longer than its size" if @given && !@io.read(1).to_s.empty?
    end

    def digest
      rewind
      sha256 = OpenSSL::Digest.new("SHA256")
      buffer = +""
      sha256 << buffer while read(PIECE, buffer)
      sha256.hexdigest
    end
  end
  private_constant :Body
end
