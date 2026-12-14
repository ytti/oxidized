module Oxidized
  module Extensions
    # Thread-safe API for extensions (e.g. oxidized-web).
    #
    # It returns plain data (deep copies), never internal objects. Node lookups
    # run under the lock of Nodes, output I/O (git reads, diffs) outside of it.
    module API
      # Current version, increased when methods are added
      VERSION = 1
      # Extensions registering an older api_version are rejected
      MIN_VERSION = 1
      # Extensions registering an older api_version log a deprecation warning
      MIN_RECOMMENDED_VERSION = 1

      class << self
        # Core attaches the API to its nodes at startup
        def attach(nodes)
          @nodes = nodes
        end

        # For specs
        def reset
          @nodes = nil
        end

        # @deprecated Only for oxidized-web <= 0.19.0, which needs Nodes.
        #   Removed together with the legacy path of Extensions.load
        def legacy_nodes
          nodes_or_raise
        end

        # Methods taking a node name accept its IP address as well. When the
        # name exists in several groups (e.g. one device backed up at two
        # sites), group selects the node: a group name, nil for the node without
        # group, or :any (default). With :any, AmbiguousNode is raised when the
        # name exists in several groups.

        # @return [Array<Hash>] all nodes
        def nodes
          synchronize { |nodes| nodes.map { |node| deep_copy(node.serialize) } }
        end

        # @return [Hash]
        def node(name, group: :any)
          synchronize { |nodes| deep_copy(nodes.find_node(name, group).serialize) }
        end

        # @return [Array<Hash>] { name:, group:, counter:, history:, mtimes: } per node
        def node_stats
          synchronize do |nodes|
            nodes.map { |node| { name: node.name, group: node.group, **node.stats.to_h } }
          end
        end

        # @return [String] the current configuration of the node
        def stored_config(name, group: :any)
          node, output = node_output(name, group)
          output.fetch(node, node.group)
        end

        # @return [Array<Hash>] stored versions ({ oid:, time:, author:, message: })
        def stored_versions(name, group: :any)
          node, output = node_output(name, group)
          deep_copy(output.version(node, node.group))
        end

        # @return [String] the configuration of the node at version oid
        def stored_config_version(name, oid, group: :any)
          node, output = node_output(name, group)
          output.get_version(node, node.group, oid)
        end

        # @return [Hash] { patch:, stat: [additions, deletions] }, oid1
        #   compared to oid2 or to its parent
        def stored_diff(name, oid1, oid2 = nil, group: :any)
          node, output = node_output(name, group)
          deep_copy(output.get_diff(node, node.group, oid1, oid2))
        end

        # Schedules the node for an immediate backup. With group :any, every
        # node with this name is scheduled.
        def trigger_backup(name, group: :any, user: nil, email: nil, msg: nil, from: nil)
          opt = { 'user' => user, 'email' => email, 'msg' => msg, 'from' => from }
          nodes_or_raise.next(name, opt, group: group)
        end

        # Reloads all nodes, or only the nodes with the given name or IP address
        # (in every group), from the source
        def reload_source(node_name: nil)
          nodes_or_raise.load(node_name)
        end

        private

        def nodes_or_raise
          @nodes || raise(OxidizedError, 'API not attached')
        end

        # Yields the nodes while holding their lock, so the worker cannot
        # change the list during the block. The worker waits meanwhile: keep
        # the block short and do no I/O in it.
        def synchronize
          nodes = nodes_or_raise
          nodes.synchronize { yield nodes }
        end

        # The node is only read by the output (name, repo), so the output I/O
        # can run outside the lock. Outputs raise NotSupported for methods
        # they do not implement.
        def node_output(name, group)
          node = synchronize { |nodes| nodes.find_node(name, group) }
          [node, node.output.new]
        end

        def deep_copy(obj)
          case obj
          when Hash then obj.transform_values { |value| deep_copy(value) }
          when Array then obj.map { |value| deep_copy(value) }
          else obj.dup
          end
        end
      end
    end
  end
end
