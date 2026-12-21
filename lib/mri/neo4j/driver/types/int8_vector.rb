# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A vector of 8-bit signed integers — the Java driver's Int8Vector.
      class Int8Vector < Vector
        include Internal::IntegerVectorElements

        DIRECTIVE = 'c'
        WIDTH = 1
        NEO4J_TYPE = 'INTEGER8'
        JAVA_TYPE = 'byte'
      end
    end
  end
end
