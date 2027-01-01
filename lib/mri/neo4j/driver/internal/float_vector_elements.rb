# frozen_string_literal: true

module Neo4j
  module Driver
    module Internal
      # Element handling shared by the float Types::*Vector classes, mirroring
      # the Java driver. Elements convert as JRuby converts a Ruby Array into a
      # Java float[]/double[]: any number is rounded to the element width
      # and a non-number raises TypeError. They render as Java's
      # Float/Double#toString (the class's `shortest` picks the digits), and
      # equality compares floatToIntBits — every NaN bit-pattern is one value,
      # while +0.0 and -0.0 stay distinct.
      module FloatVectorElements
        protected

        attr_reader :equality_data

        private

        # Rounding to the element width is left to the pack that follows.
        def coerce(elements) = elements.map { (it.is_a?(Numeric) ? it : default_for(it)).to_f }

        def rendered_elements = to_array.map { JavaFloatFormat.call(self.class.shortest(it)) }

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
