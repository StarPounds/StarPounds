-- Skill tree tabs.
local skillsTab = {}

local ancientText = {
  a="", b="", c="", d="", e="", f="", g="", h="", i="",
  j="", k="", l="", m="", n="", o="", p="", q="", r="",
  s="", t="", u="", v="", w="", x="", y="", z=""
}

local gridOffset = {240, 160}
local iconOffset = {-24, -24}

local function adjustLinePosition(pos)
  return vec2.add(vec2.add({0, 320}, {24, -20}), vec2.mul(pos, {1, -1}))
end

function skillsTab:loadConfig()
  self.all = root.assetJson("/scripts/starpounds/modules/skills.config:skills")
  local allTabs = root.assetJson("/scripts/starpounds/modules/skills.config:tabs")

  self.tabNames = {}
  self.tabOrder = {}
  self.tabThemes = {}
  self.themeLines = {}

  for i, tab in ipairs(allTabs) do
    self.tabNames[tab.id] = tab.pretty
    self.tabOrder[tab.id] = i
    self.tabThemes[tab.id] = tab.theme or menu.defaultTheme
    local themeName = self.tabThemes[tab.id]
    if not self.themeLines[themeName] then
      self.themeLines[themeName] = root.assetJson(metagui.path(string.format("theme/%s/lines.config", themeName)))
    end
  end

  if metagui.inputData.tabs then
    local filteredTabs = jarray()
    self.filtered = {}
    for _, tab in ipairs(allTabs) do
      if contains(metagui.inputData.tabs, tab.id) then
        table.insert(filteredTabs, tab)
      end
    end
    for skillName, skill in pairs(self.all) do
      if contains(metagui.inputData.tabs, skill.tab) then
        self.filtered[skillName] = skill
      end
    end
    self.tabs = filteredTabs
  else
    self.tabs = allTabs
    self.filtered = self.all
  end
end

function skillsTab:init()
  self.firstTab = nil
  self.selected = nil
  self.statInfoClicks = 0

  for _, tab in ipairs(self.tabs) do
    tab.title = " "
    tab.icon = string.format("icons/tabs/skills_%s.png", tab.id)
    tab.contents = copy(tabField.data.tabTemplate)
    tab.contents[1].children[1].id = tab.id.."_skillTree"
    tab.contents[1].children[1].children[2].file = string.format("theme/%s/body.png", self.tabThemes[tab.id])
    tab.contents[1].children[1].children[3].id = tab.id.."_skillCanvas"
    tab.contents[1].children[1].children[4].id = tab.id.."_skillWidgets"

    local newTab = tabField:newTab(tab)
    newTab.pretty = tab.pretty
    newTab.description = tab.description
    newTab.offset = tab.offset
    newTab.skillTree = true
    newTab.module = self
    newTab.tabWidget.toolTip = tab.pretty

    if not self.firstTab then
      self.firstTab = newTab
    end
  end

  self.canvases = {}
  for _, tab in ipairs(self.tabs) do
    self.canvases[tab.id] = widget.bindCanvas(_ENV[tab.id.."_skillCanvas"].backingWidget)
  end

  for skillName, skill in pairs(self.filtered) do
    if not skill.internal then
      skill.position = vec2.add(vec2.add(vec2.mul(skill.position, 24), gridOffset), iconOffset)
      skill.name = skillName
      skill.levels = skill.levels or 1
    end
  end

  for _, skill in pairs(self.filtered) do
    if not skill.internal then
      self:drawConnections(skill)
      _ENV[skill.tab.."_skillWidgets"]:addChild(self:buildSkillWidget(skill))
      _ENV[skill.name.."Skill"].onClick = function() self:selectSkill(skill) end
      _ENV[skill.name.."Skill_locked"].onClick = function() widget.playSound("/sfx/interface/clickon_error.ogg") end
    end
  end

  self:bindUnlockButtons()
end

