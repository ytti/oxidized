module Oxidized
  module Output
    def self.clean_obsolete_nodes(active_nodes)
      return unless Oxidized.config.output.clean_obsolete_nodes?

      output_name = Oxidized.config.output.default
      output = Oxidized.mgr.add_output output_name
      output[output_name].clean_obsolete_nodes(active_nodes)
    end

    class Output
      include SemanticLogger::Loggable

      class NoConfig < OxidizedError; end

      # Outputs override the methods they support. fetch and version raise
      # ConfigNotFound, get_version and get_diff raise VersionNotFound.
      def fetch(_node, _group)
        raise NotSupported, "output #{self.class} does not support fetch"
      end

      def version(_node, _group)
        raise NotSupported, "output #{self.class} does not support version"
      end

      def get_version(_node, _group, _oid)
        raise NotSupported, "output #{self.class} does not support get_version"
      end

      def get_diff(_node, _group, _oid1, _oid2)
        raise NotSupported, "output #{self.class} does not support get_diff"
      end

      def cfg_to_str(cfg)
        cfg.select { |h| h[:type] == 'cfg' }.map { |h| h[:data] }.join
      end

      def self.clean_obsolete_nodes(_active_nodes)
        logger.warn "clean_obsolete_nodes is not implemented for #{name}"
      end
    end
  end
end
