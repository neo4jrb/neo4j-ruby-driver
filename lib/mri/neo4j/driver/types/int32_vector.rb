# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A vector of 32-bit signed integers — the Java driver's Int32Vector.
      class Int32Vector < Vector
        include Internal::IntegerVectorElements

        DIRECTIVE = 'l>'
        WIDTH = 4
        NEO4J_TYPE = 'INTEGER32'
        JAVA_TYPE = 'int'
      end
    end
  end
end
