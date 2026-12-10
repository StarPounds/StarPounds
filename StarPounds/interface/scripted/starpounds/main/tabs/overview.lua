-- Overview tab.
local overview = {}

local resistances = {
  {key = "physicalResistance", label = "Physical Resistance", colour = "b7bac1"},
  {key = "iceResistance", label = "Ice Resistance", colour = "3dc2f2"},
  {key = "poisonResistance", label = "Poison Resistance", colour = "00d900"},
  {key = "electricResistance", label = "Electric Resistance", colour = "a373e5"},
  {key = "fireResistance", label = "Fire Resistance", colour = "ff8c00"}
}

function overview:init()
  local starPounds = menu.starPounds

  self.tab = tabField:newTab(tabField.data.overviewTab)
  self.tab.pretty = "Overview"
  self.tab.description = "Live character summary, weight progression, active loadout, and aggregated stats."
  self.tab.tabWidget.toolTip = "Overview"
  self.tab.module = self

  self.portraitTimer = 1
  self.refreshTimer = 0
  self.cardTimer = 1
  self.statFilter = "modified"
  self.statState = {}
  self.statsVersion = 1
  self.lastStatsVersion = starPounds.moduleFunc("stats", "getVersion") or 1
  self.statsDirty = true
  self.skillsDirty = true
  self.accessoryDirty = true
  self.traitsDirty = true
  self.effectsDirty = true
  self.snapshot = {}
  self.cache = {}
  self.baseHealth = root.assetJson("/player.config:statusControllerSettings.stats.maxHealth.baseValue")

  local measured = metagui.measureString("Ag", nil, 7)
  self.statLabelHeight = math.max(8, (measured and measured[2]) or 9)
  self.statRowHeight = self.statLabelHeight + 2

  self:setupPortrait()
  self:loadStatCatalog()
  self:setupSummaryCards()
  self:setupStatTabs()

  overviewWeightBarBody:setFile(string.format("theme/%s/weightBarBody.png", menu.defaultTheme))
  overviewWeightBarOverlay:setFile(string.format("theme/%s/weightBarOverlay.png", menu.defaultTheme))
  if starPounds.getSpeciesData().robotic then
    overviewTraitsIcon:setFile("traitActive_robotic.png")
  end
  -- Tab gap for overview.
  if #menu.tabs.skills.tabs > 0 then
    tabField.tabScroll.children[1]:addChild({type = "spacer", size = 8})
  end
end

function overview:setupPortrait()
  self.portrait = widget.bindCanvas(overviewPortraitCanvas.backingWidget)
  overviewPortraitCanvas.expandMode = {0, 0}
  -- Metagui mutates canvas explicitSize when hidden at init, so return a fresh size table.
  function overviewPortraitCanvas:preferredSize()
    return {96, 46}
  end
  function overviewPortraitCanvas:draw()
    if menu.isCurrentTab("overview") then
      overview:drawPortrait()
    end
  end
end

function overview:loadStatCatalog()
  local statsConfig = root.assetJson("/scripts/starpounds/modules/stats.config")

  self.statTabs = {
    {id = "modified", title = "Modified Stats", icon = "icons/tabs/stats_modified.png", toolTip = "Modified Stats\n^gray;Stats modified from base values.^reset;"}
  }
  for _, tab in ipairs(statsConfig.tabs) do
    local title = tab.pretty or menu.helpers.titleCase(tab.id)
    table.insert(self.statTabs, {
      id = tab.id,
      title = title,
      icon = tab.icon or string.format("icons/tabs/stats_%s.png", tab.id),
      toolTip = tab.description and string.format("%s\n^gray;%s^reset;", title, tab.description) or title
    })
  end
  table.insert(self.statTabs, {id = "all", title = "All Stats", icon = "icons/tabs/stats_all.png", toolTip = "All Stats\n^gray;Show all stats.^reset;"})

  self.stats = {}
  for statName, modStat in pairs(statsConfig.stats) do
    table.insert(self.stats, {
      key = statName,
      modStat = modStat,
      tab = (modStat.tab and modStat.tab ~= "") and modStat.tab or nil,
      pretty = menu.helpers.stripColourCodes(modStat.pretty or statName)
    })
  end
  table.sort(self.stats, function(a, b) return a.pretty:lower() < b.pretty:lower() end)

  self.statsByTab = {all = self.stats}
  for _, stat in ipairs(self.stats) do
    if stat.tab then
      self.statsByTab[stat.tab] = self.statsByTab[stat.tab] or {}
      table.insert(self.statsByTab[stat.tab], stat)
    end
  end
end

function overview:setupSummaryCards()
  function overviewSkillsCard:onClick()
    if menu.tabs.skills.firstTab then
      menu.tabs.skills.firstTab:select()
    end
  end
  function overviewAccessoryCard:onClick()
    local effects = menu.tabs.effects
    if effects and effects.tab then
      effects.tab:select()
      if effects.firstSubTab then
        effects.firstSubTab:select()
      end
    end
  end
  overviewEffectsCard.onClick = overviewAccessoryCard.onClick
  function overviewTraitsCard:onClick()
    if menu.tabs.traits and menu.tabs.traits.tab then
      menu.tabs.traits.tab:select()
    end
  end
  -- Add hover sound to card buttons.
  for _, card in ipairs({overviewSkillsCard, overviewAccessoryCard, overviewTraitsCard, overviewEffectsCard}) do
    menu.helpers.addHoverSound(card)
  end
