require_relative '../spec_helper'
require 'oxidized/hook/diffhook'

class DiffHookTestModel; end # rubocop:disable Lint/EmptyClass

describe Oxidized::DiffHook do
  let(:git_output) { mock('git output') }
  let(:node) do
    node = mock('Oxidized::Node')
    node.stubs(:name).returns('router1')
    node.stubs(:group).returns('gr1')
    node.stubs(:model).returns(DiffHookTestModel.new)
    node.stubs(:output).returns(stub(new: git_output))
    node
  end
  let(:ctx) do
    Oxidized::HookManager::HookContext.new(event: :post_store, node: node, commitref: 'abc123')
  end
  let(:hook) do
    hook = Oxidized::DiffHook.new
    hook.cfg = Oxidized.config.hooks.test
    hook
  end

  before do
    Oxidized.asetus = Asetus.new
  end

  describe '#post_store_event?' do
    it 'accepts post_store events with a node' do
      _(hook.send(:post_store_event?, ctx)).must_equal true
    end

    it 'rejects other events' do
      ctx.event = :node_success
      _(hook.send(:post_store_event?, ctx)).must_equal false
    end

    it 'rejects events without a node' do
      ctx.node = nil
      _(hook.send(:post_store_event?, ctx)).must_be_nil
    end
  end

  describe '#diff_enabled?' do
    it 'defaults to true' do
      _(hook.send(:diff_enabled?)).must_equal true
    end

    it 'can be disabled' do
      Oxidized.config.hooks.test.diff = false
      _(hook.send(:diff_enabled?)).must_equal false
    end
  end

  describe '#fetch_diff' do
    it 'strips the git header and returns valid UTF-8' do
      patch = "diff --git a/node b/node\nindex 1111111..2222222 100644\n--- a/node\n+++ b/node\n" \
              "@@ -1 +1,2 @@\n+caf\xE9 latin1\n+caf\xC3\xA9 utf8\n".b
      git_output.expects(:get_diff).with(node, 'gr1', 'abc123', nil).returns({ patch: patch, stat: [2, 0] })

      result = hook.send(:fetch_diff, ctx)
      _(result.encoding).must_equal Encoding::UTF_8
      _(result.valid_encoding?).must_equal true
      _(result).must_equal "@@ -1 +1,2 @@\n+caf� latin1\n+café utf8\n"
    end

    it 'strips the longer git header of a new file' do
      patch = "diff --git a/node b/node\nnew file mode 100644\nindex 0000000..2222222\n" \
              "--- /dev/null\n+++ b/node\n@@ -0,0 +1 @@\n+hostname r1\n"
      git_output.stubs(:get_diff).returns({ patch: patch.b, stat: [1, 0] })
      _(hook.send(:fetch_diff, ctx)).must_equal "@@ -0,0 +1 @@\n+hostname r1\n"
    end

    it 'returns nil for a mode change without content change' do
      patch = "diff --git a/node b/node\nold mode 100644\nnew mode 100755\n"
      git_output.stubs(:get_diff).returns({ patch: patch.b, stat: [0, 0] })
      _(hook.send(:fetch_diff, ctx)).must_be_nil
    end

    it 'returns nil when the output cannot produce a diff' do
      git_output.stubs(:get_diff).returns('no diffs')
      hook.logger.expects(:warn).with('No diff available for router1 (abc123)')
      _(hook.send(:fetch_diff, ctx)).must_be_nil
    end

    it 'returns nil when the version is not found' do
      git_output.stubs(:get_diff).raises(Oxidized::VersionNotFound)
      hook.logger.expects(:warn).with('No diff available for router1 (abc123)')
      _(hook.send(:fetch_diff, ctx)).must_be_nil
    end

    it 'returns nil for an empty patch' do
      git_output.stubs(:get_diff).returns({ patch: '', stat: [0, 0] })
      _(hook.send(:fetch_diff, ctx)).must_be_nil
    end

    it 'returns nil and warns when the output does not support diffs' do
      output = Oxidized::Output::Output.new
      node.stubs(:output).returns(stub(new: output))
      hook.logger.expects(:warn).with('Output Oxidized::Output::Output does not support get_diff')
      _(hook.send(:fetch_diff, ctx)).must_be_nil
    end
  end

  it 'builds the title from node, group and model' do
    _(hook.send(:diff_title, ctx)).must_equal 'router1 gr1 diffhooktestmodel'
  end

  it 'formats the custom message' do
    Oxidized.config.hooks.test.message = '%{node} %{group} %{model} %{commitref}' # rubocop:disable Style/FormatStringToken
    _(hook.send(:custom_message, ctx)).must_equal 'router1 gr1 diffhooktestmodel abc123'
  end
end