function skillsTab:drawConnections(skill)
  if not skill.connect then return end
  local themeLines = self.themeLines[self.tabThemes[skill.tab]]
  local lineOuter = themeLines.default[1]
  local lineInner = themeLines.default[2]
  local lineColourByIndex = false

  if skill.connect[2] then
    if type(skill.connect[2]) == "string" then
      local lineColours = themeLines[skill.connect[2]]
      if lineColours then
        lineOuter = lineColours[1]
        lineInner = lineColours[2]
      end
    else
      lineColourByIndex = true
    end
  end

  local canvas = self.canvases[skill.tab]
  local fromPos = adjustLinePosition(skill.position)
  for i, connectedSkillName in pairs(skill.connect[1]) do
    if lineColourByIndex then
      local lineColours = themeLines[skill.connect[2][i]]
      lineOuter = lineColours[1]
      lineInner = lineColours[2]
    end
    local toPos = adjustLinePosition(self.all[connectedSkillName].position)
    canvas:drawLine(fromPos, toPos, lineOuter, 5)
    canvas:drawLine(fromPos, toPos, lineInner, 3)
  end
end

function skillsTab:formatSkillLevel(skillName)
  local starPounds = menu.starPounds
  local skill = self.all[skillName]
  local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skillName)
  local currentLevel = starPounds.moduleFunc("skills", "level", skillName)
  local displayLevel = tostring(unlockedLevel)
  if currentLevel < unlockedLevel then
    displayLevel = string.format("^#ffaaaa;%s^reset;", currentLevel)
  end
  return string.format("%s/%s", displayLevel, skill.levels)
end

function skillsTab:buildSkillWidget(skill)
  local starPounds = menu.starPounds
  local theme = self.tabThemes[skill.tab]
  local toolTip = string.format("%s%s", menu.helpers.stripColourCodes(skill.pretty), skill.shortDescription and ("\n^gray;"..skill.shortDescription) or "")
  local skillIconPath = string.format("icons/skills/%s.png", skill.icon or skill.name)

  local skillWidget = {
    type = "layout", position = skill.position, size = {48, 48}, mode = "manual", children = {
      {id = skill.name.."Skill_back", type = "image", noAutoCrop = true, position = {12, 8}, file = string.format("theme/%s/back.png?multiply=%s", theme, skill.colour)},
      {id = skill.name.."Skill", toolTip = toolTip, position = {14, 10}, type = "iconButton", size = {20, 20}, image = skillIconPath, hoverImage = skillIconPath, pressImage = skillIconPath.."?border=2;00000000;00000000?crop=2;2;18;20"},
      {id = skill.name.."Skill_locked", toolTip = toolTip, visible = false, type = "iconButton", position = {12, 8}, image = string.format("theme/%s/locked.png", theme), hoverImage = string.format("theme/%s/locked.png", theme), pressImage = string.format("theme/%s/locked.png", theme)},
      {id = skill.name.."Skill_check", visible = false, type = "image", noAutoCrop = true, position = {28, 20}, file = string.format("theme/%s/check.png", theme)}
    }
  }

  if skill.levels > 1 then
    table.insert(skillWidget.children, {id = skill.name.."Skill_backLevel", type = "image", position = {14, 29}, file = string.format("theme/%s/backLevel.png", theme)})
    table.insert(skillWidget.children, {id = skill.name.."Skill_backLevelText", type = "label", position = {14, 32}, size = {20, 10}, fontSize = 5, align = "center", text = self:formatSkillLevel(skill.name)})
  end

  if skill.hidden then
    local hiddenIconPath = string.format("theme/%s/icons/%s.png", theme, skill.hiddenIcon)
    skillWidget.children[2] = {id = skill.name.."Skill", position = {16, 12}, type = "iconButton", image = hiddenIconPath, hoverImage = hiddenIconPath, pressImage = hiddenIconPath.."?border=2;00000000;00000000?crop=2;2;18;20"}
    skillWidget.children[4].file = string.format("theme/%s/check.png?multiply=00000000", theme)
  elseif menu.isAdmin and starPounds.hasOption("showDebug") then
    local debugSuffix = string.format("\n\n^#665599;Skill Id: ^gray;%s\n^#665599;Total Cost: ^gray;%s XP", skill.name, starPounds.moduleFunc("skills", "upgradeCost", skill.name, 0, skill.levels))
    skillWidget.children[2].toolTip = skillWidget.children[2].toolTip..debugSuffix
    skillWidget.children[4].toolTip = skillWidget.children[2].toolTip
  end

  return skillWidget
