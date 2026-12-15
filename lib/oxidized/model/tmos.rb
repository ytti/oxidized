class TMOS < Oxidized::Model
  using Refinements

  comment '# '

  cmd :secret do |cfg|
    cfg.gsub!(/^([\s\t]*)secret \S+/, '\1secret <secret removed>')
    cfg.gsub!(/^([\s\t]*\S*)password \S+/, '\1password <secret removed>')
    cfg.gsub!(/^([\s\t]*\S*)passphrase \S+/, '\1passphrase <secret removed>')
    cfg.gsub!(/community \S+/, 'community <secret removed>')
    cfg.gsub!(/community-name \S+/, 'community-name <secret removed>')
    cfg.gsub!(/^([\s\t]*\S*)encrypted \S+$/, '\1encrypted <secret removed>')
    cfg
  end

  cmd('tmsh -q show sys version') { |cfg| comment cfg }

  cmd('tmsh -q show sys software') { |cfg| comment cfg }

  cmd 'tmsh -q show sys hardware field-fmt' do |cfg|
    cfg.gsub!(/fan-speed (\S+)/, '')
    cfg.gsub!(/temperature (\S+)/, '')
    cfg.gsub!(/humidity (\S+)/, '')
    comment cfg
  end

  cmd('cat /config/bigip.license') { |cfg| comment cfg }

  cmd 'tmsh -q list' do |cfg|
    cfg.gsub!(/state (up|down|checking|irule-down)/, '')
    cfg.gsub!(/errors (\d+)/, '')
    cfg.gsub!(/^\s+bandwidth-bps (\d+)/, '')
    cfg.gsub!(/^\s+bandwidth-cps (\d+)/, '')
    cfg.gsub!(/^\s+bandwidth-pps (\d+)\n/, '')
    cfg.gsub!(/^\s*\S*encrypted \S+\n/, '')
    strip_object_metadata cfg
  end

  cmd('tmsh -q list net route all') { |cfg| comment cfg }

  cmd('/bin/ls --full-time --color=never /config/ssl/ssl.crt') { |cfg| comment cfg }

  cmd('/bin/ls --full-time --color=never /config/ssl/ssl.key') { |cfg| comment cfg }

  cmd 'tmsh -q show running-config sys db all-properties' do |cfg|
    cfg = cfg.gsub_blocks(/^sys db (configsync\.localconfigtime|gtm\.configtime|ltm\.configtime) /) { nil }
    comment cfg
  end

  cmd('[ -d "/config/zebos" ] && cat /config/zebos/*/ZebOS.conf') { |cfg| comment cfg }

  cmd('cat /config/partitions/*/bigip*.conf') { |cfg| comment strip_object_metadata(cfg) }

  cfg :ssh do
    exec true # don't run shell, run each command in exec channel
  end

  # tmsh file objects carry a checksum, revision, size and create/update time
  # and author, which change without any configuration change
  METADATA_OBJECTS = /^[ \t]*((sys|ltm) ifile|sys file|cm cert|cm key|ltm data-group external) /
  METADATA_LINES = [
    /^[ \t]*checksum SHA1:/,
    /^[ \t]*revision /,
    /^[ \t]*size /,
    /^[ \t]*create-time\b/,
    /^[ \t]*last-update-time\b/,
    /^[ \t]*updated-by\b/,
    /^[ \t]*created-by\b/,
    /\brevision[ \t]+\d+[ \t]*\r?$/
  ].freeze

  def strip_object_metadata(cfg)
    cfg.gsub_blocks(METADATA_OBJECTS) { |block| block.reject_lines METADATA_LINES }
  end
end
