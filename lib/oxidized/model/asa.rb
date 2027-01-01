class ASA < Oxidized::Model
  using Refinements

  # Cisco ASA model #
  # Only SSH supported for the sake of security

  prompt /^\r*([\w.@()-\/]+[#>]\s?)$/
  comment  '! '

  cmd :all do |cfg|
    cfg.cut_both
  end

  cmd :secret do |cfg|
    cfg.gsub! /enable password (\S+) (.*)/, 'enable password <secret hidden> \2'
    cfg.gsub! /^passwd (\S+) (.*)/, 'passwd <secret hidden> \2'
    cfg.gsub! /username (\S+) password (\S+) (.*)/, 'username \1 password <secret hidden> \3'
    cfg.gsub! /(ikev[12] ((remote|local)-authentication )?pre-shared-key( hex)?) (\S+)/, '\1 <secret hidden>'
    cfg = cfg.gsub_blocks(/^aaa-server \S+(?: \(\S+\))? host /i) do |block|
      block.gsub(/^( +key) \S+$/i, '\\1 <secret hidden>')
    end
    cfg.gsub! /ldap-login-password (\S+)/, 'ldap-login-password <secret hidden>'
    cfg.gsub! /^(snmp-server host(?:-group)? .* community) (?:[08] )?\S+/, '\1 <secret hidden>'
    cfg.gsub! /^(snmp-server community) .+/, '\1 <secret hidden>'
    cfg.gsub! /^(snmp-server user .+ auth \S+) \S+/, '\1 <secret hidden>'
    cfg.gsub! /^(snmp-server user .+ priv (?:3?des|aes \d+)) \S+/, '\1 <secret hidden>'
    cfg.gsub! /^(failover key) .+/, '\1 <secret hidden>'
    cfg.gsub! /^(\s+ospf message-digest-key \d+ md5) .+/, '\1 <secret hidden>'
    cfg.gsub! /^(\s+ospf authentication-key) .+/, '\1 <secret hidden>'
    cfg.gsub! /^(\s+neighbor \S+ password) .+/, '\1 <secret hidden>'
    cfg
  end

  # check for multiple contexts
  cmd 'show mode' do |cfg|
    @is_multiple_context = cfg.include? 'multiple'
  end

  cmd 'show version' do |cfg|
    comment cfg.reject_lines [
      # avoid commits due to uptime / ixo-router01 up 2 mins 28 secs / ixo-router01 up 1 days 2 hours
      /(\s+up\s+\d+\s+)|(.*days.*)/,
      /^Configuration has not been modified since last system restart.*/,
      /^Configuration last modified by.*/,
      /^Start-up time.*/
    ]
  end

  cmd 'show inventory' do |cfg|
    comment cfg
  end

  post do
    if @is_multiple_context
      multiple_context
    else
      single_context
    end
  end

  cfg :ssh do
    if vars :enable
      post_login do
        send "enable\n"
        cmd vars(:enable)
      end
    end
    post_login 'terminal pager 0'
    pre_logout 'exit'
  end

  def single_context
    # Single context mode
    cmd 'more system:running-config' do |cfg|
      cfg = cfg.cut_head(3)
      cfg.gsub! /^: [^\n]*\n/, ''
      # backup any xml referenced in the configuration.
      anyconnect_profiles = cfg.scan(Regexp.new('(\sdisk0:/.+\.xml)')).flatten
      anyconnect_profiles.each do |profile|
        cfg << (comment profile + "\n")
        cmd("more" + profile) do |xml|
          cfg << (comment xml)
        end
      end
      # if DAP is enabled, also backup dap.xml
      if cfg.rindex(/dynamic-access-policy-record\s(?!DfltAccessPolicy)/)
        cfg << (comment "disk0:/dap.xml\n")
        cmd "more disk0:/dap.xml" do |xml|
          cfg << (comment xml)
        end
      end
      cfg
    end
  end

  def multiple_context
    # Multiple context mode
    cmd 'changeto system' do |cfg|
      cmd 'show running-config' do |systemcfg|
        allcfg = "\n\n" + systemcfg + "\n\n"
        contexts = systemcfg.scan(/^context (\S+)$/)
        files = systemcfg.scan(/config-url (\S+)$/)
        contexts.each_with_index do |cont, i|
          allcfg = allcfg + "\n\n----------========== [ CONTEXT " + cont.join(" ") +
                   " FILE " + files[i].join(" ") + " ] ==========----------\n\n"
          cmd "more " + files[i].join(" ") do |cfgcontext|
            allcfg = allcfg + "\n\n" + cfgcontext
          end
        end
        cfg = allcfg
      end
      cfg
    end
  end
end
