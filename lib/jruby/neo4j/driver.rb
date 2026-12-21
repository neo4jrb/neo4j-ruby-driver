# frozen_string_literal: true

require 'neo4j-ruby-driver_jars'
require 'neo4j-ruby-driver_loader'

module Neo4j
  # Top-level namespace for the JRuby flavour: imports the org.neo4j.driver
  # Java packages and prepends the Ext mixins that adapt them to the Ruby API.
  module Driver
    Loader.load(:jruby) do |loader|
      impl_root = File.expand_path('..', __dir__)
      loader.ignore(File.expand_path('org', impl_root))
      loader.ignore(File.expand_path('neo4j-ruby-driver_jars.rb', impl_root))
    end

    include_package 'org.neo4j.driver'

    EagerResult = Java::OrgNeo4jDriverInternal::EagerResultValue
    Record = Java::OrgNeo4jDriverInternal::InternalRecord
    Result = Java::OrgNeo4jDriverInternal::InternalResult
    Transaction = Java::OrgNeo4jDriverInternal::DelegatingTransactionContext

    # Mirrors org.neo4j.driver.internal — Java internals the driver reaches
    # into directly, such as DriverFactory and DatabaseName.
    module Internal
      java_import org.neo4j.driver.internal.shaded.bolt.connection.DatabaseName
      java_import org.neo4j.driver.internal.DriverFactory

      # Mirrors org.neo4j.driver.internal.security — the auth-token manager internals.
      module Security
        java_import org.neo4j.driver.internal.security.StaticAuthTokenManager
      end
    end

    # Mirrors org.neo4j.driver.net — public networking types (ServerAddress, resolver).
    module Net
      include_package 'org.neo4j.driver.net'
    end

    # Mirrors org.neo4j.driver.summary — result-summary Java types (counters, notifications, plans).
    module Summary
      include_package 'org.neo4j.driver.summary'
      GqlNotification = Java::OrgNeo4jDriverInternalSummary::InternalGqlNotification
    end

    module Types
      Entity = Java::OrgNeo4jDriverInternal::InternalEntity
      Node = Java::OrgNeo4jDriverInternal::InternalNode
      Path = Java::OrgNeo4jDriverInternal::InternalPath
      Relationship = Java::OrgNeo4jDriverInternal::InternalRelationship
      # Bolt 6.0 forward-compat marker. Aliasing the Java type here lets the
      # testkit backend match it with the same `Neo4j::Driver::Types::
      # UnsupportedType` case MRI uses (which has its own pure-Ruby class).
      UnsupportedType = Java::OrgNeo4jDriverTypes::UnsupportedType
      # Bolt 6.1 UUID. Native java.util.UUID (immutable, value-equal,
      # fromString) — MRI has its own opaque Types::UUID with the same
      # from_string / to_s surface.
      UUID = Java::JavaUtil::UUID
      # Bolt 6.0 VECTOR. The Java driver's types are the contract: Vector is
      # its public supertype interface and the six subtypes are its concrete
      # classes, so `Types::Float32Vector.new([0.1, 0.2])` builds the native
      # object and a vector read from the server is that same class. MRI
      # mirrors them with pure-Ruby classes of the same names.
      Vector = Java::OrgNeo4jDriverTypes::Vector
      Int8Vector = Java::OrgNeo4jDriverInternal::InternalInt8Vector
      Int16Vector = Java::OrgNeo4jDriverInternal::InternalInt16Vector
      Int32Vector = Java::OrgNeo4jDriverInternal::InternalInt32Vector
      Int64Vector = Java::OrgNeo4jDriverInternal::InternalInt64Vector
      Float32Vector = Java::OrgNeo4jDriverInternal::InternalFloat32Vector
      Float64Vector = Java::OrgNeo4jDriverInternal::InternalFloat64Vector
    end
  end
end