end

function overview:setupStatTabs()
  overviewStatsTabField.bottomBar:setVisible(false)
  if overviewStatsTabField.stack then
    function overviewStatsTabField.stack:preferredSize()
      return {0, 0}
    end
  end
  local firstStatTab = nil
  for _, tab in ipairs(self.statTabs) do
    local newTab = overviewStatsTabField:newTab({
      id = tab.id,
      title = "",
      icon = tab.icon.."?border=2;00000000;00000000?crop=0;2;18;19",
      contents = {
        {type = "label", fontSize = 7, align = "center", text = tab.title},
        {type = "panel", style = "concave", expandMode = {1, 1}, children = {
          {type = "scrollArea", id = "overviewStatsScroll_"..tab.id, children = {
            {type = "layout", id = "overviewStatsList_"..tab.id, mode = "vertical", expandMode = {1, 0}, spacing = 1, children = {}}
          }}
        }}
      }
    })
    newTab.iconWidget.noAutoCrop = true
    newTab.tabWidget.toolTip = tab.toolTip
    menu.helpers.skipHiddenSize(newTab.contents)
    local scrollArea = _ENV["overviewStatsScroll_"..tab.id]
    if scrollArea then
      function scrollArea:preferredSize()
        return {0, 0}
      end
    end
    if not firstStatTab then
      firstStatTab = newTab
    end
  end

  function overviewStatsTabField:onTabChanged(tab)
    if tab and overview.statFilter ~= tab.id then
      overview.statFilter = tab.id
      overview:updateStats(false)
    end
  end

  if firstStatTab then
    firstStatTab:select()
  end
end

function overview:checkStatsVersion()
  local version = menu.starPounds.moduleFunc("stats", "getVersion") or 1
  if self.lastStatsVersion ~= version then
    self.lastStatsVersion = version
    self.statsVersion = (self.statsVersion or 1) + 1
    self.statsDirty = true
    return true
  end
  return false
end

function overview:onEnter()
  local activeStatTab = overviewStatsTabField.currentTab or overviewStatsTabField.tabs[self.statFilter]
  if activeStatTab and activeStatTab.contents then
    activeStatTab.contents:setVisible(true)
  end
  self:checkStatsVersion()
  self.skillsDirty = true
  self.accessoryDirty = true
  self.traitsDirty = true
  self.effectsDirty = true
  self:refresh(true, false)
  self.portraitTimer = 1
  self.cardTimer = 1
end

function overview:onAdminChanged()
  self.skillsDirty = true
end

function overview:onLevelChanged()
  self.skillsDirty = true
end

function overview:onStatChanged(trace)
  if trace == "size:changed" or trace == "size:weightMultChanged" then
    return
  end
  if trace == "stats:timer" then
    if self:checkStatsVersion() then
      self.skillsDirty = true
      self.traitsDirty = true
      self.effectsDirty = true
    end
    return
  end
  self.lastStatsVersion = menu.starPounds.moduleFunc("stats", "getVersion") or self.lastStatsVersion
  self.statsDirty = true
  self.statsVersion = (self.statsVersion or 1) + 1
  if not trace or trace == "accessories:set" then
    self.accessoryDirty = true
  end
  if not trace or trace == "skills:upgrade" or trace == "skills:forceUnlock" or trace == "skills:set" then
    self.skillsDirty = true
  end
  if not trace or trace == "traits:add" or trace == "traits:remove" or trace == "traits:reset" then
    self.traitsDirty = true
  end
  if not trace or trace == "effects:add" or trace == "effects:remove" or trace == "effects:reset" or trace == "effects:levelDecrease" then
    self.effectsDirty = true
  end
end

function overview:onOptionChanged()
  self.accessoryDirty = true
  self.skillsDirty = true
end

function overview:drawPortrait()
  local starPounds = menu.starPounds
  local portrait = world.entityPortrait(player.id(), "full") or {}
  local baseSize = 43 -- Normal humanoid sprites are 43x43
  local yOffset = ((starPounds.isEnabled() and starPounds.currentSize and starPounds.currentSize.yOffset) or 0) * 8
  local height = baseSize + math.abs(yOffset)
  local width = yOffset ~= 0 and (height * 2) or baseSize
  local scale = math.min(1, baseSize/height, baseSize * 2/width)
  local center = (baseSize / 2) - (yOffset * 0.5) * scale

  self.portrait:clear()
  for _, drawable in ipairs(portrait) do
    if drawable.image then
      local x = (drawable.position and drawable.position[1] or 0) * scale
      local y = (drawable.position and drawable.position[2] or 0) * scale
      self.portrait:drawImage(drawable.image, {48 + x, center + y}, scale, drawable.color or {255, 255, 255, 255}, true)
    end
  end
end

