# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A vector of 64-bit signed integers — the Java driver's Int64Vector.
      class Int64Vector < Vector
        include Internal::IntegerVectorElements

        DIRECTIVE = 'q>'
        WIDTH = 8
        NEO4J_TYPE = 'INTEGER'
        JAVA_TYPE = 'long'
      end
    end
  end
end
