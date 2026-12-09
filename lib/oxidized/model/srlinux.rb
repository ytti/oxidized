class SRLinux < Oxidized::Model
  using Refinements

  comment "# "

  cmd "info flat", if: -> { vars(:srlinux_config_format).nil? || %w[flat both].include?(vars(:srlinux_config_format)) }

  cmd "info | as json", if: -> { %w[json both].include?(vars(:srlinux_config_format)) } do |cfg|
    if vars(:srlinux_config_format) == "both"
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
end
