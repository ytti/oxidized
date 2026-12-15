module Oxidized
  class Node
    class Stats
      attr_reader :mtimes

      MAX_STAT = 10

      # @param [Job] job job whose information add to stats
      # @return [void]
      def add(job)
        stat = {
          start: job.start,
          end:   job.end,
          time:  job.time
        }
        @stats[job.status] ||= []
        @stats[job.status].shift if @stats[job.status].size >= @history_size
        @stats[job.status].push stat
        @stats[:counter][job.status] += 1
      end

      # @param [Symbol] status stats for specific status
      # @return [Hash,Array] Hash of stats for every status or Array of stats for specific status
      def get(status = nil)
        status ? @stats[status] : @stats
      end

      def get_counter(counter = nil)
        counter ? @stats[:counter][counter] : @stats[:counter]
      end

      def successes
        @stats[:counter][:success]
      end

      def failures
        @stats[:counter].reduce(0) { |m, h| h[0] == :success ? m : m + h[1] }
      end

      def mtime
        mtimes.last || "unknown"
      end

      # @return [Hash] deep copy of the counters, the job history per status and
      #   the mtimes (only the recorded ones, oldest first)
      def to_h
        history = @stats.except(:counter)
        {
          # Hash#to_h returns self, merge returns a copy without the default value
          counter: {}.merge(@stats[:counter]),
          history: history.transform_values { |jobs| jobs.map { |job| job.transform_values(&:dup) } },
          mtimes:  @mtimes.map(&:dup)
        }
      end

      def update_mtime
        @mtimes.push Time.now.utc
        @mtimes.shift if @mtimes.size > @history_size
      end

      private

      def initialize
        @history_size = Oxidized.config.stats.history_size? || MAX_STAT
        @mtimes = []
        @stats  = {}
        @stats[:counter] = Hash.new 0
      end
    end
  end
end
