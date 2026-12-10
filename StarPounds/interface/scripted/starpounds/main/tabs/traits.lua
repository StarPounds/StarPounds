-- Traits tab.
local traitsTab = {}

local traitColours = {
  species = "",
  positive = "^green;",
  neutral = "^lightgray;",
  negative = "^red;",
  unique = "^yellow;"
}

function traitsTab:loadConfig()
  self.config = root.assetJson("/scripts/starpounds/modules/traits.config")
end

function traitsTab:init()
  local starPounds = menu.starPounds

  self.tab = tabField:newTab(tabField.data.traitTab)
  self.tab.pretty = "Traits"
  self.tab.description = "This menu allows you to modify traits!\n\nTraits can affect stats, unlocked skills, and more! \n\nYou begin with limited ^#ccbbff;Trait Points^reset;, but can earn more through progression or selecting negative traits.\nChoose wisely!"
  self.tab.tabWidget.toolTip = "Traits"
  self.tab.module = self

  if starPounds.getSpeciesData().robotic then
    availableTraitIcon:setFile("traitAvailable_robotic.png")
    activeTraitIcon:setFile("traitActive_robotic.png")
    traitPointsImage:setImage("traitAvailable_robotic.png", "traitAvailable_robotic.png", "traitAvailable_robotic.png")
  end

  self:bindControls()
  speciesTrait:addChild(self:buildSpeciesTraitItem())
  self:resetCache()
  self:updateLists()
  self:updateInfo()
end

function traitsTab:bindControls()
  function traitSelect:onClick()
    traitsTab:applyChanges()
  end

  function traitReset:onClick()
    if not traitsTab:hasEdits() then
      widget.playSound("/sfx/interface/clickon_error.ogg")
      return
    end
    traitsTab:resetCache()
    traitsTab:updateLists()
    traitsTab:updateInfo()
  end

  function traitSort_positive:onClick() traitsTab:updateAvailable() end
  function traitSort_neutral:onClick() traitsTab:updateAvailable() end
  function traitSort_negative:onClick() traitsTab:updateAvailable() end
  function traitSort_unique:onClick() traitsTab:updateAvailable() end
end

function traitsTab:resetCache()
  local starPounds = menu.starPounds
  self.available = {}
  for _, trait in ipairs(self.config.selectableTraits) do
    self.available[trait] = true
  end

  self.active = {}
  self.tags = {}
  self.points = math.floor(starPounds.getStat("traitPoints"))

  for trait in pairs(starPounds.moduleFunc("traits", "get")) do
    self:applyToggleToCache(trait, false)
  end
end

function traitsTab:applyToggleToCache(trait, active)
  local traitConfig = self.config.traits[trait]
  if not traitConfig then return end

  self.available[trait] = active and true or nil
  self.active[trait] = (not active) and true or nil

  local points = traitConfig.points or 0
  if active then points = -points end
  self.points = self.points + points

  for _, tag in ipairs(traitConfig.tags or {}) do
    self.tags[tag] = (not active) and true or nil
  end
end

function traitsTab:toggleTrait(trait, active)
  self:applyToggleToCache(trait, active)
  self:updateLists()
  self:updateInfo()
end

function traitsTab:applyChanges()
  local starPounds = menu.starPounds
  local cost = self:experienceCost()
  local hasExperience = starPounds.level >= cost
  local hasGrace = starPounds.moduleFunc("effects", "get", "gracePeriod")
  local canSelect = hasExperience and (menu.enableUpgrades or hasGrace) and (menu.isAdmin or self.points >= 0) and self:hasEdits()

  if not canSelect then
    widget.playSound("/sfx/interface/clickon_error.ogg")
    return
  end

  for trait in pairs(starPounds.moduleFunc("traits", "get")) do
    if not self.active[trait] then
      starPounds.moduleFunc("traits", "remove", trait)
    end
  end

  for trait in pairs(self.active) do
    if not starPounds.moduleFunc("traits", "has", trait) then
      starPounds.moduleFunc("traits", "add", trait, true)
    end
  end

  starPounds.moduleFunc("experience", "removeLevel", cost)

  self:updateLists()
  self:updateInfo()
  if menu.tabs.skills then
    menu.tabs.skills:checkSkills()
  end
  widget.playSound("/sfx/interface/crafting_medical.ogg")
end

function traitsTab:hasEdits()
  local starPounds = menu.starPounds
  for trait in pairs(self.active) do
    if not starPounds.moduleFunc("traits", "has", trait) then return true end
  end
  for trait in pairs(self.available) do
    if starPounds.moduleFunc("traits", "has", trait) then return true end
  end
  return false
end

function traitsTab:experienceCost()
  if menu.isAdmin then return 0 end
  local starPounds = menu.starPounds
  local cost = starPounds.getStat("traitExperienceCost")
  for trait in pairs(self.available) do
    if starPounds.moduleFunc("traits", "has", trait) then
      cost = cost + starPounds.moduleFunc("traits", "removeCost", trait)
    end
  end
  return math.floor(cost)
