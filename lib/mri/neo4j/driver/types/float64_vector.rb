# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A vector of double-precision floats — the Java driver's Float64Vector.
      class Float64Vector < Vector
        include Internal::FloatVectorElements

        DIRECTIVE = 'G'
        WIDTH = 8
        NEO4J_TYPE = 'FLOAT'
        JAVA_TYPE = 'double'

        # A Ruby Float is already a float64, so it prints with float64 digits.
        def self.shortest(float) = float
      end
    end
  end
end
