require_relative '../spec_helper'

describe Oxidized::Node::Stats do
  before do
    Oxidized.asetus = Asetus.new
    @stats = Oxidized::Node::Stats.new
    @stats.add stub(status: :success, start: Time.at(1), end: Time.at(2), time: 1)
    @stats.add stub(status: :no_connection, start: Time.at(3), end: Time.at(4), time: 1)
  end

  describe '#to_h' do
    it 'returns the counters, the history per status and the mtimes' do
      hash = @stats.to_h
      _(hash[:counter]).must_equal({ success: 1, no_connection: 1 })
      _(hash[:history].keys).must_equal %i[success no_connection]
      _(hash[:history][:success]).must_equal [{ start: Time.at(1), end: Time.at(2), time: 1 }]
      _(hash[:mtimes].size).must_equal Oxidized::Node::Stats::MAX_STAT
    end

    it 'returns a copy of the counters' do
      counter = @stats.to_h[:counter]
      _(counter).wont_be_same_as @stats.get_counter
      counter[:success] += 1
      counter[:timeout] = 3

      _(@stats.get_counter).must_equal({ success: 1, no_connection: 1 })
    end

    it 'returns counters without default value' do
      _(@stats.to_h[:counter][:timeout]).must_be_nil
      _(@stats.get_counter(:timeout)).must_equal 0
    end

    it 'returns a copy of the history and the mtimes' do
      @stats.update_mtime
      hash = @stats.to_h
      hash[:history][:success] << {}
      hash[:history][:success].first[:end].utc
      hash[:mtimes].last.localtime('+05:00')

      _(@stats.get(:success).size).must_equal 1
      _(@stats.get(:success).first[:end].utc?).must_equal false
      _(@stats.mtime.utc?).must_equal true
    end
  end
end