end

function skillsTab:getDefaultObjectName(tabId)
  for _, tabData in ipairs(self.tabs) do
    if tabId == tabData.id and tabData.defaultObject then
      local objectConfig = root.itemConfig(tabData.defaultObject)
      if objectConfig and objectConfig.config then
        return objectConfig.config.shortdescription
      end
      break
    end
  end
  return nil
end

function skillsTab:meetsRequirements(skill)
  if not skill.requirements then return true end
  local starPounds = menu.starPounds
  for requiredSkill, requiredLevel in pairs(skill.requirements) do
    if (starPounds.moduleFunc("skills", "unlockedLevel", requiredSkill) or 0) < requiredLevel then
      return false
    end
  end
  return true
end

function skillsTab:getRequirementsTooltip(skill)
  local starPounds = menu.starPounds
  local requirements = "Requires"
  local hasRequirements = true

  if not menu.enableUpgrades then
    local objectName = self:getDefaultObjectName(skill.tab)
    if objectName then
      requirements = string.format("%s\n^gray;Object: %s^reset;", requirements, objectName)
    end
  end

  for requiredSkill, requiredLevel in pairs(skill.requirements) do
    local reqSkillConfig = self.all[requiredSkill]
    local unlocked = starPounds.moduleFunc("skills", "unlockedLevel", requiredSkill)
    local hasRequirement = unlocked >= requiredLevel
    local name = menu.helpers.stripColourCodes(reqSkillConfig.pretty)
    local requirementTab = ""

    if reqSkillConfig.tab ~= skill.tab and not hasRequirement then
      requirementTab = " ^darkgray;- "..self.tabNames[reqSkillConfig.tab].."^reset;"
    end

    if unlocked == 0 then
      for subSkill, subLevel in pairs(reqSkillConfig.requirements or {}) do
        if starPounds.moduleFunc("skills", "unlockedLevel", subSkill) < subLevel then
          name = menu.helpers.toAncientText(name)
          break
        end
      end
    end

    hasRequirements = hasRequirements and hasRequirement
    local levelSuffix = (reqSkillConfig.levels or 1) > 1 and (": "..requiredLevel) or ""
    requirements = string.format("%s\n^%s;%s%s%s", requirements, hasRequirement and "green" or "red", name, levelSuffix, requirementTab)
  end

  return requirements, hasRequirements
end

function skillsTab:getSkillItems(skill)
  local starPounds = menu.starPounds
  local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skill.name)
  local nextLevel = math.min(unlockedLevel + 1, skill.levels)
  local skillItems = jarray()

  for _, requiredItems in ipairs(skill.upgradeItems or jarray()) do
    if nextLevel >= requiredItems[1] then
      skillItems = requiredItems[2]
    else
      break
    end
  end
  return skillItems
end

function skillsTab:hasSkillItems(skill)
  for _, item in ipairs(self:getSkillItems(skill)) do
    local itemCount = root.itemType(item[1]) == "currency" and player.currency(item[1]) or player.hasCountOfItem(item[1])
    if itemCount < item[2] then
      return false
    end
  end
  return true
end

