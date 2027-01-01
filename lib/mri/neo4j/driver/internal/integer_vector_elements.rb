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

        def coerce(elements)
          range = element_range
          elements.map do |element|
            integer = Integer.try_convert(element) || default_for(element)
            range.cover?(integer) ? integer : raise(RangeError, "too big for #{self.class::JAVA_TYPE}: #{element}")
          end
        end

        def element_range
          bound = 1 << ((8 * self.class::WIDTH) - 1)
          (-bound...bound)
        end
      end
    end
  end
end
