require_relative 'model_helper'

describe 'ATOMS tests' do
  ATOMS.all.each do |test|
    before { init_model_helper }

    case test.type
    when 'output'
      it "#{test} has expected output" do
        flunk(test.errors.join("\n")) if test.invalid?
        cfg = MockSsh.get_result(self, test).to_cfg
        _(cfg).must_equal test.output
      end

    when 'prompt'
      it "#{test} has working prompt detection" do
        flunk(test.errors.join("\n")) if test.invalid?
        @node = MockSsh.get_node(test.model)
        class_sym = Object.constants.find { |const| const.to_s.casecmp(test.model).zero? }
        prompt_re = Object.const_get(class_sym).prompt
        test.pass.each do |want_pass|
          _(want_pass).must_match prompt_re
        end
        test.fail.each do |want_fail|
          _(want_fail).wont_match prompt_re
        end
        test.pass_with_expect.each do |want_pass_with_expect|
          prompt = @node.model.expects want_pass_with_expect
          _(prompt).must_match prompt_re
        end
      end

    when 'secret'
      it "#{test} correctly manages secrets" do
        flunk(test.errors.join("\n")) if test.invalid?
        Oxidized.config.vars.remove_secret = true
        cfg = MockSsh.get_result(self, test.output_test).to_cfg
        test.pass.each do |want_pass|
          re = Regexp.new(want_pass)
          _(cfg).must_match re, -> { "Expected #{re.inspect} to match:\n#{cfg}" }
        end
        test.fail.each do |want_fail|
          re = Regexp.new(want_fail)
          _(cfg).wont_match re, -> { "Expected #{re.inspect} not to match:\n#{cfg}" }
        end
      end

    when 'significant_changes'
      it "#{test} are detected" do
        flunk(test.errors.join("\n")) if test.invalid?
        Oxidized.config.vars.output_store_mode = "on_significant"
        cfg = MockSsh.get_result(self, test.output_test).to_cfg
        class_sym = Object.constants.find do |const|
          const.to_s.casecmp(test.model).zero?
        end
        changes = Object.const_get(class_sym).new.significant_changes cfg

        test.pass.each do |want_pass|
          re = Regexp.new(want_pass)
          _(changes).must_match re, -> { "Expected #{re.inspect} to match:\n#{changes}" }
        end
        test.fail.each do |want_fail|
          re = Regexp.new(want_fail)
          _(changes).wont_match re, -> { "Expected #{re.inspect} not to match:\n#{changes}" }
        end
      end
    end
  end
end
