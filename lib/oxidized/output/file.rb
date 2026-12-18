module Oxidized
  module Output
    # ruby's File class must be accessed with ::File to avoid name conflicts
    class File < Output
      require 'fileutils'
      require 'pathname'

      class PathError < OxidizedError; end

      attr_reader :commitref

      def initialize
        super
        @cfg = Oxidized.config.output.file
      end

      def setup
        return unless @cfg.empty?

        Oxidized.asetus.user.output.file.directory = ::File.join(Config::ROOT, 'configs')
        Oxidized.asetus.save :user
        raise NoConfig, "no output file config, edit #{Oxidized::Config.configfile}"
      end

      # node: node name (String)
      # outputs: Oxidized::Models::Outputs
      # opts: dict of optional parameters:
      #  - group: node group
      #  - significant_changes:
      #      nil / not set / true  -> store as usual
      #      false                 -> do not store
      def store(node, outputs, opt = {})
        return false if opt[:significant_changes] == false

        dir = self.class.group_dir(opt[:group])
        file = self.class.node_path(node, opt[:group])
        FileUtils.mkdir_p dir
        ::File.write(file, outputs.to_cfg)
        @commitref = file
      rescue PathError => e
        logger.error "Not storing the configuration of #{opt[:group]}/#{node}: #{e.message}"
        false
      end

      def fetch(node, group)
        ::File.binread self.class.node_path(node.name, group)
      rescue Errno::ENOENT, PathError => e
        raise ConfigNotFound, "#{e.message} [#{e.class}]"
      end

      def self.node_path(node_name, group_name = nil)
        confine(group_dir(group_name), node_name).to_s
      end

      def self.clean_obsolete_nodes(active_nodes)
        keep_files = active_nodes.filter_map do |n|
          node_path(n.name, n.group)
        rescue PathError
          nil
        end
        # nil: the configured directory for nodes without a group
        dirs = [nil, *active_nodes.map(&:group).compact.uniq].filter_map do |group|
          group_dir(group)
        rescue PathError
          nil
        end

        dirs.each do |dir|
          Dir.glob(dir.join("*").to_s).each do |file|
            ::File.delete(file) if ::File.file?(file) && !keep_files.include?(file)
          end
        end
      end

      # Group directories are in the parent directory of the configured directory
      def self.group_dir(group)
        cfg_dir = Pathname(Oxidized.config.output.file.directory).expand_path
        group ? confine(cfg_dir.dirname, group) : cfg_dir
      end

      # Resolves child below root, raises PathError if it is not strictly inside root
      def self.confine(root, child)
        path = root.join(child).expand_path
        return path if path != root && path.ascend.include?(root)

        raise PathError, "#{child.inspect} is outside of #{root}"
      end
    end
  end
end
