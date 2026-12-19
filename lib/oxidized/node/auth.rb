module Oxidized
  class Node
    # The credentials of a node: { usernames: [...], passwords: [...] }, two
    # lists paired by position.
    #
    # Before credentials lists, models read @node.auth[:username] and
    # @node.auth[:password], and oxidized-script set them. These keys are
    # deprecated: they still work on the pair of Node#auth_index and log a
    # warning once per caller.
    class Auth < Hash
      include SemanticLogger::Loggable

      LEGACY_KEYS = %i[username password].freeze
      @warned = {}
      @warned_lock = Mutex.new

      class << self
        # Warns once per deprecated key and caller location
        def deprecated(key, location)
          @warned_lock.synchronize do
            return if @warned[[key, location]]

            @warned[[key, location]] = true
          end
          logger.warn "auth[:#{key}] is deprecated, planned removal: December 2027. " \
                      "Use Node##{key} to read it or Node#credentials= to set it (called from #{location})"
        end
      end

      def initialize(node, usernames, passwords)
        super()
        @node = node
        store(:usernames, usernames)
        store(:passwords, passwords)
      end

      # @deprecated auth[:username] and auth[:password], use Node#username and
      #   Node#password
      def [](key)
        return super unless LEGACY_KEYS.include?(key)

        self.class.deprecated(key, caller_locations(1, 1).first.to_s)
        @node.public_send(key)
      end

      # @deprecated auth[:username]= and auth[:password]=, use
      #   Node#credentials=. Replaces the credentials with the single pair of
      #   auth_index, its username or password changed
      def []=(key, value)
        unless LEGACY_KEYS.include?(key)
          super
          return
        end

        self.class.deprecated(key, caller_locations(1, 1).first.to_s)
        pair = [@node.username, @node.password]
        pair[LEGACY_KEYS.index(key)] = value
        @node.credentials = [pair]
      end
    end
  end
end
