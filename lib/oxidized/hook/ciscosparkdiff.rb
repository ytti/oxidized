require 'cisco_spark'
require 'oxidized/hook/diffhook'

# defaults to posting a diff, if messageformat is supplied them a message will be posted too
# diff defaults to true
# Modified from slackdiff

class CiscoSparkDiff < Oxidized::DiffHook
  def validate_cfg!
    raise KeyError, 'hook.accesskey is required' unless cfg.has_key?('accesskey')
    raise KeyError, 'hook.space is required' unless cfg.has_key?('space')
  end

  def run_hook(ctx)
    return unless post_store_event?(ctx)

    logger.info "Connecting to Cisco Spark"
    CiscoSpark.configure do |config|
      config.api_key = cfg.accesskey
      config.proxy = cfg.proxy if cfg.has_key?('proxy')
    end
    room = CiscoSpark::Room.new(id: cfg.space)
    logger.info "Connected"

    if diff_enabled? && (patch = fetch_diff(ctx))
      logger.info "Posting diff as snippet to #{cfg.space}"
      room.send_message CiscoSpark::Message.new(text: "Device #{ctx.node.name} modified:\n#{patch}")
    end

    if cfg.message?
      logger.info cfg.message
      msg = custom_message(ctx)
      logger.info msg
      logger.info "Posting message to #{cfg.space}"
      room.send_message CiscoSpark::Message.new(text: msg)
    end

    logger.info "Finished"
  end
end