function skillsTab:setSkillHighlight(skill, highlighted)
  local back = _ENV[skill.name.."Skill_back"]
  local button = _ENV[skill.name.."Skill"]
  local theme = self.tabThemes[skill.tab]

  if highlighted then
    local iconPath = string.format("icons/skills/%s.png?border=1;ffffffaa;00000000", skill.icon or skill.name)
    back:setFile(string.format("theme/%s/back.png?multiply=%s?brightness=50?saturation=-15", theme, skill.colour))
    back:queueRedraw()
    button:setImage(iconPath, iconPath, iconPath.."?border=2;00000000;00000000?crop=2;2;20;22")
  else
    local iconPath = skill.hidden
      and string.format("theme/%s/icons/%s.png", theme, skill.hiddenIcon)
      or string.format("icons/skills/%s.png", skill.icon or skill.name)
    back:setFile(string.format("theme/%s/back.png?multiply=%s", theme, skill.colour))
    back:queueRedraw()
    button:setImage(iconPath, iconPath, iconPath.."?border=2;00000000;00000000?crop=2;2;18;20")
  end
end

function skillsTab:updateStatInfoPanel(skill, currentLevel)
  if skill.type ~= "addStat" and skill.type ~= "subtractStat" then return end
  local starPounds = menu.starPounds

  infoPanel:setVisible(true)
  local stat = starPounds.moduleFunc("stats", "getRaw", skill.stat)
  local baseAmount = stat.base
  local textColour = stat.colour or skill.colour
  local unitSuffix = stat.flat and "" or "%"
  local scale = stat.flat and 1 or 100

  local next = skill.amount * (skill.type == "addStat" and 1 or -1)
  local bonus = starPounds.moduleFunc("stats", "skillBonus", skill.stat)
  local totalAmount = (bonus ~= 0 and (stat.invertDescriptor and (bonus * -1) or bonus) or 0) + baseAmount

  local nextIncrease
  local totalIncrease
  if stat.normalizeBase then
    local base = baseAmount > 0 and baseAmount or 1
    nextIncrease = menu.helpers.round(scale * next/base, 2)
    totalIncrease = menu.helpers.round(scale * totalAmount/base, 2)
  else
    nextIncrease = menu.helpers.round(scale * next, 2)
    totalIncrease = menu.helpers.round(scale * totalAmount, 2)
  end

  local nextAmount = stat.invertDescriptor and (nextIncrease * -1) or nextIncrease
  local nextString = currentLevel == skill.levels and "" or (string.format("%s%s%s", nextAmount > 0 and "+" or "", menu.helpers.trimNumber(nextAmount, 2), unitSuffix))
  local amount = stat.normalizeBase and (totalIncrease ~= 0 and (stat.invertDescriptor and (totalIncrease * -1) or totalIncrease) or 0) or totalIncrease
  local amountString = menu.helpers.trimNumber(amount, 2)..unitSuffix

  local prettyName = stat.pretty:gsub("(%a)([%w_']*)", function(first, rest)
    return first:upper()..rest:lower()
  end)
  menu.helpers.setLabelText(infoCurrent, string.format("^#%s;%s^reset; \n^clear;%s^reset; %s ^gray;%s", textColour, prettyName, nextString, amountString, nextString))

  statInfo.toolTip = stat.description
  if stat.scaling then
    local scalingSizeName = starPounds.moduleFunc("size", "sizes")[starPounds.moduleFunc("size", "scalingSize")].size:gsub("^%l", string.upper)
    statInfo.toolTip = statInfo.toolTip.."\n^gray,set;This stat scales until ^#00ebce;"..scalingSizeName.."^reset;."
  end
end

