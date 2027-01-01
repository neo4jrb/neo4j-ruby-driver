# frozen_string_literal: true

module Neo4j
  module Driver
    module Internal
      # Renders a Float as Java's Double#toString does, so a Types::Vector
      # prints the same on MRI as the Java driver's Vector does on JRuby: the
      # shortest digits that read back as the same value (at least two), in
      # plain notation from 10^-3 up to 10^7 and in "1.0E10" notation outside
      # it. Ruby's Float#to_s picks the same digits and differs only in where it
      # switches notation, so it is the answer wherever the two agree and the
      # source of the digits where they do not.
      module JavaFloatFormat
        SAME_AS_RUBY = (1e-3...1e7)

        def self.call(value)
          magnitude = value.abs
          return value.to_s if SAME_AS_RUBY.cover?(magnitude) || magnitude.zero? || !value.finite?

          "#{'-' if value.negative?}#{scientific(magnitude).join('E')}"
        end

        # ["d.ddd", exponent]. Where one digit would do, Java prints the two
        # closest to the value instead — 4.9E-324, not 5.0E-324.
        def self.scientific(magnitude)
          digits, exponent = shortest_digits(magnitude)
          return ["#{digits[0]}.#{digits[1..]}", exponent] if digits.size > 1

          format('%.1e', magnitude).split('e').then { |mantissa, power| [mantissa, power.to_i] }
        end

        # The significant digits of Float#to_s and the power of ten of the first.
        def self.shortest_digits(magnitude)
          mantissa, power = magnitude.to_s.split('e')
          whole, fraction = mantissa.split('.')
          digits = "#{whole}#{fraction}"
          leading_zeros = digits[/\A0*/].size
          [digits[leading_zeros..].sub(/0+\z/, ''), power.to_i + whole.size - 1 - leading_zeros]
        end

        private_class_method :scientific, :shortest_digits
      end
    end
  end
end
