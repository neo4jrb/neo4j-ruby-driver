# frozen_string_literal: true

module TestkitBackend
  # Serialises driver values (scalars, temporals, nodes, relationships, paths,
  # maps, lists, vectors, unsupported types) into testkit's Cypher* JSON entity
  # shapes returned to the test runner.
  module Conversion
    # testkit CypherVector dtype => driver Types::Vector subtype.
    VECTOR_TYPES = {
      'i8' => Neo4j::Driver::Types::Int8Vector, 'i16' => Neo4j::Driver::Types::Int16Vector,
      'i32' => Neo4j::Driver::Types::Int32Vector, 'i64' => Neo4j::Driver::Types::Int64Vector,
      'f32' => Neo4j::Driver::Types::Float32Vector, 'f64' => Neo4j::Driver::Types::Float64Vector
    }.freeze

    def to_testkit(object)
      case object
      when nil
        named_entity('CypherNull')
      when TrueClass, FalseClass
        value_entity('CypherBool', object)
      when Integer
        value_entity('CypherInt', object)
      when Float
        value_entity('CypherFloat', float_encode(object))
      when Neo4j::Driver::Types::UUID
        value_entity('CypherUUID', object.to_s)
      when String
        if object.encoding == Encoding::BINARY
          value_entity('CypherBytes', hex(object))
        else
          value_entity('CypherString', object)
        end
      when Date
        named_entity('CypherDate', **map_of(object, :year, :month, :day))
      when Neo4j::Driver::Types::OffsetTime
        named_entity('CypherTime', hour: object.hour, minute: object.minute, second: object.second,
                                   nanosecond: object.nanosecond, 'utc_offset_s' => object.tz_offset_seconds)
      when Neo4j::Driver::Types::LocalTime
        named_entity('CypherTime', hour: object.hour, minute: object.minute, second: object.second,
                                   nanosecond: object.nanosecond)
      when Neo4j::Driver::Types::LocalDateTime
        named_entity('CypherDateTime', year: object.year, month: object.month, day: object.day,
                                       hour: object.hour, minute: object.minute, second: object.second,
                                       nanosecond: object.nanosecond)
      when Neo4j::Driver::Types::Duration
        named_entity('CypherDuration', months: object.months, days: object.days,
                                       seconds: object.seconds, nanoseconds: object.nanoseconds)
      when Time
        # JRuby returns a Time whose `zone` is the TZInfo::Timezone for a
        # named zone (nil for offset-only) — `identifier` is the IANA id;
        # MRI's TimeWithZone exposes it via `time_zone.name`.
        named_entity('CypherDateTime', **map_of(object, :year, :month, :day, :hour), minute: object.min,
                                                                                     second: object.sec, nanosecond: object.nsec, 'utc_offset_s' => object.utc_offset, 'timezone_id' => object.zone.try(:identifier) || object.try(:time_zone)&.name)
      when Symbol
        to_testkit(object.to_s)
      when Neo4j::Driver::Types::Vector
        named_entity('CypherVector', dtype: VECTOR_TYPES.key(object.class), data: hex(object.data))
      when Neo4j::Driver::Types::Path
        named_entity('Path', nodes: to_testkit(object.nodes), relationships: to_testkit(object.relationships))
      when Hash
        value_entity('CypherMap', object.transform_values(&method(:to_testkit)))
      when Enumerable
        value_entity('CypherList', object.map(&method(:to_testkit)))
      when Neo4j::Driver::Types::Node
        named_entity('Node', id: to_testkit(object.id), elementId: to_testkit(object.element_id),
                             labels: to_testkit(object.labels), props: to_testkit(object.properties))
      when Neo4j::Driver::Types::Relationship
        named_entity('Relationship', id: to_testkit(object.id), elementId: to_testkit(object.element_id),
                                     startNodeId: to_testkit(object.start_node_id), endNodeId: to_testkit(object.end_node_id),
                                     startNodeElementId: to_testkit(object.start_node_element_id),
                                     endNodeElementId: to_testkit(object.end_node_element_id),
                                     type: to_testkit(object.type), props: to_testkit(object.properties))
      when Neo4j::Driver::Types::UnsupportedType
        # A value whose type is newer than the driver understands (name +
        # the protocol version that introduced it + optional server note).
        # One case for both flavours: MRI's pure-Ruby type and, aliased in
        # lib/jruby, the Java type — whose #message is unwrapped to a plain
        # nilable there (ext/unsupported_type.rb) so both APIs match.
        named_entity('CypherUnsupportedType', name: object.name,
                                              minimumProtocol: object.min_protocol_version,
                                              message: object.message)
      when Neo4j::Driver::Types::UnresolvableZonedDateTime
        # A datetime whose zone id the driver couldn't resolve — using it
        # raises the driver error (naming the zone), which the request
        # rescue maps to a DriverError for the client. Deferred to here so
        # the connection survived hydration and the tx can roll back.
        raise object.error
      else
        raise "Not implemented #{object.class.name}:#{object.inspect}"
      end
    end

    def float_encode(f)
      case f
      when Float::NAN, -Float::INFINITY
        f.to_s
      when Float::INFINITY
        "+#{f}"
      else
        f
      end
    end

    private

    # testkit's byte encoding: space-separated lower-case hex pairs.
    def hex(bytes) = bytes.unpack1('H*').scan(/../).join(' ')

    def map_of(object, *keys)
      keys.to_h { |key| [key, object.send(key)] }
    end
  end
end