function skillsTab:updateUnlockControls(skill, unlockedLevel, currentLevel, skillItems, hasItems)
  local starPounds = menu.starPounds

  local experienceCost = menu.isAdmin and 0 or starPounds.moduleFunc("skills", "upgradeCost", skill.name, unlockedLevel, unlockedLevel + 1)
  local canDecrease = currentLevel > 0
  local canIncrease = currentLevel < unlockedLevel
  local useToggle = skill.levels == 1
  local skillMaxed = unlockedLevel == skill.levels
  local canUpgrade = (menu.isAdmin or (starPounds.level >= experienceCost and hasItems)) and not skillMaxed

  menu.helpers.setLabelText(unlockText, useToggle and (currentLevel > 0 and "On" or "Off") or string.format("%s/%s", currentLevel, unlockedLevel))
  menu.helpers.setLabelText(unlockExperience, string.format("^%s;%s XP", skillMaxed and "darkgray" or ((menu.enableUpgrades and canUpgrade) and "green" or "red"), (skillMaxed or not menu.enableUpgrades) and "-" or math.floor(experienceCost)))

  unlockToggle:setVisible(useToggle)
  unlockIncrease:setVisible(not useToggle)
  unlockDecrease:setVisible(not useToggle)

  unlockButton.toolTip = nil
  if not (menu.enableUpgrades and canUpgrade) then
    unlockButton.toolTip = "^red;Upgrading disabled"
  end

  if skillMaxed then
    unlockButton.toolTip = (unlockButton.toolTip.."\n^gray;Skill fully upgraded!"):gsub("red", "green")
  elseif skill.tab and not menu.enableUpgrades then
    local objectName = self:getDefaultObjectName(skill.tab)
    if objectName then
      unlockButton.toolTip = string.format("%s\n^gray;Requires %s %s^reset;", unlockButton.toolTip, menu.helpers.articleFor(objectName), objectName)
    end
  elseif not canUpgrade then
    unlockButton.toolTip = unlockButton.toolTip.."\n^gray;Requires"
    if starPounds.level < experienceCost then
      unlockButton.toolTip = string.format("%s ^#b8eb00;%s XP^reset;", unlockButton.toolTip, math.floor(experienceCost))
    end
    if not hasItems then
      for _, item in ipairs(skillItems) do
        local itemCount = root.itemType(item[1]) == "currency" and player.currency(item[1]) or player.hasCountOfItem(item[1])
        local itemName = root.itemConfig(item[1]).config.shortdescription
        unlockButton.toolTip = unlockButton.toolTip..string.format("\n^gray;%s ^%s;%s/%s", itemName, itemCount >= item[2] and "green" or "red", itemCount, item[2])
      end
    end
  end

  local toggleImage = string.format("unlockToggle.png:%s.%s", (canIncrease or not skillMaxed) and "off" or "on", skillMaxed and "enabled" or "disabled")
  menu.helpers.setButtonImage(unlockToggle, toggleImage, "?border=1;00000000;00000000?crop=1;2;13;27")
  menu.helpers.setButtonImage(unlockButton, string.format("unlock%s.png", menu.enableUpgrades and (canUpgrade and "" or "Disabled") or "Locked"), "?border=1;00000000;00000000?crop=1;2;25;27")
  menu.helpers.setButtonImage(unlockIncrease, string.format("unlockIncrease%s.png", canIncrease and "" or "Disabled"), "?border=1;00000000;00000000?crop=1;2;13;15")
  menu.helpers.setButtonImage(unlockDecrease, string.format("unlockDecrease%s.png", canDecrease and "" or "Disabled"), "?border=1;00000000;00000000?crop=1;2;13;15")
end

function skillsTab:selectSkill(skill)
  unlockPanel:setVisible(true)
  infoPanel:setVisible(false)
  if effectsStatsPanel then effectsStatsPanel:setVisible(false) end
  descriptionWidget:clearChildren()

  if self.selected and (not skill or self.selected.name ~= skill.name) then
    self:setSkillHighlight(self.selected, false)
  end

  if skill then
    local starPounds = menu.starPounds
    self:setSkillHighlight(skill, true)

    descriptionTitle:setText("^shadow;"..skill.pretty)
    descriptionIcon:setFile(string.format("icons/skills/%s.png", skill.icon or skill.name))
    descriptionIcon:queueRedraw()

    local activationSize = starPounds.moduleFunc("size", "sizes")[starPounds.moduleFunc("size", "activationSize")].size:gsub("^%l", string.upper)
    descriptionText:setText(skill.description:gsub("<activationSize>", activationSize))

    local currentLevel = starPounds.moduleFunc("skills", "level", skill.name)
    local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skill.name)
    local skillItems = self:getSkillItems(skill)
    local hasItems = self:hasSkillItems(skill)

    local slotCount = math.min(#skillItems, 5)
    unlockItems.columns = slotCount
    unlockItems:setNumSlots(slotCount)
    for i, item in ipairs(skillItems) do
      unlockItems.children[i].hideRarity = true
      if i <= slotCount then
        unlockItems:setItem(i, {name = item[1], count = item[2], parameters = {}})
      end
    end
    itemPanel:setVisible(slotCount > 0)

    self:updateStatInfoPanel(skill, currentLevel)
    self:updateUnlockControls(skill, unlockedLevel, currentLevel, skillItems, hasItems)

    if skill.widget and (skill.forceWidget or unlockedLevel > 0) then
      require(string.format("/interface/scripted/starpounds/main/descriptionWidgets/%s.lua", skill.widget.id))
      descriptionFunctions[skill.widget.id](descriptionWidget:addChild(copy(skill.widget)))
    end
  end

  self.selected = skill
end

function skillsTab:updateSelectedSkill()
  local skill = self.selected
  if not skill then return end
  local starPounds = menu.starPounds
  local currentLevel = starPounds.moduleFunc("skills", "level", skill.name)
  local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skill.name)
  self:updateStatInfoPanel(skill, currentLevel)
  self:updateUnlockControls(skill, unlockedLevel, currentLevel, self:getSkillItems(skill), self:hasSkillItems(skill))
