class Uispswitch < Oxidized::Model
  using Refinements

  # Ubiquiti UISP Switch (RTK)
  prompt /[\w.()-]+[#>] ?$/

  comment '! '

  expect /--More--/ do |data, re|
    send ' '
    data.sub re, ''
  end

  cmd :all do |cfg|
    cfg.gsub! "\r", ""
    cfg.gsub! /\e\[[0-9;]*[a-zA-Z]/, ''
    cfg.gsub! /[\b ]+--More--[\b ]*/, ''
    cfg.cut_both
  end

  cmd :secret do |cfg|
    cfg.gsub! /^(snmp community) "[^"]+"(.*)/, '\1 "<secret hidden>"\2'
    cfg.gsub! /^(unms key) \S+/, '\1 <secret hidden>'
    cfg
  end

  cmd 'show running-config' do |cfg|
    cfg.gsub! /^! System Up Time:.*\n/, ''
    cfg.gsub! /^! Config Created Time:.*\n/, ''
    cfg
  end

  cfg :ssh do
    pre_logout 'exit'
    pre_logout 'exit'
  end
end
