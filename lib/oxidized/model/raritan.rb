class Raritan < Oxidized::Model
  using Refinements

  # Raritan PDUs and transfer switches running Xerus firmware
  # See docs/Model-Notes/Raritan.md

  comment '# '

  SECRET_KEY = /^([^=<\s]*(?:#\s*)?[^=<\s]*(?:community|passw|pwd|phrase|secret|private_key|hash)[^=<.\s]*)/i

  # Runtime state (energy counters, session history...), cannot be uploaded
  cmd :all do |cfg|
    cfg.reject_lines [/^#INTERNAL# /]
  end

  cmd :secret do |cfg|
    # Multi-line values use the here document syntax: key<<EOF
    cfg = cfg.gsub(/#{SECRET_KEY}<<(\S+)\r?\n.*?^\2\r?$/m, '\1=<secret hidden>')
    # Keep flags such as users[0].needPasswordChange=0
    cfg = cfg.gsub(/#{SECRET_KEY}=(?![01]?\r?$).+$/, '\1=<secret hidden>')
    cfg = cfg.gsub(/=encrypted:.+$/, '=<secret hidden>')
    cfg.gsub(/-----BEGIN ([A-Z ]*PRIVATE KEY)-----.*?-----END \1-----/m, '<secret hidden>')
  end

  cmd '/cgi-bin/raw_config_download.cgi', input: :http do |cfg|
    # The http input also returns the body of error pages (e.g. 401)
    raise Oxidized::OxidizedError, "Raritan: no raw configuration received" unless cfg.match?(/^[^\s=<]+=/)

    cfg
  end

  cmd '/raw_config.txt', input: :scp

  cfg :http do
    @secure = true
    @username = @node.auth[:username]
    @password = @node.auth[:password]
  end

  cfg :scp do
  end
end
