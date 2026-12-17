require 'slack_ruby_client'
require 'uri'
require 'net/http'
require 'oxidized/hook/diffhook'

# defaults to posting a diff, if messageformat is supplied them a message will be posted too
# diff defaults to true

class SlackDiff < Oxidized::DiffHook
  def validate_cfg!
    raise KeyError, 'hook.token is required' unless cfg.has_key?('token')
    raise KeyError, 'hook.channel is required' unless cfg.has_key?('channel')
  end

  def slack_upload(client, title, patch, channel, proxy)
    logger.info "Posting diff as snippet to #{channel}"
    upload_dest = client.files_getUploadURLExternal(filename:     "change",
                                                    length:       patch.bytesize,
                                                    snippet_type: "diff")
    file_uri = URI.parse(upload_dest[:upload_url])

    proxy_uri = URI.parse(proxy) if proxy
    proxy_address = proxy_uri ? proxy_uri.host : :ENV
    proxy_port = proxy_uri&.port
    proxy_user = proxy_uri&.user
    proxy_pass = proxy_uri&.password

    http = Net::HTTP.new(file_uri.host, file_uri.port, proxy_address, proxy_port, proxy_user, proxy_pass)
    http.use_ssl = true

    request = Net::HTTP::Post.new(file_uri.request_uri, { Host: file_uri.host })
    request.body = patch
    response = http.request(request)

    raise 'Slack file upload failed' unless response.is_a? Net::HTTPSuccess

    files = [{
      id:    upload_dest[:file_id],
      title: title
    }]
    begin
      client.files_completeUploadExternal(channel_id: channel,
                                          files:      files.to_json)
    rescue Slack::Web::Api::Errors::NotInChannel
      logger.info "Not in specified channel, attempting to join"
      client.conversations_join(channel: channel)
      client.files_completeUploadExternal(channel_id: channel,
                                          files:      files.to_json)
    end
  end

  def run_hook(ctx)
    return unless post_store_event?(ctx)

    logger.info "Connecting to slack"
    Slack::Web::Client.configure do |config|
      config.token = cfg.token
      config.proxy = cfg.proxy if cfg.has_key?('proxy')
    end
    client = Slack::Web::Client.new
    client.auth_test
    logger.info "Connected"
    if diff_enabled? && (patch = fetch_diff(ctx))
      slack_upload(client, diff_title(ctx), patch, cfg.channel, cfg.has_key?('proxy') ? cfg.proxy : nil)
    end
    # message custom formatted - optional
    if cfg.message?
      logger.info cfg.message
      msg = custom_message(ctx)
      logger.info msg
      logger.info "Posting message to #{cfg.channel}"
      client.chat_postMessage(channel: cfg.channel, text: msg, as_user: true)
    end
    logger.info "Finished"
  end
end
