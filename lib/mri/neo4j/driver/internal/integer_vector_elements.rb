# frozen_string_literal: true

module Neo4j
  module Driver
    module Internal
      # Element handling shared by the integer Types::*Vector classes. Mirrors
      # how JRuby converts a Ruby Array into the Java driver's primitive array,
      # so both flavours accept and reject the same elements: a Float is
      # truncated, a value outside the element type raises RangeError
      # and a non-number raises TypeError.
      module IntegerVectorElements
        private

        def coerce(element)
          integer = Integer.try_convert(element)
          return integer if integer && element_range.cover?(integer)

          java_type = self.class::JAVA_TYPE
          raise TypeError, "cannot convert instance of #{element.class} to #{java_type}" unless integer

          raise RangeError, "too big for #{java_type}: #{element}"
        end

        def element_range
          bound = 1 << ((8 * self.class::WIDTH) - 1)
          (-bound...bound)
        end
      end
    end
  end
end
