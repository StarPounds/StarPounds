local statuses = starPounds.module:new("statuses")

function statuses:init()
  self.statusStats = {}
  self.environmentStatusStats = {}
  self.activeStatuses = {}
  -- Trigger an update straight away.
  self:update()
end

function statuses:update(dt)
  -- Don't do anything if the mod is disabled.
  if not storage.starPounds.enabled then return end
  -- Reset statuses if we're immune.
  if status.statPositive("statusImmunity") then
    if not self.statusImmune then
      self.activeStatuses = {}
      self:updateStats()
      self.statusImmune = true
    end
    return
  end

  self.statusImmune = false
  -- Iterate to find statuses that can affect stats.
  local updateStats = false
  for effectName in pairs(self.data.statuses) do
    local active = status.uniqueStatusEffectActive(effectName)
    updateStats = updateStats or (active ~= not not self.activeStatuses[effectName])
    -- Set this to nil when it's inactive so we don't iterate over it.
    self.activeStatuses[effectName] = active or nil
  end
  -- Only recalculate stat values if we need to.
  if updateStats then
    self:updateStats()
  end
end

function statuses:updateStats()
  self.statusStats = {}
  self.environmentStatusStats = {}
  local environmentStatuses = self.data.environmentStatuses or {}
  -- Iterate over stats.
  for effectName in pairs(self.activeStatuses) do
    local group = environmentStatuses[effectName] and self.environmentStatusStats or self.statusStats
    local effectConfig = self.data.statuses[effectName] or {}
    for _, stat in ipairs(effectConfig) do
      group[stat[1]] = group[stat[1]] or {0, 1}
      if stat[2] == "add" then
        group[stat[1]][1] = group[stat[1]][1] + stat[3]
      elseif stat[2] == "sub" then
        group[stat[1]][1] = group[stat[1]][1] - stat[3]
      elseif stat[2] == "mult" then
        group[stat[1]][2] = group[stat[1]][2] * stat[3]
      elseif stat[2] == "override" then
        group[stat[1]][3] = stat[3]
      end
    end
  end
  -- Fire stat change event.
  starPounds.events:fire("stats:calculate", "statuses:updateStats")
end

function statuses:getStatusEffectMultiplier(stat)
  local t = self.statusStats and self.statusStats[stat]
  return t and t[2] or 1
end

function statuses:getStatusEffectBonus(stat)
  local t = self.statusStats and self.statusStats[stat]
  return t and t[1] or 0
end

function statuses:getStatusEffectOverride(stat)
  local t = self.statusStats and self.statusStats[stat]
  return t and t[3] or nil
end

function statuses:getEnvironmentStatusMultiplier(stat)
  local t = self.environmentStatusStats and self.environmentStatusStats[stat]
  return t and t[2] or 1
end

function statuses:getEnvironmentStatusBonus(stat)
  local t = self.environmentStatusStats and self.environmentStatusStats[stat]
  return t and t[1] or 0
end

function statuses:getEnvironmentStatusOverride(stat)
  local t = self.environmentStatusStats and self.environmentStatusStats[stat]
  return t and t[3] or nil
end

starPounds.modules.statuses = statuses
