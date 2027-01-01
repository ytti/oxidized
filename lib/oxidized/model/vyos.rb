class Vyos < Oxidized::Model
  using Refinements

  # VyOS model #
  # Vyos is a Fork of Vyatta and is being actively developed.
  # https://vyos.org/

  prompt /^\S+@\S+(:~\$|>) $/
  clean :escape_codes

  cmd :all do |cfg|
    cfg.cut_both
  end

  cmd :secret do |cfg|
    cfg.gsub! /secret (\S+).*/, 'secret <secret removed>'
    cfg.gsub! /password (\S+).*/, 'password <secret removed>'
    cfg.gsub! /snmp community (\S+)/, 'snmp community <secret removed>'
    cfg.gsub! /snmp trap-target ([^\s\\]*) community (\S+)/, 'snmp trap-target \1 community <secret removed>'
    cfg.gsub! /preshared-key (\S+).*/, 'preshared-key <secret removed>'
    cfg.gsub! /private key (\S+).*/, 'private key <secret removed>'
    cfg.gsub! /private-key (\S+).*/, 'private-key <secret removed>'
    cfg.gsub! /md5-key (\S+).*/, 'md5-key <secret removed>'
    cfg.gsub! /((?:radius|tacacs) (?:server \S+|dynamic-author) key) (\S+).*/, '\1 <secret removed>'
    cfg.gsub! /(api keys id \S+ key) (\S+).*/, '\1 <secret removed>'
    # password in URLs like protocol://user:password@domain.tld/
    cfg.gsub! /([a-z]+:\/\/[^:\s]+:)\S+@/, '\1<secret removed>@'
    cfg
  end

  cmd 'show version' do |cfg|
    comment cfg
  end

  cmd 'show system commit | no-more' do |cfg|
    comment "# Last commits:\n#{cfg.lines.first(4).join}"
  end

  cmd 'show configuration commands | no-more'

  cfg :ssh do
    pre_logout 'exit'
  end
end
