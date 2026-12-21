# frozen_string_literal: true

module Neo4j
  module Driver
    module Internal
      # Renders a Float as Java's Float#toString / Double#toString does, so a
      # Types::Vector prints the same on MRI as the Java driver's Vector does on
      # JRuby: the shortest digits that read back as the same float32/float64
      # (at least two), in plain notation from 10^-3 up to 10^7 and in
      # "1.0E10" notation outside it.
      module JavaFloatFormat
        PLAIN_EXPONENTS = (-3...7)

        # The block rounds a Float to the element width (float32 or float64);
        # it decides what "reads back as the same value" means.
        def self.call(value, &)
          return value.to_s unless value.finite?

          mantissa, exponent = shortest_scientific(value, &).split('e')
          digits = mantissa.delete('-.').sub(/0+\z/, '')
          "#{'-' if mantissa.start_with?('-')}#{notation(digits.empty? ? '0' : digits, exponent.to_i)}"
        end

        # The shortest "d.ddde+XX" rendering, of two digits or more, that reads
        # back as `value`.
        def self.shortest_scientific(value)
          (1..16).lazy.map { format('%.*e', it, value) }.find { yield(Float(it)) == value }
        end

        def self.notation(digits, exponent)
          whole = exponent + 1
          if !PLAIN_EXPONENTS.cover?(exponent)
            "#{digits[0]}.#{fraction(digits, 1)}E#{exponent}"
          elsif exponent.negative?
            "0.#{'0' * -whole}#{digits}"
          else
            "#{digits[0, whole].ljust(whole, '0')}.#{fraction(digits, whole)}"
          end
        end

        def self.fraction(digits, from) = digits[from..].to_s.then { it.empty? ? '0' : it }

        private_class_method :shortest_scientific, :notation, :fraction
      end
    end
  end
end
