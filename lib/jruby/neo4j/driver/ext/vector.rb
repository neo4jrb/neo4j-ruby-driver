# frozen_string_literal: true

module Neo4j
  module Driver
    module Ext
      # The one thing the Java driver's Vector lacks for Ruby: access to the
      # elements as their big-endian wire bytes. Ruby has no float32, so reading
      # a Float32Vector's elements as Ruby Floats and writing them back quiets a
      # signalling NaN; `data` / `from_bytes` copy through a ByteBuffer view
      # instead, keeping every bit. Everything else (construction, length,
      # to_array, ==, hash, to_s) is the native Java behaviour, untouched.
      #
      # Included into the public org.neo4j.driver.types.Vector interface;
      # ClassMethods extends each concrete Types::*Vector class.
      module Vector
        # Concrete vector class (a Types::*Vector) => [Java element type,
        # ByteBuffer view, byte width].
        LAYOUTS = {
          Java::OrgNeo4jDriverInternal::InternalInt8Vector => [Java::byte, :itself, 1],
          Java::OrgNeo4jDriverInternal::InternalInt16Vector => [Java::short, :as_short_buffer, 2],
          Java::OrgNeo4jDriverInternal::InternalInt32Vector => [Java::int, :as_int_buffer, 4],
          Java::OrgNeo4jDriverInternal::InternalInt64Vector => [Java::long, :as_long_buffer, 8],
          Java::OrgNeo4jDriverInternal::InternalFloat32Vector => [Java::float, :as_float_buffer, 4],
          Java::OrgNeo4jDriverInternal::InternalFloat64Vector => [Java::double, :as_double_buffer, 8]
        }.freeze

        def data
          _, view, width = LAYOUTS.fetch(self.class)
          buffer = Java::JavaNio::ByteBuffer.allocate(length * width)
          buffer.public_send(view).put(to_array)
          String.from_java_bytes(buffer.array).force_encoding(Encoding::BINARY)
        end

        # Class-side counterpart of `data`.
        module ClassMethods
          def from_bytes(data)
            element_type, view, = LAYOUTS.fetch(self)
            buffer = Java::JavaNio::ByteBuffer.wrap(data.to_java_bytes).public_send(view)
            elements = element_type[buffer.remaining].new
            buffer.get(elements)
            new(elements)
          end
        end
      end
    end
  end
end
