require_relative '../spec_helper'
require 'oxidized/hook/ciscosparkdiff'

# The diff patch is read from git and is therefore binary (ASCII-8BIT).
# The hook must hand a valid UTF-8 string to the chat library.
describe 'ciscosparkdiff hook and binary patches' do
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

  it 'ciscosparkdiff sends a valid UTF-8 string' do
    Oxidized.config.hooks.spark.type = 'ciscosparkdiff'
    Oxidized.config.hooks.spark.accesskey = 'x'
    Oxidized.config.hooks.spark.space = 's'
    hook = CiscoSparkDiff.new
    hook.cfg = Oxidized.config.hooks.spark

    hook.logger.expects(:info).with('Connecting to Cisco Spark')
    hook.logger.expects(:info).with('Connected')
    hook.logger.expects(:info).with('Posting diff as snippet to s')
    hook.logger.expects(:info).with('Finished')
    CiscoSpark.stubs(:configure)
    room = mock('Room')
    room.expects(:send_message).with { |message| valid_utf8?(message.text) && message.text.include?('café utf8') }
    CiscoSpark::Room.stubs(:new).returns(room)

    hook.run_hook(ctx)
  end

  it 'ciscosparkdiff still posts the message when the output cannot produce a diff' do
    Oxidized.config.hooks.spark.accesskey = 'x'
    Oxidized.config.hooks.spark.space = 's'
    Oxidized.config.hooks.spark.message = '%{node} %{group} %{commitref}' # rubocop:disable Style/FormatStringToken
    hook = CiscoSparkDiff.new
    hook.cfg = Oxidized.config.hooks.spark

    hook.logger.stubs(:info)
    hook.logger.expects(:warn).with('No diff available for rötuer1 (abc123)')
    CiscoSpark.stubs(:configure)
    git_output.stubs(:get_diff).returns('no diffs')
    hook.logger.expects(:warn).with('No diff available for rötuer1 (abc123)')
    room = mock('Room')
    room.expects(:send_message).once.with { |message| message.text == 'rötuer1 gr1 abc123' }
    CiscoSpark::Room.stubs(:new).returns(room)

    hook.run_hook(ctx)
  end
end
