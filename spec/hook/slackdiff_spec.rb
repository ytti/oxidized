require_relative '../spec_helper'
require 'oxidized/hook/slackdiff'

# The diff patch is read from git and is therefore binary (ASCII-8BIT).
# The hook must hand a valid UTF-8 string to the chat library.
describe 'slackdiff hook and binary patches' do
  let(:patch) do
    "diff --git a/node b/node\nindex 1111111..2222222 100644\n--- a/node\n+++ b/node\n" \
    "@@ -1 +1,2 @@\n+caf\xE9 latin1\n+caf\xC3\xA9 utf8\n".b
  end
  let(:git_output) do
    output = mock('git output')
    output.stubs(:get_diff).returns({ patch: patch, stat: [2, 0] })
    output
  end
  let(:node) do
    node = mock('Oxidized::Node')
    node.stubs(:name).returns('rötuer1')
    node.stubs(:group).returns('gr1')
    node.stubs(:model).returns(Object.new)
    node.stubs(:output).returns(stub(new: git_output))
    node
  end
  let(:ctx) do
    Oxidized::HookManager::HookContext.new(event: :post_store, node: node, commitref: 'abc123')
  end

  before do
    Oxidized.asetus = Asetus.new
  end

  def valid_utf8?(string)
    string.encoding == Encoding::UTF_8 && string.valid_encoding?
  end

  it 'slackdiff uploads a valid UTF-8 string' do
    Oxidized.config.hooks.slack.type = 'slackdiff'
    Oxidized.config.hooks.slack.token = 'x'
    Oxidized.config.hooks.slack.channel = '#c'
    hook = SlackDiff.new
    hook.cfg = Oxidized.config.hooks.slack

    client = mock('Slack client')
    client.stubs(:auth_test)
    Slack::Web::Client.stubs(:configure)
    Slack::Web::Client.stubs(:new).returns(client)

    hook.logger.expects(:info).with('Connecting to slack')
    hook.logger.expects(:info).with('Connected')
    hook.logger.expects(:info).with('Finished')
    hook.expects(:slack_upload).with do |_client, _title, content, _channel, _proxy|
      valid_utf8?(content) && content.include?('café utf8')
    end

    hook.run_hook(ctx)
  end

  it 'slackdiff posts only the message when diff is disabled' do
    Oxidized.config.hooks.slack.token = 'x'
    Oxidized.config.hooks.slack.channel = '#c'
    Oxidized.config.hooks.slack.diff = false
    Oxidized.config.hooks.slack.message = '%{node} %{group} %{commitref}' # rubocop:disable Style/FormatStringToken
    hook = SlackDiff.new
    hook.cfg = Oxidized.config.hooks.slack

    client = mock('Slack client')
    client.stubs(:auth_test)
    Slack::Web::Client.stubs(:configure)
    Slack::Web::Client.stubs(:new).returns(client)
    hook.logger.stubs(:info)

    git_output.expects(:get_diff).never
    hook.expects(:slack_upload).never
    client.expects(:chat_postMessage).with(channel: '#c', text: 'rötuer1 gr1 abc123', as_user: true)

    hook.run_hook(ctx)
  end

  it 'slackdiff skips the upload when the output cannot produce a diff' do
    Oxidized.config.hooks.slack.token = 'x'
    Oxidized.config.hooks.slack.channel = '#c'
    hook = SlackDiff.new
    hook.cfg = Oxidized.config.hooks.slack

    client = mock('Slack client')
    client.stubs(:auth_test)
    Slack::Web::Client.stubs(:configure)
    Slack::Web::Client.stubs(:new).returns(client)
    hook.logger.stubs(:info)
    hook.logger.expects(:warn).with('No diff available for rötuer1 (abc123)')

    git_output.stubs(:get_diff).returns('no diffs')
    hook.expects(:slack_upload).never

    hook.run_hook(ctx)
  end

  it 'slackdiff announces the upload length in bytes' do
    hook = SlackDiff.new
    hook.logger.stubs(:info)
    content = "+café\n" # 6 characters, 7 bytes

    client = mock('Slack client')
    client.expects(:files_getUploadURLExternal)
          .with(filename: 'change', length: 7, snippet_type: 'diff')
          .returns({ upload_url: 'https://files.slack.com/upload/x', file_id: 'F1' })
    client.expects(:files_completeUploadExternal)
    http = mock('Net::HTTP')
    http.stubs(:use_ssl=)
    http.expects(:request).with { |request| request.body == content }.returns(Net::HTTPOK.new('1.1', '200', 'OK'))
    Net::HTTP.stubs(:new).returns(http)

    hook.slack_upload(client, 'title', content, '#c', nil)
  end
end