end

function skillsTab:clearSelection()
  if self.selected then
    self:setSkillHighlight(self.selected, false)
    self.selected = nil
  end
  descriptionWidget:clearChildren()
end

function skillsTab:checkSkills()
  local starPounds = menu.starPounds
  for _, skill in pairs(self.filtered) do
    if not skill.internal then
      local lockedWidget = _ENV[skill.name.."Skill_locked"]
      local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skill.name)
      local isLocked = false

      if skill.levels > 1 then
        menu.helpers.setLabelText(_ENV[skill.name.."Skill_backLevelText"], self:formatSkillLevel(skill.name))
      end

      if skill.requirements then
        local requirements, hasRequirements = self:getRequirementsTooltip(skill)
        if self.selected and self.selected.name == skill.name then
          if not (hasRequirements or menu.isAdmin or starPounds.moduleFunc("skills", "has", skill.name)) then
            menu.resetInfoPanel()
          end
        end
        isLocked = not ((menu.enableUpgrades and hasRequirements) or menu.isAdmin or unlockedLevel > 0)
        lockedWidget.toolTip = requirements
      end

      lockedWidget:setVisible(isLocked)
      _ENV[skill.name.."Skill_check"]:setVisible(unlockedLevel == skill.levels)
    end
  end
end

function skillsTab:unlockAll()
  local starPounds = menu.starPounds
  for skillName, skill in pairs(self.all) do
    if not (skill.internal or skill.hidden) then
      starPounds.moduleFunc("skills", "forceUnlock", skillName, skill.levels or 1)
    end
  end
  self:checkSkills()
  if self.selected then
    self:selectSkill(self.selected)
  end
end