Java::JavaUtil::Map.include Neo4j::Driver::Ext::PlainMapConverter
Java::OrgNeo4jDriver::AuthTokens.singleton_class.prepend Neo4j::Driver::Ext::AuthTokens
Java::OrgNeo4jDriver::BookmarkManagers.singleton_class.prepend Neo4j::Driver::Ext::BookmarkManagers
Java::OrgNeo4jDriver::ClientCertificates.singleton_class.prepend Neo4j::Driver::Ext::ClientCertificates
Java::OrgNeo4jDriver::GraphDatabase.singleton_class.prepend Neo4j::Driver::Ext::GraphDatabase
Java::OrgNeo4jDriver::Query.prepend Neo4j::Driver::Ext::Query
Java::OrgNeo4jDriverTypes::Vector.include Neo4j::Driver::Ext::Vector
Neo4j::Driver::Ext::Vector::LAYOUTS.each_key { it.extend Neo4j::Driver::Ext::Vector::ClassMethods }
Java::OrgNeo4jDriverInternal::DelegatingTransactionContext.prepend Neo4j::Driver::Ext::Internal::AbstractQueryRunner
Java::OrgNeo4jDriverInternal::DriverFactory.prepend Neo4j::Driver::Ext::Internal::DriverFactory
Java::OrgNeo4jDriverInternal::EagerResultValue.prepend Neo4j::Driver::Ext::Internal::EagerResultValue
Java::OrgNeo4jDriverInternal::InternalDriver.prepend Neo4j::Driver::Ext::InternalDriver
Java::OrgNeo4jDriverInternal::InternalEntity.include Neo4j::Driver::Ext::InternalEntity
Java::OrgNeo4jDriverInternal::InternalNode.prepend Neo4j::Driver::Ext::InternalNode
Java::OrgNeo4jDriverInternal::InternalNotificationSeverity.include Neo4j::Driver::Ext::Internal::InternalNotificationSeverity
Java::OrgNeo4jDriverInternal::InternalPath.include Neo4j::Driver::Ext::StartEndNaming
Java::OrgNeo4jDriverInternal::InternalPath::SelfContainedSegment.include Neo4j::Driver::Ext::StartEndNaming
Java::OrgNeo4jDriverInternal::InternalRecord.prepend Neo4j::Driver::Ext::InternalRecord
Java::OrgNeo4jDriverInternal::InternalRelationship.prepend Neo4j::Driver::Ext::InternalRelationship
Java::OrgNeo4jDriverInternal::InternalUnsupportedType.prepend Neo4j::Driver::Ext::UnsupportedType
Java::OrgNeo4jDriverInternal::InternalResult.prepend Neo4j::Driver::Ext::InternalResult
Java::OrgNeo4jDriverInternal::InternalSession.prepend Neo4j::Driver::Ext::InternalSession
Java::OrgNeo4jDriverInternal::InternalTransaction.prepend Neo4j::Driver::Ext::InternalTransaction
Java::OrgNeo4jDriverInternalSecurity::InternalAuthToken.include Neo4j::Driver::Ext::AuthToken
Java::OrgNeo4jDriverInternalShadedBoltConnectionRoutedImplCluster::RoutingTableRegistryImpl.include Neo4j::Driver::Ext::Internal::Cluster::RoutingTableRegistryImpl
Java::OrgNeo4jDriverInternalSummary::InternalGqlNotification.prepend Neo4j::Driver::Ext::Internal::Summary::InternalGqlNotification
Java::OrgNeo4jDriverInternalSummary::InternalGqlStatusObject.prepend Neo4j::Driver::Ext::Internal::Summary::InternalGqlStatusObject
Java::OrgNeo4jDriverInternalSummary::InternalNotification.prepend Neo4j::Driver::Ext::Internal::Summary::InternalNotification
Java::OrgNeo4jDriverInternalSummary::InternalPlan.prepend Neo4j::Driver::Ext::Internal::Summary::InternalPlan
Java::OrgNeo4jDriverInternalSummary::InternalQueryProfile.prepend Neo4j::Driver::Ext::Internal::Summary::InternalQueryProfile
Java::OrgNeo4jDriverInternalSummary::InternalResultSummary.prepend Neo4j::Driver::Ext::Internal::Summary::InternalResultSummary
Java::OrgNeo4jDriverInternalValue::ValueAdapter.include Neo4j::Driver::Ext::RubyConverter
Java::OrgNeo4jDriverObservationMetricsInternal::InternalConnectionPoolMetrics.include Neo4j::Driver::Ext::Internal::Metrics::InternalConnectionPoolMetrics
