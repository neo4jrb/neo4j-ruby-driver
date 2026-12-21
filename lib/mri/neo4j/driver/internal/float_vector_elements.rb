# frozen_string_literal: true

module Neo4j
  module Driver
    module Internal
      # Element handling shared by the float Types::*Vector classes, mirroring
      # the Java driver. Elements convert as JRuby converts a Ruby Array into a
      # Java float[]/double[]: any number is rounded to the element width (the
      # class's `narrow`) and a non-number raises TypeError. They render as Java's
      # Float/Double#toString, and equality compares floatToIntBits — every NaN
      # bit-pattern is one value, while +0.0 and -0.0 stay distinct.
      module FloatVectorElements
        protected

        attr_reader :equality_data

        private

        def coerce(element)
          type = self.class
          unless element.is_a?(Numeric)
            raise TypeError, "cannot convert instance of #{element.class} to #{type::JAVA_TYPE}"
          end

          type.narrow(element.to_f)
        end

        def rendered_elements = to_array.map { |element| JavaFloatFormat.call(element, &self.class.method(:narrow)) }

        # `data` keeps the exact NaN payloads for the wire; equality uses a copy
        # with every NaN canonicalised. Computed here rather than on first
        # compare so a frozen vector stays hashable.
        def assign(data)
          super
          @equality_data = canonical_nans(to_array) || data
        end

        def canonical_nans(elements)
          return unless elements.any?(&:nan?)

          elements.map { it.nan? ? Float::NAN : it }.pack("#{self.class::DIRECTIVE}*")
        end
      end
    end
  end
end