function skillsTab:bindUnlockButtons()
  function unlockButton:onClick()
    local skill = skillsTab.selected
    if not skill then return end
    local starPounds = menu.starPounds
    local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skill.name)
    local experienceCost = starPounds.moduleFunc("skills", "upgradeCost", skill.name, unlockedLevel, unlockedLevel + 1)
    local canUpgrade = menu.isAdmin or (skillsTab:hasSkillItems(skill) and starPounds.level >= experienceCost)

    if unlockedLevel == skill.levels or not canUpgrade or not menu.enableUpgrades then
      skillsTab:updateSelectedSkill()
      widget.playSound("/sfx/interface/clickon_error.ogg")
      return
    end

    if not menu.isAdmin then
      for _, item in ipairs(skillsTab:getSkillItems(skill)) do
        if root.itemType(item[1]) == "currency" then
          player.consumeCurrency(item[1], item[2])
        else
          player.consumeItem({name = item[1], count = item[2]})
        end
      end
    end

    starPounds.moduleFunc("skills", "upgrade", skill.name)
    starPounds.moduleFunc("experience", "removeLevel", menu.isAdmin and 0 or experienceCost)

    if skill.levels > 1 then
      menu.helpers.setLabelText(_ENV[skill.name.."Skill_backLevelText"], skillsTab:formatSkillLevel(skill.name))
    end

    skillsTab:checkSkills()
    skillsTab:selectSkill(skill)
    if menu.tabs.traits then
      menu.tabs.traits:updateLists()
    end
    widget.playSound("/sfx/interface/crafting_medical.ogg")
  end

  function unlockIncrease:onClick()
    local skill = skillsTab.selected
    if not skill then return end
    local starPounds = menu.starPounds
    local currentLevel = starPounds.moduleFunc("skills", "level", skill.name)
    local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skill.name)
    local targetLevel = metagui.checkShift() and unlockedLevel or util.clamp(currentLevel + 1, 0, unlockedLevel)
    if targetLevel == currentLevel then return end
    starPounds.moduleFunc("skills", "set", skill.name, targetLevel)
    skillsTab:updateSelectedSkill()
    menu.helpers.setLabelText(_ENV[skill.name.."Skill_backLevelText"], skillsTab:formatSkillLevel(skill.name))
  end

  function unlockDecrease:onClick()
    local skill = skillsTab.selected
    if not skill then return end
    local starPounds = menu.starPounds
    local currentLevel = starPounds.moduleFunc("skills", "level", skill.name)
    local unlockedLevel = starPounds.moduleFunc("skills", "unlockedLevel", skill.name)
    local targetLevel = metagui.checkShift() and 0 or util.clamp(currentLevel - 1, 0, unlockedLevel)
    if targetLevel == currentLevel then return end
    starPounds.moduleFunc("skills", "set", skill.name, targetLevel)
    skillsTab:updateSelectedSkill()
    menu.helpers.setLabelText(_ENV[skill.name.."Skill_backLevelText"], skillsTab:formatSkillLevel(skill.name))
  end

  function unlockToggle:onClick()
    local skill = skillsTab.selected
    if not skill then return end
    local starPounds = menu.starPounds
    if starPounds.moduleFunc("skills", "unlockedLevel", skill.name) > 0 then
      local currentLevel = starPounds.moduleFunc("skills", "level", skill.name)
      starPounds.moduleFunc("skills", "set", skill.name, currentLevel == 0 and 1 or 0)
      skillsTab:updateSelectedSkill()
    end
  end

  function statInfo:onClick()
    skillsTab.statInfoClicks = skillsTab.statInfoClicks + 1
    if skillsTab.statInfoClicks == 50 then
      player.radioMessage({important = true, unique = false, messageId = "BUT_WHY", text = "You know this isn't an actual button right? It doesn't do anything. It will never do anything. It's just the only easy way to get tooltips to work here."})
    elseif skillsTab.statInfoClicks == 100 then
      player.radioMessage({important = true, unique = false, messageId = "BUT_WHY", text = "Since you've decided to click this 100 times, I'm guessing you're expecting a reward. Have a single pixel."})
      player.giveItem("money")
    elseif skillsTab.statInfoClicks == 250 then
      player.radioMessage({important = true, unique = false, messageId = "BUT_WHY", text = "Fine."})
      player.giveItem("gracecupcake")
      widget.playSound("/sfx/objects/colonydeed_partyhorn.ogg", nil, 0.75)
    end
  end
end

function skillsTab:onEnter(tab)
  _ENV[tab.id.."_skillTree"]:scrollTo(tab.offset)
end

function skillsTab:onLeave()
  self:clearSelection()
end

function skillsTab:onAdminChanged()
  self:checkSkills()
  if self.selected then
    self:selectSkill(self.selected)
  end
end

function skillsTab:onLevelChanged()
  self:checkSkills()
  if self.selected then
    self:selectSkill(self.selected)
  end
end

function skillsTab:getInfoPanel(tab)
  return {
    title = tab.pretty,
    description = tab.description,
    icon = string.format("icons/tabs/skills_%s.png", tab.id)
  }
end

menu.tabs.skills = skillsTab
