# Mikrotik SwOS (Lite)
class SwOS < Oxidized::Model
  using Refinements

  cmd '/backup.swb'
  cfg :http do
    @username = @node.username
    @password = @node.password
    @secure = false
  end
end
