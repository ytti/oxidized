module Oxidized
  class << self
    def new(*args)
      Core.new args
    end
  end

  class Core
    include SemanticLogger::Loggable

    class NoNodesFound < OxidizedError; end

    def initialize(_args)
      Oxidized.mgr = Manager.new
      Oxidized.hooks = HookManager.from_config(Oxidized.config)
      nodes = Nodes.new
      raise NoNodesFound, 'source returns no usable nodes' if nodes.empty?

      @worker = Worker.new nodes
      @need_reload = false

      # If we receive a SIGHUP, queue a reload of the state
      reload_proc = proc do
        @need_reload = true
      end
      Signals.register_signal('HUP', reload_proc)

      Extensions::API.attach nodes
      Extensions.load
      run
    end

    private

    def reload
      logger.info("Reloading node list")
      @worker.reload
      @need_reload = false
    end

    def run
      logger.debug "Starting the worker..."
      loop do
        reload if @need_reload
        @worker.work
        sleep Config::SLEEP
      end
    end
  end
end
