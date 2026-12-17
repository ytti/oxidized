module Refinements
  # Use the 'refine' keyword to define refinements for the String class
  refine String do
    attr_accessor :type, :cmd, :name

    # @return [String] copy of self with last line removed
    def cut_tail(lines = 1)
      return "" if length.zero?

      each_line.to_a[0..(-1 - lines)].join
    end

    # @return [String] copy of self with first line removed
    def cut_head(lines = 1)
      return "" if length.zero?

      each_line.to_a[lines..].join
    end

    # @return [String] copy of self with first and last lines removed
    def cut_both(head = 1, tail = 1)
      return "" if length.zero?

      each_line.to_a[head..(-1 - tail)].join
    end

    # sets @cmd and @name unless @name is already set
    def process_cmd(command)
      @cmd = command
      # rubocop:disable-next Naming/MemoizedInstanceVariableName
      @name ||= @cmd.to_s.strip.gsub(/\s+/, '_') # what to do when command is proc? #to_s seems ghetto
    end

    # keeps lines matching any pattern (String or Regexp)
    def keep_lines(patterns)
      each_line.select do |line|
        patterns.any? do |pattern|
          pattern.is_a?(Regexp) ? line =~ pattern : line.include?(pattern)
        end
      end.join
    end

    # right strip whitespaces from each line
    def rstrip_lines
      each_line.map(&:rstrip).join("\n") + "\n"
    end

    # remove lines matching any pattern (String or Regexp)
    def reject_lines(patterns)
      each_line.reject do |line|
        patterns.any? do |pattern|
          pattern.is_a?(Regexp) ? line =~ pattern : line.include?(pattern)
        end
      end.join
    end

    # Like gsub with a block, but replaces blocks of lines whose header line
    # matches pattern. A block is the header line and the following lines
    # indented deeper than the header (IOS style). If the header ends with "{",
    # "[" or "(", the block ends with the matching closing bracket line at the
    # same indentation (bracket style).
    # Matched blocks are not searched for nested headers.
    def gsub_blocks(pattern)
      lines = each_line.to_a
      # keep the encoding, e.g. binary device output
      result = String.new(encoding: encoding)
      until lines.empty?
        line = lines.shift
        length = line.match?(pattern) ? Refinements.block_length(line, lines) : nil
        result << (length ? yield(line + lines.shift(length).join).to_s : line)
      end
      result
    end

    # Keeps only the blocks of lines whose header line matches pattern. Blocks
    # are defined as in gsub_blocks.
    def keep_blocks(pattern)
      lines = each_line.to_a
      # keep the encoding, e.g. binary device output
      result = String.new(encoding: encoding)
      until lines.empty?
        line = lines.shift
        length = line.match?(pattern) ? Refinements.block_length(line, lines) : nil
        result << line << lines.shift(length).join if length
      end
      result
    end

    # Removes the blocks of lines whose header line matches pattern. Blocks are
    # defined as in gsub_blocks.
    def reject_blocks(pattern)
      gsub_blocks(pattern) { nil }
    end

    # Initializes the String instance variables from another String instance
    # when the given str is an instance of String with Oxidized refinements applied
    def init_from_string(str = '')
      raise TypeError unless str.instance_of?(String)

      @cmd  = str.instance_variable_get(:@cmd)
      @name = str.instance_variable_get(:@name)
      @type = str.instance_variable_get(:@type)
    end
  end

  BLOCK_BRACKETS = { "{" => "}", "[" => "]", "(" => ")" }.freeze

  # Number of lines following header that belong to its block, or nil when a
  # bracket-style block has no closing bracket
  def self.block_length(header, lines)
    indent = header[/\A[ \t]*/]
    closing = BLOCK_BRACKETS[header.rstrip[-1]]
    if closing
      close = lines.index { |line| line.start_with?(indent + closing) }
      close + 1 if close
    else
      lines.index { |line| line[/\A[ \t]*/].length <= indent.length } || lines.length
    end
  end
end
