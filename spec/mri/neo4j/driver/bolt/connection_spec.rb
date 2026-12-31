# frozen_string_literal: true

require 'timeout'

RSpec.describe Neo4j::Driver::Bolt::Connection do
  subject(:connection) { described_class.new('bolt://localhost:7687', nil) }

  describe 'reader-thread failure fan-out' do
    # The dedicated reader is the sole socket reader; its contract is that if it
    # ever dies it MUST wake every waiter via #fan_out, or consumers parked on
    # @inbox.pop / buffer.await / #wait_quiescent hang forever. A reply is
    # expected (in_flight == 1) so the loop runs #advance instead of parking.
    let(:wire) { instance_double(Neo4j::Driver::Bolt::Wire, in_flight: 1, fail_pending: nil) }

    before { connection.instance_variable_set(:@wire, wire) }

    def run_reader
      # The real reader runs on its own Thread; drive the loop body directly here.
      Timeout.timeout(5) { connection.send(:reader_loop) }
    end

    it 'fans a StandardError out to waiters' do
      boom = Neo4j::Driver::Exceptions::ServiceUnavailableException.new('socket reset')
      allow(connection).to receive(:advance).and_raise(boom)

      expect { run_reader }.not_to raise_error
      expect(connection.instance_variable_get(:@broken_error)).to be(boom)
      expect(connection.instance_variable_get(:@inbox)).to be_closed
      expect(wire).to have_received(:fail_pending).with(boom)
    end

    # JRuby's socket layer can surface a raw Java-proxy exception (e.g.
    # ClosedChannelException) that is NOT a Ruby StandardError. A StandardError-only
    # rescue would miss it, the reader would die silently, and every waiter would
    # hang (the 30-min mri-on-jruby CI timeout). The reader must fan it out too.
    it 'fans a non-StandardError out instead of dying silently' do
      # A non-StandardError stands in for JRuby's Java-proxy socket exceptions
      # (ScriptError < Exception, but NOT < StandardError — so `rescue StandardError`
      # would miss it, exactly like a raw ClosedChannelException).
      java_like = Class.new(ScriptError)
      allow(connection).to receive(:advance).and_raise(java_like, 'simulated ClosedChannelException')

      expect { run_reader }.not_to raise_error
      expect(connection.instance_variable_get(:@broken_error)).to be_a(java_like)
      expect(connection.instance_variable_get(:@inbox)).to be_closed
      expect(wire).to have_received(:fail_pending)
    end
  end
end
