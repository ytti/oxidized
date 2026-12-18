require_relative 'spec_helper'
require 'refinements'

describe Refinements do
  using Refinements

  describe '#init' do
    it 'initializer test' do
      output = String.new("test")
      _(output).must_equal 'test'
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_tail' do
      output = String.new("1\n2\n3\n4\n")
      output = output.cut_tail
      _(output).must_equal "1\n2\n3\n"
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_tail on empty string' do
      output = String.new("")
      output = output.cut_tail
      _(output).must_equal ""
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_tail on default string' do
      output = ''
      output = output.cut_tail
      _(output).must_equal ""
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_head' do
      output = String.new("1\n2\n3\n4\n")
      output = output.cut_head
      _(output).must_equal "2\n3\n4\n"
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_head on empty string' do
      output = String.new("")
      output = output.cut_head
      _(output).must_equal ""
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_head on default string' do
      output = ''
      output = output.cut_head
      _(output).must_equal ""
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_both' do
      output = String.new("1\n2\n3\n4\n")
      output = output.cut_both
      _(output).must_equal "2\n3\n"
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_both on default string' do
      output = ''
      output = output.cut_both
      _(output).must_equal ""
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test cut_both on empty string' do
      output = String.new("")
      output = output.cut_both
      _(output).must_equal ""
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
    end

    it 'test process_cmd' do
      output = String.new("test")
      output.process_cmd("cmd_string")
      _(output).must_equal "test"
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
      _(output.cmd).must_equal "cmd_string"
      _(output.name).must_equal "cmd_string"
    end

    it 'test process_cmd with name already set' do
      output = String.new("test")
      output.name = "name_string"
      output.process_cmd("cmd_string")
      _(output).must_equal "test"
      _(output).must_be_instance_of String
      _(output.respond_to?(:cut_both)).must_equal true
      _(output.cmd).must_equal "cmd_string"
      _(output.name).must_equal "name_string"
    end
  end

  describe '#init_from_string' do
    it 'initializes instance variables from another string' do
      str1 = String.new('sample string')
      str1.process_cmd('some_command')

      str2 = String.new(str1)
      str2.init_from_string(str1)

      _(str2.instance_variable_get(:@cmd)).must_equal str1.instance_variable_get(:@cmd)
      _(str2.instance_variable_get(:@name)).must_equal str1.instance_variable_get(:@name)
      # :@type is always nil
      _(str2.instance_variable_get(:@type)).must_be_nil
      _(str1.instance_variable_get(:@type)).must_be_nil
    end
  end

  describe '#keep_lines' do
    before do
      @text = String.new(
        "Line 1 example\n" \
        "Line 2 apple banana...\n" \
        "Line 3\n" \
        "Line 4\n"
      )
    end
    it 'keeps lines with mixed strings and regexps' do
      cfg = @text.keep_lines [
        'ine 1',
        /\S\sbanana/,
        'example'
      ]
      _(cfg).must_equal(
        "Line 1 example\n" \
        "Line 2 apple banana...\n"
      )
    end
  end

  describe '#reject_lines' do
    before do
      @text = String.new(
        "Line 1 example\n" \
        "Line 2 apple banana...\n" \
        "Line 3\n" \
        "Line 4\n"
      )
    end
    it 'rejects lines with mixed strings and regexps' do
      cfg = @text.reject_lines [
        'ine 1',
        /\S\sbanana/,
        'example'
      ]
      _(cfg).must_equal(
        "Line 3\n" \
        "Line 4\n"
      )
    end
  end

  describe '#gsub_blocks' do
    it 'replaces IOS style blocks' do
      cfg = <<~CFG
        interface Gi0/1
         description uplink
         shutdown
        !
        interface Gi0/2
         shutdown
        !
        router ospf 1
         shutdown
      CFG
      result = cfg.gsub_blocks(/^interface /) { |block| block.reject_lines ['shutdown'] }
      _(result).must_equal <<~CFG
        interface Gi0/1
         description uplink
        !
        interface Gi0/2
        !
        router ospf 1
         shutdown
      CFG
    end

    it 'replaces brace style blocks up to the closing brace at the same indentation' do
      cfg = <<~CFG
        cm cert x.crt {
            revision 4
            nested {
                revision 5
            }

            revision 6
        }
        ltm rule r {
            set revision 3
        }
      CFG
      result = cfg.gsub_blocks(/^cm cert /) { |block| block.reject_lines [/^\s*revision /] }
      _(result).must_equal <<~CFG
        cm cert x.crt {
            nested {
            }

        }
        ltm rule r {
            set revision 3
        }
      CFG
    end

    it 'replaces blocks opened with [ up to the matching closing bracket' do
      cfg = <<~CFG
        {
          "users": [
            {
              "name": "admin",
              "last_login": "2026-12-03"
            }
          ],
          "last_login": "2026-12-03"
        }
      CFG
      result = cfg.gsub_blocks(/^\s*"users": /) { |block| block.reject_lines ['"last_login"'] }
      _(result).must_equal <<~CFG
        {
          "users": [
            {
              "name": "admin",
            }
          ],
          "last_login": "2026-12-03"
        }
      CFG
    end

    it 'handles indented headers and CRLF line endings' do
      cfg = <<~CFG.gsub("\n", "\r\n")
        router bgp 65000
         address-family ipv4
          network 192.0.2.0
         exit-address-family
          partition {
            secret
          }
          secret
      CFG
      result = cfg.gsub_blocks(/^\s*(address-family|partition) /) { |block| block.lines.first }
      _(result).must_equal <<~CFG.gsub("\n", "\r\n")
        router bgp 65000
         address-family ipv4
         exit-address-family
          partition {
          secret
      CFG
    end

    it 'yields a matching line without indented lines as a single line block' do
      cfg = <<~CFG
        hostname abcd
        !
        interface Gi0/1
         shutdown
      CFG
      result = cfg.gsub_blocks(/^hostname /, &:upcase)
      _(result).must_equal <<~CFG
        HOSTNAME ABCD
        !
        interface Gi0/1
         shutdown
      CFG
    end

    it 'removes the blocks when the block returns nil' do
      cfg = <<~CFG
        hostname abcd
        !
        interface Gi0/1
         description uplink
         shutdown
        interface Gi0/2
         shutdown
        !
        router ospf 1
         shutdown
      CFG
      result = cfg.gsub_blocks(/^interface .*/) { nil }
      _(result).must_equal <<~CFG
        hostname abcd
        !
        !
        router ospf 1
         shutdown
      CFG
    end

    it 'yields blocks at the end of the string without a trailing newline' do
      result = String.new("a\nb {\n  c\n}").gsub_blocks(/^b /, &:upcase)
      _(result).must_equal "a\nB {\n  C\n}"
    end

    it 'keeps a brace style block without a closing brace unchanged' do
      cfg = String.new("b {\n  c\n")
      _(cfg.gsub_blocks(/^b /) { '' }).must_equal "b {\n  c\n"
    end

    it 'returns an unchanged copy when nothing matches' do
      cfg = String.new("a\n b\n")
      _(cfg.gsub_blocks(/^x/) { '' }).must_equal "a\n b\n"
    end

    it 'keeps the binary encoding of device output' do
      cfg = "key a\n  secret\nhost caf\xC3\xA9\n".b
      result = cfg.gsub_blocks(/^key /) { "key <hidden>\n" }
      _(result.encoding).must_equal Encoding::BINARY
      _(result).must_equal "key <hidden>\nhost caf\xC3\xA9\n".b
      _("a\n".b.gsub_blocks(/^x/) { '' }.encoding).must_equal Encoding::BINARY
    end
  end

  describe '#keep_blocks' do
    it 'keeps only the matching IOS style blocks' do
      cfg = <<~CFG
        Smart Licensing is ENABLED

        Registration:
          Status: REGISTERED
          Last Renewal Attempt: None

        License Authorization:
          Status: AUTHORIZED
      CFG
      _(cfg.keep_blocks(/^Registration:/)).must_equal <<~CFG
        Registration:
          Status: REGISTERED
          Last Renewal Attempt: None
      CFG
    end

    it 'keeps several blocks, nested blocks and bracket style blocks' do
      cfg = <<~CFG.gsub("\n", "\r\n")
        hostname abcd
        router bgp 65000
         address-family ipv4
          network 192.0.2.0
         exit-address-family
        interface Gi0/1
         shutdown
        sys file x {
            revision 4

        }
      CFG
      result = cfg.keep_blocks(/^\s*(address-family|interface|sys file) /)
      _(result).must_equal <<~CFG.gsub("\n", "\r\n")
         address-family ipv4
          network 192.0.2.0
        interface Gi0/1
         shutdown
        sys file x {
            revision 4

        }
      CFG
    end

    it 'keeps a matching line without indented lines' do
      cfg = String.new("hostname abcd\n!\ninterface Gi0/1\n shutdown\n")
      _(cfg.keep_blocks(/^hostname /)).must_equal "hostname abcd\n"
    end

    it 'drops a brace style block without a closing brace' do
      cfg = String.new("b {\n  c\n")
      _(cfg.keep_blocks(/^b /)).must_equal ""
    end

    it 'returns an empty string when nothing matches' do
      cfg = String.new("a\n b\n")
      _(cfg.keep_blocks(/^x/)).must_equal ""
    end

    it 'keeps the binary encoding of device output' do
      _("a\n  b\nc\n".b.keep_blocks(/^a/).encoding).must_equal Encoding::BINARY
      _("a\n".b.keep_blocks(/^x/).encoding).must_equal Encoding::BINARY
    end
  end

  describe '#reject_blocks' do
    it 'removes the matching IOS style blocks' do
      cfg = <<~CFG
        Smart Licensing is ENABLED

        Utility:
          Status: DISABLED

        Registration:
          Status: REGISTERED
      CFG
      _(cfg.reject_blocks(/^Utility:/)).must_equal <<~CFG
        Smart Licensing is ENABLED


        Registration:
          Status: REGISTERED
      CFG
    end

    it 'removes nested and bracket style blocks' do
      cfg = <<~CFG.gsub("\n", "\r\n")
        router bgp 65000
         address-family ipv4
          network 192.0.2.0
         exit-address-family
        sys file x {
            revision 4
        }
        ltm rule r {
        }
      CFG
      result = cfg.reject_blocks(/^\s*(address-family|sys file) /)
      _(result).must_equal <<~CFG.gsub("\n", "\r\n")
        router bgp 65000
         exit-address-family
        ltm rule r {
        }
      CFG
    end

    it 'keeps a brace style block without a closing brace' do
      cfg = String.new("b {\n  c\n")
      _(cfg.reject_blocks(/^b /)).must_equal "b {\n  c\n"
    end

    it 'keeps the binary encoding of device output' do
      _("a\n  b\nc\n".b.reject_blocks(/^a/).encoding).must_equal Encoding::BINARY
    end
  end
end