end

function traitsTab:buildTooltipText(traitConfig, traitName, spacer)
  local starPounds = menu.starPounds
  local allSkills = menu.tabs.skills.all
  spacer = spacer or ""

  local statString = menu.helpers.generateStatString(starPounds, traitConfig.stats):gsub("\n", "\n"..spacer)
  local effectString = ""
  local skillString = ""

  if traitConfig.effects then
    for _, effect in ipairs(traitConfig.effects) do
      local effectConfig = starPounds.moduleFunc("effects", "getConfig", effect)
      effectString = string.format("%s\n%s^green;+ %s%s^reset;", effectString, spacer, menu.helpers.effectTypeColour(effectConfig.type), effectConfig.pretty)
    end
  end

  if traitConfig.skills then
    skillString = string.format("\n%s^green;Unlocks skill%s:", spacer, #traitConfig.skills > 1 and "s" or "")
    for _, skillData in ipairs(traitConfig.skills) do
      local skillName, skillLevel = skillData[1], skillData[2]
      local skill = allSkills[skillName]
      local levelString = (skill.levels and skill.levels > 1) and string.format(" (%s)", skillLevel) or ""
      local colour = skill.colour and string.format("^#%s;", skill.colour) or "^lightgray;"
      local prefix = "^green;+"
      -- Grey out skills already unlocked.
      if traitName then
        local hasTrait = starPounds.moduleFunc("traits", "has", traitName)
        if hasTrait and not starPounds.moduleFunc("traits", "unlockedSkills", traitName)[skillName] then
          prefix = "^darkgray;+"
          colour = "^darkgray;"
        elseif (not hasTrait) and starPounds.moduleFunc("skills", "has", skillName, skillLevel) then
          prefix = "^darkgray;+"
          colour = "^darkgray;"
        end
      end

      skillString = string.format("%s\n%s%s %s%s^gray;%s", skillString, spacer, prefix, colour, skill.pretty, levelString)
    end
  end

  return statString..effectString..skillString
end

function traitsTab:buildTraitItem(trait, active)
  local starPounds = menu.starPounds
  local panel = active and "active" or "available"
  local traitConfig = self.config.traits[trait]
  local points = (traitConfig.points or 0) * (active and -1 or 1)
  local pointColour = points > 0 and (traitColours.positive.."+") or (points < 0 and traitColours.negative or "")

  local buttonToolTip = self:buildTooltipText(traitConfig, trait)
  local hasTrait = starPounds.moduleFunc("traits", "has", trait)
  local pending = (active and not hasTrait) or ((not active) and hasTrait)

  if hasTrait then
    local cost = starPounds.moduleFunc("traits", "removeCost", trait)
    if cost > 0 then
      buttonToolTip = string.format("%s\n\n^gray;This trait unlocked skills.\nRemoving it costs ^#b8eb00;%s XP^gray;, \nbut the skills are kept.", buttonToolTip, cost)
    end
  end

  local image = string.format("trait%s%s.png", active and "Remove" or "Add", pending and "Pending" or "")
  local buttonWidget = {
    id = string.format("%sTraitButton_%s", trait, panel),
    type = "iconButton", position = {105, 3}, toolTip = buttonToolTip,
    image = image, hoverImage = image,
    pressImage = image.."?border=2;00000000;00000000?crop=2;3;13;15"
  }

  return {
    id = string.format("%sTrait_%s", trait, panel),
    type = "panel", style = "concave", expandMode = {1, 0}, children = {
      {type = "layout", mode = "manual", size = {118, 18}, children = {
        {type = "image", position = {1, 1}, noAutoCrop = true, file = string.format("icons/traits/%s.png", trait)},
        {type = "label", position = {20, 5}, size = {98, 8}, fontSize = 7, align = "left", text = (traitColours[traitConfig.type] or "")..traitConfig.pretty},
        buttonWidget,
        {type = "label", position = {96, 5}, size = {8, 8}, fontSize = 7, align = "right", text = pointColour..points}
      }}
    }
  }
end

function traitsTab:buildSpeciesTraitItem()
  local starPounds = menu.starPounds
  local speciesTraits = starPounds.moduleFunc("traits", "getSpeciesTraitList")
  local buttonTooltip = ""
  local spacerString = "^#00000000;-^reset; "

  for i, traitName in ipairs(starPounds.moduleFunc("traits", "speciesTraits")) do
    local spTraitConfig = speciesTraits[traitName]
    if spTraitConfig then
      local tooltipContent = self:buildTooltipText(spTraitConfig, nil, spacerString)
      buttonTooltip = string.format("%s^reset;%s^gray;- %s^reset;%s", buttonTooltip, (i > 1) and "\n" or "", spTraitConfig.pretty, tooltipContent)
    end
  end

  local traitImage = starPounds.getSpeciesData().robotic and "traitActive_robotic.png" or "traitActive.png"
  return {
    type = "panel", style = "concave", expandMode = {1, 0}, children = {
      {type = "layout", mode = "manual", size = {118, 18}, children = {
        {type = "image", position = {1, 1}, noAutoCrop = true, file = traitImage},
        {type = "label", position = {20, 5}, size = {98, 8}, fontSize = 7, align = "left", text = traitColours.species..starPounds.getSpeciesData().pretty},
        {type = "iconButton", position = {105, 3}, toolTip = buttonTooltip, image = "info.png", hoverImage = "info.png", pressImage = "info.png"}
      }}
    }
  }
end

function traitsTab:updateAvailable()
  if not self.tab then return end
  availableTraits:clearChildren()

  local sortBy = {}
  if traitSort_positive.checked then table.insert(sortBy, "positive") end
  if traitSort_neutral.checked then table.insert(sortBy, "neutral") end
  if traitSort_negative.checked then table.insert(sortBy, "negative") end
  if traitSort_unique.checked then table.insert(sortBy, "unique") end

  for _, trait in ipairs(self.config.selectableTraits) do
    local hasTag = false
    for _, tag in ipairs(self.config.traits[trait].tags or {}) do
      if self.tags[tag] then
        hasTag = true
        break
      end
    end

    if self.available[trait] and not hasTag then
      local traitConfig = sb.jsonMerge(self.config.traits.default, self.config.traits[trait])
      if #sortBy == 0 or contains(sortBy, traitConfig.type or "") then
        availableTraits:addChild(self:buildTraitItem(trait, false))
        _ENV[trait.."TraitButton_available"].onClick = function()
          self:toggleTrait(trait, false)
        end
      end
    end
  end
end

function traitsTab:updateActive()
  if not self.tab then return end
  activeTraits:clearChildren()

  for _, trait in ipairs(self.config.selectableTraits) do
    if self.active[trait] then
      activeTraits:addChild(self:buildTraitItem(trait, true))
      _ENV[trait.."TraitButton_active"].onClick = function()
        self:toggleTrait(trait, true)
      end
    end
  end
end

function traitsTab:updateLists()
  self:updateAvailable()
  self:updateActive()
end

function traitsTab:updateInfo()
  if not self.tab then return end
  local starPounds = menu.starPounds

  local pointColour = self.points > 0 and traitColours.positive or (self.points < 0 and traitColours.negative or "")
  traitPointsLabel:setText(string.format("%s%s", pointColour, self.points))

  local edited = self:hasEdits()
  local cost = self:experienceCost()
  local hasExperience = starPounds.level >= cost
  local hasPoints = menu.isAdmin or self.points >= 0
  local hasGrace = starPounds.moduleFunc("effects", "get", "gracePeriod")
  local canSelect = (menu.enableUpgrades or hasGrace) and hasPoints and hasExperience and edited

  menu.helpers.setButtonImage(traitSelect, string.format("traitSelect%s.png", canSelect and "" or "Disabled"), "?border=1;00000000;00000000?crop=1;2;23;18")
  menu.helpers.setButtonImage(traitReset, string.format("traitReset%s.png", edited and "" or "Disabled"), "?border=1;00000000;00000000?crop=1;2;17;18")

  local expColour = edited and (hasExperience and "^green;" or "^red;") or "^darkgray;"
  traitExperienceLabel:setText(string.format("%s%s XP", expColour, edited and cost or "-"))

  local lines = {string.format("%sModification %s^reset;", canSelect and "^green;" or "^red;", canSelect and "enabled" or "disabled")}
  if canSelect then
    if not menu.enableUpgrades and hasGrace then
      local objectName = root.itemConfig("starpoundsinfusiontable").config.shortdescription
      lines[#lines + 1] = "^yellow;Beginner's Grace"
      lines[#lines + 1] = "^gray;Does not require ^#b8eb00;XP"
      lines[#lines + 1] = string.format("^gray;Does not require %s %s^gray;", menu.helpers.articleFor(objectName), objectName)
    else
      lines[#lines + 1] = string.format("^gray;Requires ^#b8eb00;%s XP^gray;", cost)
    end
  elseif not edited then
    lines[#lines + 1] = "^gray;No traits modified."
  else
    if not (menu.enableUpgrades or hasGrace) then
      local objectName = root.itemConfig("starpoundsinfusiontable").config.shortdescription
      lines[#lines + 1] = string.format("^gray;Requires %s %s^reset;", menu.helpers.articleFor(objectName), objectName)
    end
    if not hasPoints then
      local missingPoints = -self.points
      lines[#lines + 1] = string.format("^gray;Requires ^#ccbbff;%s Trait Point%s^gray;", missingPoints, missingPoints > 1 and "s" or "")
    end
    if not hasExperience then
      lines[#lines + 1] = string.format("^gray;Requires ^#b8eb00;%s XP^gray;", cost)
    end
  end

  traitSelect.toolTip = table.concat(lines, "\n")
end

function traitsTab:onAdminChanged()
  self:updateInfo()
end

function traitsTab:onLevelChanged()
  self:updateInfo()
end

menu.tabs.traits = traitsTab
