require_relative '../spec_helper'

describe Oxidized::Node::Stats do
  before do
    Oxidized.asetus = Asetus.new
    @stats = Oxidized::Node::Stats.new
    @stats.add stub(status: :success, start: Time.at(1), end: Time.at(2), time: 1)
    @stats.add stub(status: :no_connection, start: Time.at(3), end: Time.at(4), time: 1)
  end

  describe '#add' do
    it 'keeps at most history_size jobs per status' do
      12.times { |i| @stats.add stub(status: :success, start: Time.at(i), end: Time.at(i), time: 0) }
      history = @stats.get(:success)
      _(history.size).must_equal 10
      _(history.last[:start]).must_equal Time.at(11)
      _(@stats.get_counter(:success)).must_equal 13
    end
  end

  describe '#mtime' do
    it 'returns "unknown" when no mtime has been recorded' do
      _(@stats.mtime).must_equal 'unknown'
    end

    it 'returns the last recorded mtime' do
      @stats.update_mtime
      _(@stats.mtime).must_be_kind_of Time
    end
  end

  describe '#update_mtime' do
    it 'keeps at most history_size mtimes' do
      12.times { @stats.update_mtime }
      _(@stats.mtimes.size).must_equal 10
    end
  end

  describe '#to_h' do
    it 'returns the counters, the history per status and the mtimes' do
      hash = @stats.to_h
      _(hash[:counter]).must_equal({ success: 1, no_connection: 1 })
      _(hash[:history].keys).must_equal %i[success no_connection]
      _(hash[:history][:success]).must_equal [{ start: Time.at(1), end: Time.at(2), time: 1 }]
      _(hash[:mtimes]).must_equal []
    end

    it 'returns only the recorded mtimes' do
      2.times { @stats.update_mtime }
      _(@stats.to_h[:mtimes].size).must_equal 2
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
