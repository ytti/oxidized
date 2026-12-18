class SRLinux < Oxidized::Model
  using Refinements

  comment "# "

  CONFIG_FORMATS = %w[flat json both].freeze

  cmd "info flat", if: -> { %w[flat both].include?(config_format) }

  cmd "info | as json", if: -> { %w[json both].include?(config_format) } do |cfg|
    if config_format == "both"
      cfg.type = "srlinux-json"
      cfg.name = "json"
    end
    cfg
  end

  cmd "show version" do |cfg|
    cfg = cfg.reject_lines [/^Free Memory\s*:/]
    comment cfg
  end

  cmd "show platform chassis" do |cfg|
    comment cfg
  end

  cfg :ssh do
    exec true
  end

  def config_format
    format = vars(:srlinux_config_format) || "flat"
    return format if CONFIG_FORMATS.include?(format)

    logger.warn "srlinux_config_format: unknown value #{format.inspect}, using flat"
    "flat"
  end
end
