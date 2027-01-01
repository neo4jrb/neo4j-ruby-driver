# frozen_string_literal: true

module Neo4j
  module Driver
    module Types
      # A vector of single-precision floats — the Java driver's Float32Vector.
      class Float32Vector < Vector
        include Internal::FloatVectorElements

        DIRECTIVE = 'g'
        WIDTH = 4
        NEO4J_TYPE = 'FLOAT32'
        JAVA_TYPE = 'float'
        MAX = 3.4028234663852886e38
        # Doubles just above MAX that still round to it rather than to Infinity:
        # up to, not including, the midpoint to the next (unrepresentable) step.
        ROUNDS_TO_MAX = (MAX...3.4028235677973366e38)

        # The Float that String#pack('g') turns into the float32 nearest to
        # `float`. pack rounds to nearest by itself, except that it sends every
        # double above MAX to Infinity — so 3.4028235e38, the usual way to
        # write the largest float32, would not survive it.
        def self.packable(float)
          return float unless ROUNDS_TO_MAX.cover?(float.abs)

          float.negative? ? -MAX : MAX
        end

        # Rounds a Float to the nearest float32, as Java's (float) cast does.
        def self.narrow(float) = [packable(float)].pack(DIRECTIVE).unpack1(DIRECTIVE)

        # The Float with the fewest digits that still rounds to the float32
        # `float` — what Java's Float#toString prints, where Float#to_s would
        # print all the digits of the widened double (0.1 as
        # 0.10000000149011612). Nine digits always suffice, and more digits
        # only bring the rounded candidate closer, so the count is found by
        # bisection.
        def self.shortest(float)
          return float unless float.finite?

          precision = (1..8).bsearch { narrow(rounded(float, it)) == float }
          farther(float, precision - 1) || rounded(float, precision)
        end

        def self.rounded(float, precision) = Float(format('%.*e', precision, float))

        # For a power of two (no mantissa bits set), `float` cut to `precision`
        # and stepped away from zero, if that reads back as `float`: there is
        # more room on that side than towards zero, so it can with one digit
        # fewer than rounding needs.
        def self.farther(float, precision)
          return unless precision.positive? && [float].pack(DIRECTIVE).unpack1('N').nobits?(0x7fffff)

          mantissa, exponent = format('%.*e', precision, float).split('e')
          digits = mantissa.delete('.').to_i
          stepped = Float("#{digits + (digits <=> 0)}e#{exponent.to_i - precision}")
          stepped if narrow(stepped) == float
        end
        private_class_method :rounded, :farther

        private

        def coerce(elements) = super.map(&self.class.method(:packable))
      end
    end
  end
end
