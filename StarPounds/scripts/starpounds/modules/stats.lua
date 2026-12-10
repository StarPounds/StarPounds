local stats = starPounds.module:new("stats")

function stats:init()
  message.setHandler("starPounds.stats.get", function(_, _, ...) return self:get(...) end)

  self.cache = {}
  self.version = 1

  self.skills = starPounds.moduleFunc("skills", "getSkillList")
  self.skillStats = {}
  self.traits = {}
  self.traitStats = {}
  self.effectStats = {}
  self.optionStats = {}
  self.accessoryModifiers = {}
  -- Only cache options that actually modify stats.
  self.statOptions = {}
  for _, optionConfig in ipairs(starPounds.options) do
    if optionConfig.stats then
      self.statOptions[#self.statOptions + 1] = optionConfig
    end
  end

  self.cacheTimer = math.random() * self.data.cacheTimer
  self.backup = false

  self:calculate()

  starPounds.events:on("stats:calculate", self.updateEvent)
end

function stats:update(dt)
  if self.backup then
    self.backup = false
    starPounds.moduleFunc("data", "backup")
  end
  -- Wipe the cache (roughly) every cacheTime.
  self.cacheTimer = math.max(self.cacheTimer - dt, 0)
  if self.cacheTimer == 0 then
    -- Reset the timer with a small deviation to stagger if a stupid amount of NPCs/monsters get spawned.
    self.cacheTimer = self.data.cacheTimer - math.random() * 0.5
    starPounds.events:fire("stats:calculate", "stats:timer")
  end
end

function stats.updateEvent(trace) -- Trace shows you where the 'change' is coming from.
  local self = stats
  -- Size and weight multiplier changes don't change StarPounds stats.
  if trace == "size:weightMultChanged" or trace == "size:changed" then
    starPounds.moduleFunc("size", "updateStats", true)
    return
  end
  -- Kill the cache, and only recalculate the affected stat type.
  self.cache = {}
  local changed = true
  if trace == "statuses:updateStats" then
    -- Status modifiers are already cached by the statuses module.
  elseif trace == "skills:upgrade" or trace == "skills:forceUnlock" or trace == "skills:set" then
    self:calculateSkills()
    self.backup = true
  elseif trace == "traits:add" or trace == "traits:remove" or trace == "traits:reset" then
    self:calculateTraits()
    self.backup = true
  elseif trace == "effects:add" or trace == "effects:remove" or trace == "effects:reset" then
    self:calculateEffects()
    self.backup = true
  elseif trace == "effects:levelDecrease" then
    self:calculateEffects()
  elseif trace == "options:set" then
    -- options:set already runs data:backup().
    self:calculateOptions()
  elseif trace == "accessories:set" then
    self:accessoryMods()
    self.backup = true
  elseif trace == "stats:timer" then
    local oldSkills, oldTraits, oldEffects, oldOptions, oldAccessories = self.skillStats, self.traitStats, self.effectStats, self.optionStats, self.accessoryModifiers
    self:calculate()
    changed = not (compare(oldSkills, self.skillStats) and compare(oldTraits, self.traitStats) and compare(oldEffects, self.effectStats) and compare(oldOptions, self.optionStats) and compare(oldAccessories, self.accessoryModifiers))
  else
    self:calculate()
    self.backup = true
  end
  if changed then
    self.version = (self.version or 1) + 1
  end
  starPounds.moduleFunc("size", "updateStats", true)
end
-- I don't feel like editing an absurd amount of files.
starPounds.getStat = function(stat)
  return stats:get(stat)
end

function stats:get(stat)
  -- Argument sanitisation.
  stat = tostring(stat)
  -- Only recalculate if needed, otherwise use cached value.
  local cached = self.cache[stat]
  if cached then return cached end
  local statConfig = self.data.stats[stat]
  if not statConfig then return 0 end
  -- Option and status overrides.
  local statAmount = self:optionsOverride(stat) or self:statusEffectOverride(stat)
  if not statAmount then
    -- Base stat.
    local base = statConfig.base
    -- Default amount (or 1, so we can boost stats that start at 0), modified by accessory values.
    local accessoryBonus = (base ~= 0 and base or 1) * self:accessoryMods(stat)
    -- Bonuses.
    statAmount = base + self:traitBonus(stat) + self:skillBonus(stat) + self:effectBonus(stat) + self:statusEffectBonus(stat) + self:environmentStatusBonus(stat) + self:optionsBonus(stat) + accessoryBonus
    -- Multipliers.
    statAmount = statAmount * self:traitMult(stat) * self:effectMult(stat) * self:statusEffectMult(stat) * self:environmentStatusMult(stat) * self:optionsMult(stat)
  end
  -- Cap the stat between 0 and it's maxValue.
  cached = math.round(util.clamp(statAmount, statConfig.minValue or 0, statConfig.maxValue or math.huge), 4)
  self.cache[stat] = cached
  return cached
end

function stats:getRaw(stat)
  stat = tostring(stat)
  return self.data.stats[stat]
end

function stats:getVersion()
  return self.version or 1
end

function stats:summary(stat)
  if type(stat) ~= "string" then stat = tostring(stat) end
  local statConfig = self.data.stats[stat]
  if not statConfig then return 0, 0, false, false end

  local base = statConfig.base or 0
  local trait = self.traitStats[stat]
  local effect = self.effectStats[stat]
  local option = self.optionStats[stat]

  local override = option and option[3]
  if override == nil then override = self:statusEffectOverride(stat) end
  if override == nil then override = self:environmentStatusOverride(stat) end

  local totalBonus = (self.skillStats[stat] or 0) + (trait and trait[1] or 0) + (effect and effect[1] or 0) + self:statusEffectBonus(stat) + self:environmentStatusBonus(stat) + (option and option[1] or 0) + ((base ~= 0 and base or 1) * (self.accessoryModifiers[stat] or 0))
  local totalMult = (trait and trait[2] or 1) * (effect and effect[2] or 1) * self:statusEffectMult(stat) * self:environmentStatusMult(stat) * (option and option[2] or 1)
  local raw = override ~= nil and override or ((base + totalBonus) * totalMult)
  local current = self:get(stat)
  local isModified = math.abs(current - base) >= 0.0005 or math.abs(totalBonus) >= 0.0005 or math.abs(totalMult - 1) >= 0.0005 or override ~= nil

  return current, raw, isModified, override ~= nil
end

function stats:breakdown(stat)
  if type(stat) ~= "string" then stat = tostring(stat) end
  local trait = self.traitStats[stat]
  local effect = self.effectStats[stat]
  local option = self.optionStats[stat]
  return {
    skillBonus = self.skillStats[stat] or 0,
    traitBonus = trait and trait[1] or 0,
    traitMult = trait and trait[2] or 1,
    effectBonus = effect and effect[1] or 0,
    effectMult = effect and effect[2] or 1,
    statusBonus = self:statusEffectBonus(stat),
    statusMult = self:statusEffectMult(stat),
    statusOverride = self:statusEffectOverride(stat),
    environmentBonus = self:environmentStatusBonus(stat),
    environmentMult = self:environmentStatusMult(stat),
    environmentOverride = self:environmentStatusOverride(stat),
    optionsBonus = option and option[1] or 0,
    optionsMult = option and option[2] or 1,
    optionsOverride = option and option[3] or nil,
    accessoryMod = self.accessoryModifiers[stat] or 0
  }
end

function stats:calculateSkills()
  self.skillStats = {}
  if not self.skills then return end
  for skillName in pairs(storage.starPounds.skills) do
    local skill = self.skills[skillName]
    if skill then
      if skill.type == "addStat" then
        self.skillStats[skill.stat] = (self.skillStats[skill.stat] or 0) + (skill.amount * (starPounds.moduleFunc("skills", "level", skillName) or 0))
      elseif skill.type == "subtractStat" then
        self.skillStats[skill.stat] = (self.skillStats[skill.stat] or 0) - (skill.amount * (starPounds.moduleFunc("skills", "level", skillName) or 0))
      end
      if skill.stat and self.skillStats[skill.stat] == 0 then
        self.skillStats[skill.stat] = nil
      end
    end
  end
end

function stats:applyStats(statTable, statList, extraLevels)
  statTable = statTable or {}
  if not statList then return statTable end
  extraLevels = extraLevels or 0
  for _, stat in ipairs(statList) do
    local entry = statTable[stat[1]]
    if not entry then
      entry = {0, 1}
      statTable[stat[1]] = entry
    end
    local amount = (extraLevels > 0 and stat[4]) and (stat[3] + extraLevels * stat[4]) or stat[3]
    if stat[2] == "add" then
      entry[1] = entry[1] + amount
    elseif stat[2] == "sub" then
      entry[1] = entry[1] - amount
    elseif stat[2] == "mult" then
      entry[2] = entry[2] * amount
    elseif stat[2] == "override" then
      entry[3] = amount
    end
  end
  return statTable
end

function stats:calculateTraits()
  self.traitStats = {}
  local speciesTraitStats = starPounds.moduleFunc("traits", "speciesTraitStats")
  if not speciesTraitStats then return end
  -- Can't just use this for the stat table since it doesn't recalculate if we edit it.
  for statName, conf in pairs(speciesTraitStats) do
    self.traitStats[statName] = {conf[1], conf[2], conf[3]}
  end
  for traitName in pairs(storage.starPounds.traits.active) do
    local traitConfig = starPounds.moduleFunc("traits", "getConfig", traitName)
    if traitConfig and traitConfig.stats then
      self:applyStats(self.traitStats, traitConfig.stats)
    end
  end
end

function stats:calculateEffects()
  self.effectStats = {}
  if not (storage.starPounds.effects and storage.starPounds.effects.active) then return end
  for effectName, effectData in pairs(storage.starPounds.effects.active) do
    local effectConfig = starPounds.moduleFunc("effects", "getConfig", effectName)
    if effectConfig and effectConfig.stats then
      self:applyStats(self.effectStats, effectConfig.stats, effectData.level - 1)
    end
  end
end

function stats:calculateOptions()
  self.optionStats = {}
  for _, optionConfig in ipairs(self.statOptions) do
    if starPounds.hasOption(optionConfig.name) then
      self:applyStats(self.optionStats, optionConfig.stats)
    end
  end
end

function stats:calculate()
  -- Skill stats.
  self:calculateSkills()
  -- Trait Stats.
  self:calculateTraits()
  -- Effect stats.
  self:calculateEffects()
  -- Options stats.
  self:calculateOptions()
  -- Accessory stats.
  self:accessoryMods()
end
-- Skills -------------------------------------------------------
function stats:skillBonus(stat)
  -- Argument sanitisation.
  stat = tostring(stat)
  return (self.skillStats[stat] or 0)
end
-- Traits -------------------------------------------------------
function stats:traitMult(stat)
  local t = self.traitStats[stat]
  return t and t[2] or 1
end

function stats:traitBonus(stat)
  local t = self.traitStats[stat]
  return t and t[1] or 0
end
-- StarPounds Effects -------------------------------------------
function stats:effectMult(stat)
  local t = self.effectStats[stat]
  return t and t[2] or 1
end

function stats:effectBonus(stat)
  local t = self.effectStats[stat]
  return t and t[1] or 0
end
-- Status Effects -----------------------------------------------
function stats:statusEffectMult(stat)
  return starPounds.moduleFunc("statuses", "getStatusEffectMultiplier", stat) or 1
end

function stats:statusEffectBonus(stat)
  return starPounds.moduleFunc("statuses", "getStatusEffectBonus", stat) or 0
end

function stats:statusEffectOverride(stat)
  return starPounds.moduleFunc("statuses", "getStatusEffectOverride", stat)
end
-- Environment Status Effects -----------------------------------
function stats:environmentStatusMult(stat)
  return starPounds.moduleFunc("statuses", "getEnvironmentStatusMultiplier", stat) or 1
end

function stats:environmentStatusBonus(stat)
  return starPounds.moduleFunc("statuses", "getEnvironmentStatusBonus", stat) or 0
end

function stats:environmentStatusOverride(stat)
  return starPounds.moduleFunc("statuses", "getEnvironmentStatusOverride", stat)
end
-- Options ------------------------------------------------------
function stats:optionsMult(stat)
  local t = self.optionStats[stat]
  return t and t[2] or 1
end

function stats:optionsBonus(stat)
  local t = self.optionStats[stat]
  return t and t[1] or 0
end

function stats:optionsOverride(stat)
  local t = self.optionStats[stat]
  return t and t[3] or nil
end
-- Accessories --------------------------------------------------
function stats:accessoryMods(stat)
  -- Argument sanitisation.
  stat = stat and tostring(stat) or nil
  if not stat then
    local modifiers = {}
    local accessory = starPounds.moduleFunc("accessories", "get")
    if accessory then
      for _, stat in pairs(configParameter(accessory, "stats", {})) do
        if self.data.stats[stat.name] then
          modifiers[stat.name] = math.round((modifiers[stat.name] or 0) + stat.modifier, 3)
        end
      end
    end
    self.accessoryModifiers = modifiers
  else
    return self.accessoryModifiers[stat] or 0
  end
end

function stats:uninit()
  if self.backup then
    self.backup = false
    starPounds.moduleFunc("data", "backup")
  end
  starPounds.events:off("stats:calculate", self.updateEvent)
end

starPounds.modules.stats = stats
