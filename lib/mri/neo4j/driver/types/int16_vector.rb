# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A vector of 16-bit signed integers — the Java driver's Int16Vector.
      class Int16Vector < Vector
        include Internal::IntegerVectorElements

        DIRECTIVE = 's>'
        WIDTH = 2
        NEO4J_TYPE = 'INTEGER16'
        JAVA_TYPE = 'short'
      end
    end
  end
end
