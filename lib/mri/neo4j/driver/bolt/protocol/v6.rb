# frozen_string_literal: true

module Neo4j
  module Driver
    module Bolt
      module Protocol
        # Bolt 6.0. HELLO / LOGON / TELEMETRY shapes are unchanged vs
        # 5.8; the major bump exists to (a) gate the manifest as the
        # only supported negotiation path and (b) introduce two new
        # server-pushed struct types in result records:
        #   - VECTOR     0x56 — packed numeric array; 2 fields
        #                       (element-type byte, raw bytes).
        #   - UNSUPPORTED 0x3F — forward-compat marker; 4 fields
        #                       (name, min_major, min_minor, extra-map whose
        #                       optional `message` key carries a server note).
        #
        # VECTOR hydrates to (and Types::Vector packs as) the structure above
        # (Feature:API:Type.Vector); UNSUPPORTED hydrates to
        # Types::UnsupportedType (Feature:API:Type.UnsupportedType).
        class V6 < V58
          VECTOR_SIGNATURE = 0x56
          UNSUPPORTED_SIGNATURE = 0x3F
          # VECTOR element-type field => the Types::Vector subtype it denotes.
          # The field is one byte, the PackStream marker of the matching scalar
          # (0xC6 is the otherwise unused FLOAT_32 marker).
          VECTOR_TYPES = {
            "\xC8".b => Types::Int8Vector, "\xC9".b => Types::Int16Vector, "\xCA".b => Types::Int32Vector,
            "\xCB".b => Types::Int64Vector, "\xC6".b => Types::Float32Vector, "\xC1".b => Types::Float64Vector
          }.freeze

          def customize_hydration(unpacker)
            super
            unpacker.register_hydration_handler(VECTOR_SIGNATURE) { hydrate_vector(*it) }
            unpacker.register_hydration_handler(UNSUPPORTED_SIGNATURE) do |fields|
              # fields[3] is an extra map (symbol keys) whose :message is the
              # optional server note. Guard the type so a malformed/absent
              # 4th field can't crash hydration — the whole point of a
              # forward-compat marker is to survive the unexpected.
              extra = fields[3].is_a?(Hash) ? fields[3] : {}
              Types::UnsupportedType.new(fields[0], fields[1], fields[2], extra[:message])
            end
          end

          private

          # An element-type field that is not exactly one known byte (unknown,
          # empty, longer, or not a String) is a protocol violation.
          def hydrate_vector(type_marker, data)
            vector_type = VECTOR_TYPES.fetch(type_marker) do
              raise Exceptions::ProtocolException, "Unknown VECTOR element type marker: #{type_marker.inspect}"
            end
            vector_type.from_bytes(data)
          end
        end
      end
    end
  end
end