function overview:updateWeightBar()
  local starPounds = menu.starPounds
  local enabled = starPounds.isEnabled()
  local sizes = starPounds.moduleFunc("size", "sizes")
  local sizeIndex = enabled and (starPounds.currentSizeIndex or 1) or 1
  local currentSize = enabled and starPounds.currentSize or sizes[1]
  local previousSize = (enabled and sizeIndex > 1) and sizes[sizeIndex - 1] or nil
  local nextSize = enabled and sizes[sizeIndex + 1] or nil
  if nextSize and nextSize.yOffset and starPounds.hasOption("disableSupersize") then
    nextSize = nil
  end
  local isMaxStage = enabled and (sizeIndex >= #sizes)

  menu.helpers.setLabelText(overviewPrevSizeLabel, enabled and string.format("^gray;%s^reset;", previousSize and menu.helpers.titleCase(previousSize.size) or "-") or "^darkgray;-^reset;")
  menu.helpers.setLabelText(overviewSizeLabel, string.format("%s%s^reset;", not enabled and "^darkgray;" or (isMaxStage and "^red;" or "^#00ebce;"), enabled and menu.helpers.titleCase(currentSize.size) or "Default"))
  menu.helpers.setLabelText(overviewNextSizeLabel, enabled and string.format("^gray;%s^reset;", nextSize and menu.helpers.titleCase(nextSize.size) or "-") or "^darkgray;-^reset;")
  menu.helpers.setLabelText(overviewStartWeightLabel, enabled and string.format("^gray;%s^reset;", menu.helpers.formatWeight(starPounds, currentSize.weight or 0)) or "")
  menu.helpers.setLabelText(overviewWeightLabel, string.format("%s%s^reset;", enabled and "^#00ebce;" or "^darkgray;", menu.helpers.formatWeight(starPounds, enabled and (starPounds.weight or 0) or 0)))
  menu.helpers.setLabelText(overviewNextWeightLabel, enabled and string.format("^gray;%s^reset;", menu.helpers.formatWeight(starPounds, nextSize and nextSize.weight or starPounds.moduleFunc("size", "maximumWeight"))) or "")

  local progress = enabled and (starPounds.moduleFunc("size", "progress") or 0) or 0
  local fillWidth = menu.helpers.round(222 * util.clamp(progress, 0, 1))
  local bar = string.format("theme/%s/%s", menu.defaultTheme, isMaxStage and "weightBarImmobile.png" or "weightBar.png")
  local barKey = string.format("%s:%s", bar, fillWidth)
  if self.cache.weightBarKey == barKey then return end
  self.cache.weightBarKey = barKey

  if fillWidth > 0 then
    overviewWeightBarFill.visible = true
    overviewWeightBarFill:setFile(string.format("%s?crop;0;0;%s;14", bar, fillWidth))
  else
    overviewWeightBarFill.visible = false
  end
  if overviewWeightBarFill.parent.size and overviewWeightBarFill.parent.size[1] > 0 then
    overviewWeightBarFill.parent:updateGeometry()
  else
    overviewWeightBarFill.parent:queueGeometryUpdate()
  end
end

function overview:updateSkillsCard()
  if not self.skillsDirty then return end
  self.skillsDirty = false

  local starPounds = menu.starPounds
  local skillsTab = menu.tabs.skills
  local playerLevel = starPounds.level or starPounds.moduleFunc("data", "get", "level") or 0
  local availableSkills = {}

  for skillName, skill in pairs(skillsTab.filtered) do
    if not (skill.internal or skill.hidden) then
      local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skillName) or 0
      if unlockedLevel < (skill.levels or 1) and skillsTab:meetsRequirements(skill) then
        local experienceCost = starPounds.moduleFunc("skills", "upgradeCost", skillName, unlockedLevel, unlockedLevel + 1) or 0
        if playerLevel >= experienceCost and skillsTab:hasSkillItems(skill) then
          availableSkills[#availableSkills + 1] = {
            key = skillName,
            pretty = menu.helpers.stripColourCodes(skill.pretty or skillName),
            colour = skill.colour,
            cost = math.floor(experienceCost),
            order = skillsTab.tabOrder[skill.tab] or 99
          }
        end
      end
    end
  end
  table.sort(availableSkills, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.pretty:lower() < b.pretty:lower()
  end)

  local availableCount = #availableSkills
  local cacheParts = {tostring(availableCount), tostring(menu.enableUpgrades == true)}
  for _, skill in ipairs(availableSkills) do
    cacheParts[#cacheParts + 1] = skill.key..":"..tostring(skill.cost)
  end
  local cacheKey = table.concat(cacheParts, "|")
  if self.cache.skills == cacheKey then return end
  self.cache.skills = cacheKey

  menu.helpers.setLabelText(overviewSkillsValue, string.format("%s%s available^reset;", availableCount > 0 and "^#b8eb00;" or "^gray;", availableCount))
  if availableCount > 0 then
    local lines = {"^#ccbbff;Skills Available:^reset;"}
    local maxShown = 5
    for i = 1, math.min(availableCount, maxShown) do
      local skill = availableSkills[i]
      lines[#lines + 1] = string.format("^gray;- %s%s ^gray;(^#b8eb00;%s XP^gray;)^reset;", skill.colour and ("^#"..skill.colour..";") or "^lightgray;", skill.pretty, skill.cost)
    end
    if availableCount > maxShown then
      lines[#lines + 1] = string.format("^gray;- %s more...^reset;", availableCount - maxShown)
    end
    lines[#lines + 1] = "^gray;Click to open Skills.^reset;"
    overviewSkillsCard.toolTip = table.concat(lines, "\n")
  else
    overviewSkillsCard.toolTip = "No skills available to unlock.\n^gray;Click to open skills.^reset;"
  end
end

function overview:updateAccessoryCard()
  if not self.accessoryDirty then return end
  self.accessoryDirty = false

  local starPounds = menu.starPounds
  local item = starPounds.moduleFunc("accessories", "get")
  local cacheKey = "none"
  if item then
    local parts = {tostring(item.name or "")}
    if item.parameters then
      parts[#parts + 1] = tostring(item.parameters.shortdescription or "")
      for _, stat in ipairs(item.parameters.stats or {}) do
        parts[#parts + 1] = tostring(stat.name)..":"..tostring(stat.modifier)
      end
    end
    cacheKey = table.concat(parts, "|")
  end
  if self.cache.accessory == cacheKey then return end
  self.cache.accessory = cacheKey

  if not item then
    overviewAccessoryIcon:setFile("backingimagering.png")
    overviewAccessoryIcon:queueRedraw()
    menu.helpers.setLabelText(overviewAccessoryValue, "^gray;None^reset;")
    overviewAccessoryCard.toolTip = "No accessory equipped.\n^gray;Click to open effects.^reset;"
    return
  end

  overviewAccessoryIcon:setFile(menu.helpers.getItemIcon(item, "backingimagering.png"))
  overviewAccessoryIcon:queueRedraw()

  local shortDescription = menu.helpers.configParameter(item, "shortdescription", "Accessory")
  local plainDescription = menu.helpers.stripColourCodes(shortDescription)
  local displayName = #plainDescription <= 10 and plainDescription or (plainDescription:sub(1, 8):gsub("%s+$", "").."...")
  menu.helpers.setLabelText(overviewAccessoryValue, string.format("^gray;%s^reset;", displayName))

  local lines = {shortDescription}
  for _, stat in ipairs(item.parameters and item.parameters.stats or {}) do
    local modStat = starPounds.moduleFunc("stats", "getRaw", stat.name)
    local valueString = menu.helpers.formatAccessoryStatValue(modStat, stat.modifier)
    local statColour = modStat.colour and ("^#"..modStat.colour..";") or ""
    lines[#lines + 1] = string.format("%s %s%s^reset;", valueString, statColour, modStat.pretty)
  end
  lines[#lines + 1] = "^gray;Click to open effects.^reset;"
  overviewAccessoryCard.toolTip = table.concat(lines, "\n")
end

function overview:updateTraitsCard()
  if not self.traitsDirty then return end
  self.traitsDirty = false

  local starPounds = menu.starPounds
  local traitsConfig = menu.tabs.traits.config
  local activeTraitKeys = {}
  for traitName in pairs(starPounds.moduleFunc("traits", "get")) do
    activeTraitKeys[#activeTraitKeys + 1] = traitName
  end
  table.sort(activeTraitKeys)

  local basePoints = math.floor(starPounds.getStat("traitPoints"))
  local cacheKey = tostring(basePoints).."|"..table.concat(activeTraitKeys, ",")
  if self.cache.traits == cacheKey then return end
  self.cache.traits = cacheKey

  local remainingPoints = basePoints
  for _, traitName in ipairs(activeTraitKeys) do
    local traitConfig = traitsConfig.traits[traitName]
    if traitConfig and traitConfig.points then
      remainingPoints = remainingPoints + traitConfig.points
    end
  end
  menu.helpers.setLabelText(overviewTraitsValue, string.format("%s%s points", remainingPoints > 0 and "^#ccbbff;" or "^gray;", remainingPoints))
  overviewTraitsCard.toolTip = string.format("^#ccbbff;Active traits: ^reset;%s\n^gray;Click to open traits.^reset;", #activeTraitKeys)
end

function overview:updateEffectsCard()
  if not self.effectsDirty then return end
  self.effectsDirty = false

  local starPounds = menu.starPounds
  local sortedKeys = menu.tabs.effects.sortedKeys
  if not sortedKeys then
    sortedKeys = {}
    for effectKey in pairs(menu.tabs.effects.definitions or {}) do
      sortedKeys[#sortedKeys + 1] = effectKey
    end
    table.sort(sortedKeys)
  end

  local maxShown = 5
  local activeLines = {}
  local activeCount = 0
  for _, effectKey in ipairs(sortedKeys) do
    local effectData = starPounds.moduleFunc("effects", "get", effectKey)
    if effectData then
      local effectConfig = starPounds.moduleFunc("effects", "getConfig", effectKey)
      if not effectConfig.hidden then
        activeCount = activeCount + 1
        if activeCount <= maxShown then
          local levelText = (effectConfig.levels and effectConfig.levels > 1) and string.format(" (%s)", effectData.level or 1) or ""
          local effectColour = menu.helpers.effectTypeColour(effectConfig.type)
          activeLines[#activeLines + 1] = string.format("^gray;- %s%s^gray;%s^reset;", effectColour, effectConfig.pretty, levelText)
        end
      end
    end
  end

  local cacheKey = tostring(activeCount).."|"..table.concat(activeLines, "\n")
  if self.cache.effects == cacheKey then return end
  self.cache.effects = cacheKey

  menu.helpers.setLabelText(overviewEffectsValue, string.format("%s%s active^reset;", activeCount > 0 and "^lightgray;" or "^gray;", activeCount))
  if activeCount > 0 then
    if activeCount > maxShown then
      activeLines[#activeLines + 1] = string.format("^gray;- %s more...^reset;", activeCount - maxShown)
    end
    overviewEffectsCard.toolTip = "^#ccbbff;Active Effects:^reset;\n"..table.concat(activeLines, "\n").."\n^gray;Click to open effects.^reset;"
  else
    overviewEffectsCard.toolTip = "No active effects.\n^gray;Click to open effects.^reset;"
  end
end

function overview:updateSummaryCards()
  self:updateSkillsCard()
  self:updateAccessoryCard()
  self:updateTraitsCard()
  self:updateEffectsCard()
end

function overview:fetchStatModifiers(statName, base)
  local starPounds = menu.starPounds
  local mods = starPounds.moduleFunc("stats", "breakdown", statName) or {}
  mods.environmentBonus = mods.environmentBonus or 0
  mods.environmentMult = mods.environmentMult or 1
  mods.override = mods.optionsOverride ~= nil and mods.optionsOverride or (mods.statusOverride ~= nil and mods.statusOverride or mods.environmentOverride)
  mods.totalBonus = mods.skillBonus + mods.traitBonus + mods.effectBonus + mods.statusBonus + mods.environmentBonus + mods.optionsBonus + ((base ~= 0 and base or 1) * mods.accessoryMod)
  mods.totalMult = mods.traitMult * mods.effectMult * mods.statusMult * mods.environmentMult * mods.optionsMult
  mods.raw = mods.override ~= nil and mods.override or ((base + mods.totalBonus) * mods.totalMult)

  return mods
end

function overview:buildStatRow(stat)
  local modStat = stat.modStat
  local base = modStat.base or 0
  local current, raw, isModified, hasOverride = menu.starPounds.moduleFunc("stats", "summary", stat.key)

  return {stat = stat, current = current, raw = raw, base = base, delta = current - base, isModified = isModified, hasOverride = hasOverride}
end

function overview:formatStatValueDisplay(row)
  local modStat = row.stat.modStat
  local atMax = modStat.maxValue ~= nil and ((row.raw > modStat.maxValue + 0.0005) or (row.isModified and row.current >= modStat.maxValue - 0.0005))
  local atMin = modStat.minValue ~= nil and ((row.raw < modStat.minValue - 0.0005) or (row.isModified and row.current <= modStat.minValue + 0.0005))

  if row.hasOverride or atMax or atMin then
    return string.format("^yellow;%s^reset;", menu.helpers.formatStatNumber(modStat, row.current))
  elseif not row.isModified then
    return string.format("^gray;%s^reset;", menu.helpers.formatStatNumber(modStat, row.current))
  elseif math.abs(row.delta) >= 0.0005 then
    local isPositive = (modStat.negative and row.delta < 0) or (not modStat.negative and row.delta > 0)
    return string.format("%s%s^reset;", isPositive and "^green;" or "^red;", menu.helpers.formatStatNumber(modStat, row.current))
  end
  return menu.helpers.formatStatNumber(modStat, row.current)
end

function overview:buildStatTooltip(row, scalingFactor)
  local stat = row.stat
  local modStat = stat.modStat
  local mods = row.mods or self:fetchStatModifiers(stat.key, row.base)

  local lines = {string.format("%s%s^reset;", modStat.colour and ("^#"..modStat.colour..";") or "^#ccbbff;", modStat.pretty or stat.key)}
  if modStat.description then
    lines[#lines + 1] = "^gray;^set;"..modStat.description.."^white;^set;^reset;"
  end

  local displayCurrent = util.clamp(modStat.scaling and (row.current * scalingFactor) or row.current, modStat.minValue or 0, modStat.maxValue or math.huge)
  local weightScaleText = modStat.scaling and string.format("^#00ebce;%sx^reset;", menu.helpers.trimNumber(scalingFactor, 2)) or nil
  local effectiveRaw = modStat.scaling and (mods.raw * scalingFactor) or mods.raw

  local capValue = nil
  if modStat.maxValue ~= nil and ((effectiveRaw > modStat.maxValue + 0.0005) or (row.isModified and displayCurrent >= modStat.maxValue - 0.0005)) then
    capValue = modStat.maxValue
  elseif modStat.minValue ~= nil and ((effectiveRaw < modStat.minValue - 0.0005) or (row.isModified and (not modStat.scaling or scalingFactor > 0.0005) and displayCurrent <= modStat.minValue + 0.0005)) then
    capValue = modStat.minValue
  end

  lines[#lines + 1] = ""
  lines[#lines + 1] = string.format("^gray;Base: ^reset;%s  ^gray;|  %s: ^reset;%s%s^reset;", menu.helpers.formatStatNumber(modStat, row.base), mods.override and "Override" or "Current", (capValue ~= nil or mods.override ~= nil) and "^yellow;" or "", menu.helpers.formatStatNumber(modStat, displayCurrent))

  if mods.override == nil then
    local summaryParts = {}
    if math.abs(mods.totalBonus) >= 0.0005 then
      summaryParts[#summaryParts + 1] = menu.helpers.formatStatDelta(modStat, mods.totalBonus)
    end
    if math.abs(mods.totalMult - 1) >= 0.0005 then
      summaryParts[#summaryParts + 1] = menu.helpers.formatStatMult(modStat, mods.totalMult)
    end
    if weightScaleText then
      summaryParts[#summaryParts + 1] = weightScaleText
    end
    if #summaryParts > 0 then
      lines[#lines + 1] = string.format("^gray;Modifiers: ^reset;%s", table.concat(summaryParts, " ^gray;x ^reset;"))
    elseif math.abs(row.delta) >= 0.0005 then
      lines[#lines + 1] = string.format("^gray;Net Change: ^reset;%s", menu.helpers.formatStatDelta(modStat, row.delta))
    end
  end

  local sourceLines = {}
  local function addSource(line)
    if line then sourceLines[#sourceLines + 1] = line end
  end
  addSource(menu.helpers.formatStatSource("Skills", modStat, mods.skillBonus, nil, nil, false))
  addSource(menu.helpers.formatStatSource("Traits", modStat, mods.traitBonus, mods.traitMult, nil, false))
  addSource(menu.helpers.formatStatSource("Effects", modStat, mods.effectBonus, mods.effectMult, nil, false))
  addSource(menu.helpers.formatStatSource("Statuses", modStat, mods.statusBonus, mods.statusMult, mods.statusOverride, false))
  addSource(menu.helpers.formatStatSource("Environment", modStat, mods.environmentBonus, mods.environmentMult, mods.environmentOverride, false))
  addSource(menu.helpers.formatStatSource("Accessory", modStat, mods.accessoryMod, nil, nil, true))
  addSource(menu.helpers.formatStatSource("Options", modStat, mods.optionsBonus, mods.optionsMult, mods.optionsOverride, false))
  if weightScaleText then
    sourceLines[#sourceLines + 1] = string.format("^gray;- Weight: ^reset;%s", weightScaleText)
  end
  if capValue ~= nil then
    sourceLines[#sourceLines + 1] = string.format("^gray;- Capped: ^yellow;%s^reset;", menu.helpers.formatStatNumber(modStat, capValue))
  end

  if #sourceLines > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "^#ccbbff;Sources:^reset;"
    for _, line in ipairs(sourceLines) do
      lines[#lines + 1] = line
    end
  end
  return table.concat(lines, "\n")
end

function overview:getStatTooltip(slot)
  local row = slot.row
  if not row then return nil end
  local starPounds = menu.starPounds
  local scalingFactor = row.stat.modStat.scaling and (starPounds.isEnabled() and (starPounds.moduleFunc("size", "effectScaling") or 0) or 0) or 0
  if slot.toolTip and slot.toolTipVersion == self.statsVersion and slot.toolTipScaling == scalingFactor then
    return slot.toolTip
  end
  slot.toolTip = self:buildStatTooltip(row, scalingFactor)
  slot.toolTipVersion = self.statsVersion
  slot.toolTipScaling = scalingFactor
  return slot.toolTip
end

local function addListChild(listWidget, def)
  local prev = rawget(listWidget, "queueGeometryUpdate")
  listWidget.queueGeometryUpdate = function() end
  local child = listWidget:addChild(def)
  listWidget.queueGeometryUpdate = prev
  return child
end

function overview:applyStatRow(filter, statsList, tabState, index, row)
  local modStat = row.stat.modStat
  local rowKey = string.format("%s|%s|%s|%s|%s", row.stat.key, row.current, row.raw, row.isModified and 1 or 0, row.hasOverride and 1 or 0)

  local slot = tabState.slots[index]
  if slot and slot.rowKey == rowKey then
    slot.row = row
    slot.toolTip = nil
    if not slot.visible then
      menu.helpers.setVisible(slot.item, true, true)
      slot.visible = true
      return true, false
    end
    return false, false
  end

  local statName = string.format("%s%s^reset;", modStat.colour and ("^#"..modStat.colour..";") or "^lightgray;", row.stat.pretty)
  local statValue = self:formatStatValueDisplay(row)

  if not slot then
    local itemId = string.format("overviewStatRow_%s_%s", filter, index)
    local nameId = string.format("overviewStatName_%s_%s", filter, index)
    local valueId = string.format("overviewStatValue_%s_%s", filter, index)
    addListChild(statsList, {
      type = "listItem", id = itemId, noAutoSelect = true, padding = 1, expandMode = {1, 0}, children = {
        {mode = "stack"},
        {type = "label", id = nameId, fontSize = 7, align = "left", wrap = false, expandMode = {1, 0}, text = statName},
        {type = "label", id = valueId, fontSize = 7, align = "right", wrap = false, expandMode = {1, 0}, text = statValue}
      }
    })
    local item = _ENV[itemId]
    local nameLabel = _ENV[nameId]
    local valueLabel = _ENV[valueId]
    local rowHeight = self.statRowHeight
    local labelHeight = self.statLabelHeight
    function item:preferredSize(width) return {width or 0, rowHeight} end
    function nameLabel:preferredSize(width) return {width or 0, labelHeight} end
    function valueLabel:preferredSize(width) return {width or 0, labelHeight} end

    slot = {
      item = item,
      nameLabel = nameLabel,
      valueLabel = valueLabel,
      nameText = statName,
      valueText = statValue,
      rowKey = rowKey,
      visible = true,
      row = row
    }
    function item:getToolTip()
      return overview:getStatTooltip(slot)
    end
    tabState.slots[index] = slot
    return true, true
  end

  local layoutChanged = false
  slot.row = row
  slot.rowKey = rowKey
  slot.toolTip = nil
  if not slot.visible then
    menu.helpers.setVisible(slot.item, true, true)
    slot.visible = true
    layoutChanged = true
  end
  if slot.nameText ~= statName then
    menu.helpers.setLabelText(slot.nameLabel, statName)
    slot.nameText = statName
  end
  if slot.valueText ~= statValue then
    menu.helpers.setLabelText(slot.valueLabel, statValue)
    slot.valueText = statValue
  end
  return layoutChanged, false
end

function overview:populateStats(filter, maxNewRows)
  local tabState = self.statState[filter]
  if not (tabState and tabState.pending) then return end

  local statsList = _ENV["overviewStatsList_"..filter]
  local rows = tabState.rows or {}
  local layoutChanged = false

  if #rows == 0 then
    for i = 1, #tabState.slots do
      local slot = tabState.slots[i]
      if slot.visible then
        menu.helpers.setVisible(slot.item, false, true)
        slot.visible = false
        layoutChanged = true
      end
    end
    if not tabState.emptyLabel then
      local emptyId = "overviewStatEmpty_"..filter
      addListChild(statsList, {
        type = "label", id = emptyId, fontSize = 7, align = "center", expandMode = {1, 0},
        text = filter == "modified" and "\n^gray;No modified stats." or "\n^gray;No stats in this category.^reset;"
      })
      tabState.emptyLabel = _ENV[emptyId]
      tabState.emptyVisible = true
      layoutChanged = true
    elseif not tabState.emptyVisible then
      menu.helpers.setVisible(tabState.emptyLabel, true, true)
      tabState.emptyVisible = true
      layoutChanged = true
    end
    tabState.pending = false
    tabState.rows = nil
  else
    if tabState.emptyLabel and tabState.emptyVisible then
      menu.helpers.setVisible(tabState.emptyLabel, false, true)
      tabState.emptyVisible = false
      layoutChanged = true
    end
    local createdCount = 0
    for i = tabState.nextRow, #rows do
      local changed, created = self:applyStatRow(filter, statsList, tabState, i, rows[i])
      if changed then layoutChanged = true end
      tabState.nextRow = i + 1
      if created then
        createdCount = createdCount + 1
        if createdCount >= maxNewRows and i < #rows then
          break
        end
      end
    end
    if tabState.nextRow > #rows then
      for i = #rows + 1, #tabState.slots do
        local slot = tabState.slots[i]
        if slot.visible then
          menu.helpers.setVisible(slot.item, false, true)
          slot.visible = false
          layoutChanged = true
        end
      end
      tabState.pending = false
      tabState.rows = nil
    end
  end

  if layoutChanged then
    menu.helpers.updateGeometry(_ENV["overviewStatsScroll_"..filter])
  end
end

function overview:updateStats(force)
  local filter = self.statFilter
  local tabState = self.statState[filter]
  if not tabState then
    tabState = {slots = {}, emptyLabel = nil, emptyVisible = false}
    self.statState[filter] = tabState
  end

  if not force and tabState.completedVersion == self.statsVersion and not tabState.pending then
    return
  end

  local statList = filter == "modified" and self.stats or (self.statsByTab[filter] or {})
  local rows = {}
  for _, stat in ipairs(statList) do
    local row = self:buildStatRow(stat)
    if filter ~= "modified" or row.isModified then
      rows[#rows + 1] = row
    end
  end

  tabState.rows = rows
  tabState.nextRow = 1
  tabState.pending = true
  tabState.completedVersion = self.statsVersion
  self:populateStats(filter, 16)
end

local function setQuickStats(namesText, valuesText)
  local formattedNames = metagui.formatText(namesText)
  local formattedValues = metagui.formatText(valuesText)
  if overviewQuickStatNames.text == formattedNames and overviewQuickStatValues.text == formattedValues then
    return
  end
  local _, oldLines = (overviewQuickStatNames.text or ""):gsub("\n", "")
  local _, newLines = formattedNames:gsub("\n", "")
  if oldLines == newLines and overviewQuickStatNames.size and overviewQuickStatNames.size[1] > 0 then
    menu.helpers.setLabelText(overviewQuickStatNames, namesText)
    menu.helpers.setLabelText(overviewQuickStatValues, valuesText)
  else
    overviewQuickStatNames.text = formattedNames
    overviewQuickStatNames:queueRedraw()
    overviewQuickStatValues.text = formattedValues
    overviewQuickStatValues:queueRedraw()
    menu.helpers.updateGeometry(overviewSidebarScroll)
  end
end

function overview:updateSidebar()
  if not menu.isCurrentTab("overview") then return end

  local starPounds = menu.starPounds
  local enabled = starPounds.isEnabled()
  local currentSize = enabled and starPounds.currentSize or {size = "", healthMultiplier = 1, movementMultiplier = 1}
  local weightMultiplier = enabled and (starPounds.weightMultiplier or 1) or 1

  menu.helpers.setLabelText(descriptionTitle, world.entityName(player.id()) or "Character")
  local statusText = string.format("%s\n%s%s^reset;", enabled and "^green;< Enabled >^reset;" or "^red;< Disabled >^reset;", enabled and "^#00ebce;" or "^gray;", menu.helpers.titleCase(currentSize.size))
  menu.helpers.setLabelText(overviewStatusText or descriptionText, statusText)

  if not enabled then
    setQuickStats("^gray;Mod disabled.^reset;", "")
    return
  end

  local names = {}
  local values = {}
  local scalingFactor = starPounds.moduleFunc("size", "effectScaling") or 0

  -- Max health gained from weight multiplier.
  local healthGain = menu.helpers.round(((currentSize.healthMultiplier or 1) - 1) * starPounds.getStat("health"), 2) * self.baseHealth
  if math.abs(healthGain) >= 0.5 then
    local roundedGain = menu.helpers.round(healthGain)
    names[#names + 1] = "^#cf1b1b;Max Health:^reset;"
    values[#values + 1] = string.format("%s%s%s^reset;", roundedGain > 0 and "^green;" or "^red;", roundedGain > 0 and "+" or "", roundedGain)
  end
  -- Movement speed.
  local moveMult = starPounds.movementMultiplier or 1
  if math.abs(moveMult - 1) >= 0.005 then
    names[#names + 1] = "^#1a87ed;Movement:^reset;"
    values[#values + 1] = menu.helpers.formatPercentChange(moveMult - 1, false)
  end
  -- Shield health.
  local shieldBonus = starPounds.getStat("shieldHealth") * scalingFactor
  if math.abs(shieldBonus) >= 0.005 then
    names[#names + 1] = "^#c8c800;Shield HP:^reset;"
    values[#values + 1] = menu.helpers.formatPercentChange(shieldBonus, false)
  end
  -- Knockback.
  local massMult = 1 + (weightMultiplier - 1) * starPounds.getStat("weightMultiplier")
  local effectiveKnockback = (1 + (massMult - 1) * math.max(0, 1 - starPounds.getStat("knockbackResistance")))/math.max(massMult, 0.001)
  if math.abs(effectiveKnockback - 1) >= 0.005 then
    names[#names + 1] = "^#82899b;Knockback:^reset;"
    values[#values + 1] = menu.helpers.formatPercentChange(effectiveKnockback - 1, true)
  end
  -- Mass.
  if math.abs(massMult - 1) >= 0.05 then
    names[#names + 1] = "^lightgray;Mass:^reset;"
    values[#values + 1] = string.format("^lightgray;%sx^reset;", menu.helpers.trimNumber(massMult, 1))
  end
  -- Vanilla resistances.
  if scalingFactor > 0 then
    for _, resistance in ipairs(resistances) do
      local effective = starPounds.getStat(resistance.key) * scalingFactor
      if math.abs(effective) >= 0.005 then
        names[#names + 1] = string.format("^#%s;%s:^reset;", resistance.colour, resistance.label)
        values[#values + 1] = menu.helpers.formatPercentChange(effective, false)
      end
    end
  end

  local namesText = #names == 0 and "^gray;No changed stats.^reset;" or table.concat(names, "\n")
  local valuesText = #names == 0 and "" or table.concat(values, "\n")
  setQuickStats(namesText, valuesText)
end

function overview:refresh(forcePortrait, forceStats)
  if not menu.isCurrentTab("overview") then return end
  if forcePortrait then
    self:drawPortrait()
  end
  self:updateWeightBar()
  self:updateSummaryCards()
  self:updateSidebar()

  local tabState = self.statState[self.statFilter]
  local tabNeedsUpdate = not tabState or tabState.completedVersion ~= self.statsVersion
  if forceStats or self.statsDirty or tabNeedsUpdate then
    self:updateStats(forceStats)
    self.statsDirty = false
  end

  local starPounds = menu.starPounds
  self.snapshot.sizeIndex = starPounds.currentSizeIndex
  self.snapshot.variant = starPounds.currentVariant
  self.snapshot.enabled = starPounds.isEnabled()
  self.snapshot.unit = starPounds.getOption("weightUnit") or "metric"
end

function overview:update(dt)
  if not (self.tab and menu.isCurrentTab("overview")) then return end

  local activeState = self.statState[self.statFilter]
  if activeState and activeState.pending then
    self:populateStats(self.statFilter, 10)
  end

  local starPounds = menu.starPounds
  local enabledChanged = self.snapshot.enabled ~= starPounds.isEnabled()
  local sizeChanged = self.snapshot.sizeIndex ~= starPounds.currentSizeIndex or self.snapshot.variant ~= starPounds.currentVariant or enabledChanged
  local unitChanged = self.snapshot.unit ~= (starPounds.getOption("weightUnit") or "metric")

  if sizeChanged or unitChanged then
    if enabledChanged then
      self.statsDirty = true
      self.statsVersion = (self.statsVersion or 1) + 1
    end
    self:refresh(false, false)
    self.refreshTimer = 0.25
    if sizeChanged then
      self.portraitTimer = 0
    end
    return
  end
  -- Update the cards (skills available, effects, etc) every second, just in case we pick up an item or an effect expires.
  self.cardTimer = math.max(self.cardTimer - dt, 0)
  if self.cardTimer == 0 then
    self.cardTimer = 1
    self.skillsDirty = true
    self.effectsDirty = true
  end
  -- Refresh player stats and weight.
  self.refreshTimer = math.max(self.refreshTimer - dt, 0)
  if self.refreshTimer == 0 then
    self.refreshTimer = 0.25
    self:checkStatsVersion()
    self:updateWeightBar()
    self:updateSummaryCards()
    self:updateSidebar()
    if self.statsDirty then
      self:updateStats(false)
      self.statsDirty = false
    end
  end
  -- Refresh the portrait.
  self.portraitTimer = math.max(self.portraitTimer - dt, 0)
  if self.portraitTimer == 0 then
    self.portraitTimer = 1
    self:drawPortrait()
  end
end

menu.tabs.overview = overview
