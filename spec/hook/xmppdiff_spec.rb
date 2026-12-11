require_relative '../spec_helper'
require 'oxidized/hook/xmppdiff'

# The diff patch is read from git and is therefore binary (ASCII-8BIT).
# The hook must hand a valid UTF-8 string to the chat library.
describe 'xmppdiff hook and binary patches' do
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

  it 'xmppdiff says a valid UTF-8 string' do
    Oxidized.config.hooks.xmpp.type = 'xmppdiff'
    Oxidized.config.hooks.xmpp.jid = 'a@b'
    Oxidized.config.hooks.xmpp.password = 'x'
    Oxidized.config.hooks.xmpp.channel = 'c@d'
    Oxidized.config.hooks.xmpp.nick = 'n'
    hook = XMPPDiff.new
    hook.cfg = Oxidized.config.hooks.xmpp

    hook.logger.expects(:info).with('Posting diff as snippet to c@d')
    muc = mock('MUC')
    muc.expects(:say).with { |message| valid_utf8?(message) && message.include?('rötuer1') }
    hook.instance_variable_set(:@muc, muc)

    hook.run_hook(ctx)
  end

  describe 'when nothing should be posted' do
    let(:hook) do
      Oxidized.config.hooks.xmpp.jid = 'a@b'
      Oxidized.config.hooks.xmpp.password = 'x'
      Oxidized.config.hooks.xmpp.channel = 'c@d'
      Oxidized.config.hooks.xmpp.nick = 'n'
      hook = XMPPDiff.new
      hook.cfg = Oxidized.config.hooks.xmpp
      hook
    end

    it 'xmppdiff does not connect when the output cannot produce a diff' do
      git_output.stubs(:get_diff).returns('no diffs')
      hook.logger.expects(:warn).with('No diff available for rötuer1 (abc123)')
      hook.expects(:connect).never

      hook.run_hook(ctx)
    end

    it 'xmppdiff does not connect when only comments changed' do
      patch = "diff --git a/node b/node\nindex 1111111..2222222 100644\n--- a/node\n+++ b/node\n" \
              "@@ -1,2 +1,2 @@\n-! old\n+! new\n #ctx\n"
      git_output.stubs(:get_diff).returns({ patch: patch.b, stat: [1, 1] })
      hook.expects(:connect).never

      hook.run_hook(ctx)
    end
  end
end
