# frozen_string_literal: true

# The contract is the Java driver's Vector, which the JRuby flavour uses
# directly; these examples hold the MRI classes to the same behaviour.
RSpec.describe Neo4j::Driver::Types::Vector do
  types = Neo4j::Driver::Types
  subject(:vector) { types::Int16Vector.new([1, -2, 32_767]) }

  it 'exposes its length and elements' do
    expect(vector.length).to eq(3)
    expect(vector.to_array).to eq([1, -2, 32_767])
  end

  it 'is the supertype of the six vector types' do
    vectors = [types::Int8Vector, types::Int16Vector, types::Int32Vector, types::Int64Vector,
               types::Float32Vector, types::Float64Vector].map { it.new([1]) }

    expect(vectors).to all(be_a(described_class))
  end

  {
    types::Int8Vector => [[-128, 0, 127], 1],
    types::Int16Vector => [[-32_768, 32_767], 2],
    types::Int32Vector => [[-2_147_483_648, 2_147_483_647], 4],
    types::Int64Vector => [[-9_223_372_036_854_775_808, 9_223_372_036_854_775_807], 8],
    types::Float32Vector => [[1.5, -0.25, Float::INFINITY], 4],
    types::Float64Vector => [[Math::PI, -0.0, Float::MAX], 8]
  }.each do |type, (elements, width)|
    it "round-trips #{type.name.split('::').last.delete_prefix('Internal')} elements through its wire bytes" do
      vector = type.new(elements)

      expect(vector.data.bytesize).to eq(elements.size * width)
      expect(type.from_bytes(vector.data)).to eq(vector)
      expect(vector.to_array).to eq(elements)
    end
  end

  it 'holds the elements in their big-endian wire encoding' do
    expect(vector.data).to eq("\x00\x01\xff\xfe\x7f\xff".b)
  end

  it 'keeps a NaN payload bit-exact from bytes to bytes' do
    signalling_nan = "\x7f\x88\x42\x25".b

    expect(types::Float32Vector.from_bytes(signalling_nan).data).to eq(signalling_nan)
  end

  it 'builds an empty vector' do
    expect(types::Int8Vector.new([]).length).to eq(0)
    expect(types::Float64Vector.from_bytes('').to_array).to eq([])
  end

  describe 'element conversion' do
    it 'stores Integer elements of a float vector as floats' do
      expect(types::Float64Vector.new([1, 2]).to_array).to eq([1.0, 2.0])
    end

    it 'rounds Float32Vector elements to single precision' do
      expect(types::Float32Vector.new([0.1]).to_array.first).to eq([0.1].pack('g').unpack1('g'))
    end

    it 'truncates Float elements of an integer vector' do
      expect(types::Int8Vector.new([127.9, -1.9]).to_array).to eq([127, -1])
    end

    it 'reads nil as zero' do
      expect(types::Int32Vector.new([nil]).to_array).to eq([0])
      expect(types::Float32Vector.new([nil]).to_array).to eq([0.0])
    end

    it 'rejects integers outside the element type instead of wrapping them' do
      expect { types::Int8Vector.new([0, 128]) }.to raise_error(RangeError, 'too big for byte: 128')
      expect { types::Int16Vector.new([-32_769]) }.to raise_error(RangeError, 'too big for short: -32769')
      expect { types::Int32Vector.new([2**31]) }.to raise_error(RangeError, 'too big for int: 2147483648')
      expect { types::Int64Vector.new([2**63]) }.to raise_error(RangeError)
    end

    it 'rejects elements that are not numbers' do
      expect { types::Int8Vector.new(['1']) }.to raise_error(TypeError, 'cannot convert instance of String to byte')
      expect { types::Float64Vector.new(['1']) }
        .to raise_error(TypeError, 'cannot convert instance of String to double')
    end
  end

  it 'rounds a Float32Vector element to the nearest float32, overflowing to Infinity only past the midpoint' do
    expect(types::Float32Vector.new([3.4028235e38, -3.4028235e38, 1e39]).to_array)
      .to eq([3.4028234663852886e38, -3.4028234663852886e38, Float::INFINITY])
  end

  describe 'value equality' do
    it 'is == and eql? a vector of the same type and elements' do
      expect(vector).to eq(types::Int16Vector.new([1, -2, 32_767]))
      expect(vector).to eql(types::Int16Vector.from_bytes(vector.data))
    end

    it 'differs from a vector with other elements or of another type' do
      expect(vector).not_to eq(types::Int16Vector.new([1, -2, 0]))
      expect(types::Int8Vector.new([1])).not_to eq(types::Int16Vector.new([1]))
    end

    it 'does not equal its elements array' do
      expect(vector).not_to eq([1, -2, 32_767])
    end

    it 'hashes equal for equal vectors, so it works as a Hash key' do
      expect({ vector => :found }[types::Int16Vector.new([1, -2, 32_767])]).to eq(:found)
    end

    it 'treats differing NaN payloads as equal, even when frozen' do
      quiet = types::Float32Vector.from_bytes("\x7f\xc0\x00\x00".b).freeze
      signalling = types::Float32Vector.from_bytes("\x7f\x80\x00\x01".b)

      expect(quiet).to eq(signalling)
      expect(quiet).to eql(signalling)
      expect({ quiet => :found }[signalling]).to eq(:found)
    end

    it 'keeps +0.0 and -0.0 distinct' do
      expect(types::Float32Vector.new([0.0])).not_to eq(types::Float32Vector.new([-0.0]))
    end
  end

  describe '#to_s' do
    it 'renders the Cypher vector literal with the Neo4j element type' do
      expect(types::Int8Vector.new([1, 2, 3]).to_s).to eq('vector([1, 2, 3], 3, INTEGER8 NOT NULL)')
      expect(types::Int16Vector.new([]).to_s).to eq('vector([], 0, INTEGER16 NOT NULL)')
      expect(types::Int32Vector.new([-1]).to_s).to eq('vector([-1], 1, INTEGER32 NOT NULL)')
      expect(types::Int64Vector.new([2**63 - 1]).to_s).to eq('vector([9223372036854775807], 1, INTEGER NOT NULL)')
    end

    it 'renders float32 elements at single precision, in Java notation' do
      elements = [0.1, 1e10, 1.0e-4, 12_345_678.0, 1_234_567.0, 0.001, 100.0, -0.0, 3.4028235e38, 1.0e-45, 0.3]

      expect(types::Float32Vector.new(elements).to_s).to eq(
        'vector([0.1, 1.0E10, 1.0E-4, 1.2345678E7, 1234567.0, 0.001, 100.0, -0.0, 3.4028235E38, 1.4E-45, 0.3], ' \
        '11, FLOAT32 NOT NULL)'
      )
    end

    it 'renders float64 elements in Java notation' do
      elements = [0.1, 1e10, 1.0e-4, 0.002, Math::PI, 5e-324, Float::MAX, 1e23, 1.0e7, 9_999_999.0]

      expect(types::Float64Vector.new(elements).to_s).to eq(
        'vector([0.1, 1.0E10, 1.0E-4, 0.002, 3.141592653589793, 4.9E-324, 1.7976931348623157E308, 1.0E23, 1.0E7, ' \
        '9999999.0], 10, FLOAT NOT NULL)'
      )
    end

    # A power of two has an uneven rounding interval; Java prints the shortest
    # decimal inside it, which is not always the value rounded to that length.
    it 'renders powers of two as the Java driver does' do
      expect(types::Float32Vector.new([2.0**-96, -(2.0**87), 2.0**-149, 0.5]).to_s)
        .to eq('vector([1.2621775E-29, -1.5474251E26, 1.4E-45, 0.5], 4, FLOAT32 NOT NULL)')
      expect(types::Float64Vector.new([2.0**-1017, 2.0**-10]).to_s)
        .to eq('vector([7.120236347223045E-307, 9.765625E-4], 2, FLOAT NOT NULL)')
    end

    it 'renders NaN and the infinities by name' do
      expect(types::Float64Vector.new([Float::NAN, Float::INFINITY, -Float::INFINITY]).to_s)
        .to eq('vector([NaN, Infinity, -Infinity], 3, FLOAT NOT NULL)')
    end
  end
end
