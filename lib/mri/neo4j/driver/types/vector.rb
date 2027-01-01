# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A Neo4j VECTOR value (Bolt 6.0+): a fixed-length sequence of numbers of
      # one element type. The contract is the Java driver's
      # org.neo4j.driver.types.Vector and its six subtypes, which the JRuby
      # flavour uses directly; this is the supertype of the MRI classes that
      # mirror them — Int8Vector, Int16Vector, Int32Vector, Int64Vector,
      # Float32Vector and Float64Vector. Build one through a subtype:
      #
      #   vector = Neo4j::Driver::Types::Float32Vector.new([0.1, 0.2, 0.3])
      #   session.run('RETURN $v AS v', v: vector).single[:v] == vector # => true
      #   vector.to_array # => the elements as Floats (Integers for Int*Vector)
      #
      # The elements are held in their big-endian wire encoding (`data`), so a
      # vector read from the server goes back out bit-exactly — including NaN
      # payloads, which a float32 -> Float -> float32 trip would not preserve.
      class Vector
        # JRuby reads a nil element as the Java primitive default.
        NIL_AS_ZERO = { nil => 0 }.freeze

        attr_reader :data

        # Builds a vector from its raw big-endian element encoding, e.g. the
        # bytes of a VECTOR received from the server.
        def self.from_bytes(data) = allocate.tap { it.send(:assign, data.b) }

        # Elements convert as JRuby converts a Ruby Array into the Java
        # primitive array behind the same class there: each subtype's `coerce`
        # rounds, truncates or rejects them, and nil reads as zero.
        def initialize(elements)
          assign(coerce(elements).pack("#{self.class::DIRECTIVE}*"))
        end

        def length = data.bytesize / self.class::WIDTH

        def to_array = data.unpack("#{self.class::DIRECTIVE}*")

        def ==(other) = other.class == self.class && equality_data == other.equality_data
        alias eql? ==

        def hash = [self.class, equality_data].hash

        # Cypher literal form, as the Java driver's Vector#toString renders it:
        # "vector([1, 2, 3], 3, INTEGER8 NOT NULL)".
        def to_s = "vector([#{rendered_elements.join(', ')}], #{length}, #{self.class::NEO4J_TYPE} NOT NULL)"

        def inspect = "#<#{self.class.name} #{self}>"

        protected

        def equality_data = data

        private

        def assign(data)
          @data = data
        end

        def rendered_elements = to_array

        # What an element that is not a number converts to: zero for nil, a
        # TypeError for anything else.
        def default_for(element)
          NIL_AS_ZERO.fetch(element) do
            raise TypeError, "cannot convert instance of #{element.class} to #{self.class::JAVA_TYPE}"
          end
        end
      end
    end
  end
end
