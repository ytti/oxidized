class Airfiber < Oxidized::Model
  using Refinements

  # Ubiquiti AirFiber and LTU (tested with AirFiber 11FX, LTU-Rocket, LTU-LR)

  prompt /^(?:AF|LTU|[\w.()-]+)[#$]\s?$/i
  comment '# '

  cmd 'cat /tmp/system.cfg' do |cfg|
    cfg.lines.sort.join
  end

  cfg :ssh do
    exec true
  end

  cfg :telnet do
    username /^[\w\W]+\slogin:\s$/
    password /^[p:P]assword:\s$/
    pre_logout 'exit'
  end
end
