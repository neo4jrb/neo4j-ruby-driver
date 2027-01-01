# frozen_string_literal: true

# The flavour-agnostic contract is covered by spec/shared; this only pins that
# on JRuby a vector is the Java driver's own object, built and read without an
# adapter in between.
RSpec.describe Neo4j::Driver::Types::Float32Vector do
  it 'is the Java driver class, and an org.neo4j.driver.types.Vector' do
    vector = described_class.new([1.5, -0.25])

    expect(vector.java_class.name).to eq('org.neo4j.driver.internal.InternalFloat32Vector')
    expect(vector).to be_a(Java::OrgNeo4jDriverTypes::Float32Vector)
  end
end
