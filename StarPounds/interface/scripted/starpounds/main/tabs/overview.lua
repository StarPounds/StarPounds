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
  self.statFilter = "modified"
  self.statState = {}
  self.statsVersion = 1
  self.statsDirty = true
  self.scalingDirty = false
  self.accessoryDirty = true
  self.snapshot = {}
  self.cache = {}
  self.baseHealth = root.assetJson("/player.config:statusControllerSettings.stats.maxHealth.baseValue")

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
end

function overview:setupStatTabs()
  overviewStatsTabField.bottomBar:setVisible(false)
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

function overview:onEnter()
  local activeStatTab = overviewStatsTabField.currentTab or overviewStatsTabField.tabs[self.statFilter]
  if activeStatTab and activeStatTab.contents then
    activeStatTab.contents:setVisible(true)
  end
  self.accessoryDirty = true
  self:refresh(true, false)
  self.portraitTimer = 1
end

function overview:onStatChanged(trace)
  if trace == "size:changed" then
    self.scalingDirty = true
  elseif trace ~= "size:weightMultChanged" then
    self.statsDirty = true
    self.statsVersion = (self.statsVersion or 1) + 1
  end
  if trace == "accessories:set" or not trace then
    self.accessoryDirty = true
  end
end

function overview:onOptionChanged()
  self.accessoryDirty = true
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

  overviewSkillsValue:setText(string.format("%s%s available^reset;", availableCount > 0 and "^#b8eb00;" or "^gray;", availableCount))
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
    overviewAccessoryValue:setText("^gray;None^reset;")
    overviewAccessoryCard.toolTip = "No accessory equipped.\n^gray;Click to open effects.^reset;"
    return
  end

  overviewAccessoryIcon:setFile(menu.helpers.getItemIcon(item, "backingimagering.png"))
  overviewAccessoryIcon:queueRedraw()

  local shortDescription = menu.helpers.configParameter(item, "shortdescription", "Accessory")
  local plainDescription = menu.helpers.stripColourCodes(shortDescription)
  local displayName = #plainDescription <= 10 and plainDescription or (plainDescription:sub(1, 8):gsub("%s+$", "").."...")
  overviewAccessoryValue:setText(string.format("^gray;%s^reset;", displayName))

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
  overviewTraitsValue:setText(string.format("%s%s points", remainingPoints > 0 and "^#ccbbff;" or "^gray;", remainingPoints))
  overviewTraitsCard.toolTip = string.format("^#ccbbff;Active traits: ^reset;%s\n^gray;Click to open traits.^reset;", #activeTraitKeys)
end

function overview:updateEffectsCard()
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

  overviewEffectsValue:setText(string.format("%s%s active^reset;", activeCount > 0 and "^lightgray;" or "^gray;", activeCount))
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
  local starPounds = menu.starPounds
  local statName = stat.key
  local modStat = stat.modStat
  local base = modStat.base or 0
  local current = util.clamp(starPounds.getStat(statName), modStat.minValue or 0, modStat.maxValue or math.huge)
  local mods = self:fetchStatModifiers(statName, base)
  local delta = current - base
  local isModified = math.abs(delta) >= 0.0005 or math.abs(mods.totalBonus) >= 0.0005 or math.abs(mods.totalMult - 1) >= 0.0005 or mods.override ~= nil

  return {stat = stat, current = current, base = base, delta = delta, isModified = isModified, mods = mods}
end

function overview:formatStatValueDisplay(row)
  local modStat = row.stat.modStat
  local mods = row.mods
  local atMax = modStat.maxValue ~= nil and ((mods.raw > modStat.maxValue + 0.0005) or (row.isModified and row.current >= modStat.maxValue - 0.0005))
  local atMin = modStat.minValue ~= nil and ((mods.raw < modStat.minValue - 0.0005) or (row.isModified and row.current <= modStat.minValue + 0.0005))

  if mods.override ~= nil or atMax or atMin then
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
  local mods = row.mods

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

function overview:applyStatRow(filter, statsList, tabState, index, row, scalingFactor)
  local modStat = row.stat.modStat
  local mods = row.mods
  local rowKey = string.format("%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s",
    row.stat.key, row.current,
    mods.skillBonus, mods.traitBonus, mods.traitMult,
    mods.effectBonus, mods.effectMult,
    mods.statusBonus, mods.statusMult, tostring(mods.statusOverride),
    mods.environmentBonus, mods.environmentMult, tostring(mods.environmentOverride),
    mods.optionsBonus, mods.optionsMult, tostring(mods.optionsOverride),
    mods.accessoryMod, modStat.scaling and scalingFactor or 0
  )

  local slot = tabState.slots[index]
  if slot and slot.rowKey == rowKey then
    slot.row = row
    if not slot.visible then
      slot.item:setVisible(true)
      slot.visible = true
      return true
    end
    return false
  end

  local statName = string.format("%s%s^reset;", modStat.colour and ("^#"..modStat.colour..";") or "^lightgray;", row.stat.pretty)
  local statValue = self:formatStatValueDisplay(row)
  local toolTip = self:buildStatTooltip(row, scalingFactor)

  if not slot then
    local itemId = string.format("overviewStatRow_%s_%s", filter, index)
    local nameId = string.format("overviewStatName_%s_%s", filter, index)
    local valueId = string.format("overviewStatValue_%s_%s", filter, index)
    statsList:addChild({
      type = "listItem", id = itemId, noAutoSelect = true, padding = 1, expandMode = {1, 0}, toolTip = toolTip, children = {
        {mode = "stack"},
        {type = "label", id = nameId, fontSize = 7, align = "left", wrap = false, expandMode = {1, 0}, text = statName},
        {type = "label", id = valueId, fontSize = 7, align = "right", wrap = false, expandMode = {1, 0}, text = statValue}
      }
    })
    tabState.slots[index] = {
      item = _ENV[itemId],
      nameLabel = _ENV[nameId],
      valueLabel = _ENV[valueId],
      nameText = statName,
      valueText = statValue,
      toolTip = toolTip,
      rowKey = rowKey,
      visible = true,
      row = row
    }
    return true
  end

  local layoutChanged = false
  slot.row = row
  slot.rowKey = rowKey
  if not slot.visible then
    slot.item:setVisible(true)
    slot.visible = true
    layoutChanged = true
  end
  if slot.nameText ~= statName then
    slot.nameLabel:setText(statName)
    slot.nameText = statName
  end
  if slot.valueText ~= statValue then
    slot.valueLabel:setText(statValue)
    slot.valueText = statValue
  end
  if slot.toolTip ~= toolTip then
    slot.item.toolTip = toolTip
    slot.toolTip = toolTip
  end
  return layoutChanged
end

function overview:updateScalingStats()
  local filter = self.statFilter
  local tabState = self.statState[filter]
  if not tabState then return end

  local starPounds = menu.starPounds
  local scalingFactor = starPounds.isEnabled() and (starPounds.moduleFunc("size", "effectScaling") or 0) or 0
  if tabState.scalingFactor == scalingFactor then return end
  tabState.scalingFactor = scalingFactor

  local statsList = _ENV["overviewStatsList_"..filter]
  local layoutChanged = false
  for i = 1, #tabState.slots do
    local slot = tabState.slots[i]
    if slot.visible and slot.row and slot.row.stat.modStat.scaling then
      if self:applyStatRow(filter, statsList, tabState, i, slot.row, scalingFactor) then
        layoutChanged = true
      end
    end
  end

  if layoutChanged then
    statsList:queueGeometryUpdate()
    _ENV["overviewStatsScroll_"..filter]:queueGeometryUpdate()
  end
end

function overview:updateStats(force)
  local starPounds = menu.starPounds
  local filter = self.statFilter
  local statsList = _ENV["overviewStatsList_"..filter]
  local tabState = self.statState[filter]
  if not tabState then
    tabState = {slots = {}, emptyLabel = nil, emptyVisible = false}
    self.statState[filter] = tabState
  end

  local scalingFactor = starPounds.isEnabled() and (starPounds.moduleFunc("size", "effectScaling") or 0) or 0
  if not force and tabState.completedVersion == self.statsVersion then
    if tabState.scalingFactor ~= scalingFactor then
      self:updateScalingStats()
    end
    return
  end

  tabState.scalingFactor = scalingFactor
  local statList = filter == "modified" and self.stats or (self.statsByTab[filter] or {})
  local rowIndex = 1
  local layoutChanged = false

  for _, stat in ipairs(statList) do
    local row = self:buildStatRow(stat)
    if filter ~= "modified" or row.isModified then
      if tabState.emptyLabel and tabState.emptyVisible then
        tabState.emptyLabel:setVisible(false)
        tabState.emptyVisible = false
        layoutChanged = true
      end
      if self:applyStatRow(filter, statsList, tabState, rowIndex, row, scalingFactor) then
        layoutChanged = true
      end
      rowIndex = rowIndex + 1
    end
  end

  if rowIndex == 1 then
    for i = 1, #tabState.slots do
      local slot = tabState.slots[i]
      if slot.visible then
        slot.item:setVisible(false)
        slot.visible = false
        layoutChanged = true
      end
    end
    if not tabState.emptyLabel then
      local emptyId = "overviewStatEmpty_"..filter
      statsList:addChild({
        type = "label", id = emptyId, fontSize = 7, align = "center", expandMode = {1, 0},
        text = filter == "modified" and "\n^gray;No modified stats." or "\n^gray;No stats in this category.^reset;"
      })
      tabState.emptyLabel = _ENV[emptyId]
      tabState.emptyVisible = true
      layoutChanged = true
    elseif not tabState.emptyVisible then
      tabState.emptyLabel:setVisible(true)
      tabState.emptyVisible = true
      layoutChanged = true
    end
  else
    for i = rowIndex, #tabState.slots do
      local slot = tabState.slots[i]
      if slot.visible then
        slot.item:setVisible(false)
        slot.visible = false
        layoutChanged = true
      end
    end
  end

  tabState.completedVersion = self.statsVersion
  if layoutChanged then
    statsList:queueGeometryUpdate()
    _ENV["overviewStatsScroll_"..filter]:queueGeometryUpdate()
  end
end

function overview:updateSidebar()
  if not menu.isCurrentTab("overview") then return end

  local starPounds = menu.starPounds
  local enabled = starPounds.isEnabled()
  local currentSize = enabled and starPounds.currentSize or {size = "", healthMultiplier = 1, movementMultiplier = 1}
  local weightMultiplier = enabled and (starPounds.weightMultiplier or 1) or 1

  descriptionTitle:setText(world.entityName(player.id()) or "Character")
  local statusText = string.format("%s\n%s%s^reset;", enabled and "^green;< Enabled >^reset;" or "^red;< Disabled >^reset;", enabled and "^#00ebce;" or "^gray;", menu.helpers.titleCase(currentSize.size))
  local statusLabel = overviewStatusText or descriptionText
  if statusLabel and statusLabel.text ~= metagui.formatText(statusText) then
    statusLabel:setText(statusText)
  end

  if not enabled then
    overviewQuickStatNames:setText("^gray;Mod disabled.^reset;")
    overviewQuickStatValues:setText("")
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
  local formattedNames = metagui.formatText(namesText)
  local formattedValues = metagui.formatText(valuesText)
  if overviewQuickStatNames.text ~= formattedNames then
    overviewQuickStatNames:setText(namesText)
    overviewQuickStatValues:setText(valuesText)
  elseif overviewQuickStatValues.text ~= formattedValues then
    menu.helpers.setLabelText(overviewQuickStatValues, valuesText)
  end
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
    self.scalingDirty = false
  elseif self.scalingDirty then
    self:updateScalingStats()
    self.scalingDirty = false
  end

  local starPounds = menu.starPounds
  self.snapshot.sizeIndex = starPounds.currentSizeIndex
  self.snapshot.variant = starPounds.currentVariant
  self.snapshot.enabled = starPounds.isEnabled()
  self.snapshot.unit = starPounds.getOption("weightUnit") or "metric"
end

function overview:update(dt)
  if not (self.tab and menu.isCurrentTab("overview")) then return end

  local starPounds = menu.starPounds
  local enabledChanged = self.snapshot.enabled ~= starPounds.isEnabled()
  local sizeChanged = self.snapshot.sizeIndex ~= starPounds.currentSizeIndex or self.snapshot.variant ~= starPounds.currentVariant or enabledChanged
  local unitChanged = self.snapshot.unit ~= (starPounds.getOption("weightUnit") or "metric")

  if sizeChanged or unitChanged then
    if enabledChanged then
      self.statsDirty = true
      self.statsVersion = (self.statsVersion or 1) + 1
    elseif self.snapshot.sizeIndex ~= starPounds.currentSizeIndex then
      self.scalingDirty = true
    end
    self:refresh(false, false)
    self.refreshTimer = 0.25
    if sizeChanged then
      self.portraitTimer = 0
    end
    return
  end

  self.refreshTimer = math.max(self.refreshTimer - dt, 0)
  if self.refreshTimer == 0 then
    self.refreshTimer = 0.25
    self:updateWeightBar()
    self:updateSummaryCards()
    self:updateSidebar()
    if self.statsDirty then
      self:updateStats(false)
      self.statsDirty = false
      self.scalingDirty = false
    elseif self.scalingDirty then
      self:updateScalingStats()
      self.scalingDirty = false
    end
  end

  self.portraitTimer = math.max(self.portraitTimer - dt, 0)
  if self.portraitTimer == 0 then
    self.portraitTimer = 1
    self:drawPortrait()
  end
end

menu.tabs.overview = overview
