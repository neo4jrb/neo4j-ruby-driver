# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A vector of single-precision floats — the Java driver's Float32Vector.
      class Float32Vector < Vector
        include Internal::FloatVectorElements

        DIRECTIVE = 'g'
        WIDTH = 4
        NEO4J_TYPE = 'FLOAT32'
        JAVA_TYPE = 'float'
        MAX = 3.4028234663852886e38
        # Doubles just above MAX that still round to it rather than to Infinity:
        # up to, not including, the midpoint to the next (unrepresentable) step.
        ROUNDS_TO_MAX = (MAX...3.4028235677973366e38)

        # Rounds a Float to the nearest float32, as Java's (float) cast does.
        # String#pack('g') alone sends every double above MAX to Infinity, so
        # 3.4028235e38 — the usual way to write the largest float32 — would not
        # survive it.
        def self.narrow(float)
          float = float.negative? ? -MAX : MAX if ROUNDS_TO_MAX.cover?(float.abs)
          [float].pack(DIRECTIVE).unpack1(DIRECTIVE)
        end
      end
    end
  end
end
