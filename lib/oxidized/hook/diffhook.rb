require 'oxidized/hook'

module Oxidized
  # Base class for hooks posting the diff of a stored configuration
  class DiffHook < Hook
    private

    def post_store_event?(ctx)
      ctx.node && ctx.event.to_s == "post_store"
    end

    def diff_enabled?
      cfg.has_key?("diff") ? cfg.diff : true
    end

    # Returns the patch without the git header as valid UTF-8, or nil when
    # the output does not support diffs or there is no diff
    def fetch_diff(ctx)
      node = ctx.node
      output = node.output.new
      begin
        diff = output.get_diff node, node.group, ctx.commitref, nil
      rescue NotSupported
        logger.warn "Output #{output.class} does not support get_diff"
        return nil
      rescue VersionNotFound
        diff = nil
      end
      unless diff.is_a?(Hash) && diff[:patch]
        logger.warn "No diff available for #{node.name} (#{ctx.commitref})"
        return nil
      end

      # The header length varies (e.g. "new file mode"), so start at the first hunk
      patch = diff[:patch].lines.drop_while { |line| !line.start_with?("@@") }.join
      patch.empty? ? nil : patch.force_encoding(Encoding::UTF_8).scrub
    end

    def model_name(ctx)
      ctx.node.model.class.name.to_s.downcase
    end

    def diff_title(ctx)
      "#{ctx.node.name} #{ctx.node.group} #{model_name(ctx)}"
    end

    def custom_message(ctx)
      cfg.message % { node: ctx.node.name.to_s, group: ctx.node.group.to_s,
                      commitref: ctx.commitref, model: model_name(ctx) }
    end
  end
end
