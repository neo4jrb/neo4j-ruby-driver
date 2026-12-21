# frozen_string_literal: true

module TestkitBackend
  module Requests
    # Decodes a testkit CypherVector (a dtype plus its big-endian element
    # bytes as space-separated hex pairs) into a driver Types::Vector.
    class CypherVector < Request
      def to_object
        # `data` is Request's whole-payload reader, so read the field by key.
        VECTOR_TYPES.fetch(dtype).from_bytes([self[:data].delete(' ')].pack('H*'))
      end
    end
  end
end
