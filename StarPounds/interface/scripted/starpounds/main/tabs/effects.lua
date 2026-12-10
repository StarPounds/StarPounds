-- Effects/accessories tab.
local effectsTab = {}

local accessoryGlyphs = {"pendant", "ring", "trinket"}
local typePriority = {negative = -1, neutral = 0, positive = 1, special = 2}

function effectsTab:loadConfig()
  self.subTabs = root.assetJson("/scripts/starpounds/modules/effects.config:tabs")
  self.definitions = root.assetJson("/scripts/starpounds/modules/effects.config:effects")
end

function effectsTab:init()
  self.listTimer = 0.25
  self.glyphTimer = 2
  self.glyphIndex = 1
  self.selectedKey = nil
  self.selectedEffect = nil
  self.accessorySelected = false
  self.codexLevel = 1

  self.tab = tabField:newTab(tabField.data.effectsTab)
  self.tab.pretty = "Effects"
  self.tab.description = "View your active effects, discovered effects, and equip accessories!"
  self.tab.tabWidget.toolTip = "Effects"
  self.tab.module = self

  effectsTabField.bottomBar:setVisible(false)

  self.firstSubTab = nil
  self.currentSubTab = nil
  for _, tab in ipairs(self.subTabs) do
    local tabData = copy(tab)
    tabData.title = " "
    tabData.icon = string.format("icons/tabs/effects_%s.png%s", tab.id, "?border=2;00000000;00000000?crop=0;2;17;20")
    tabData.contents = copy(effectsTabField.data)

    menu.helpers.replaceInData(tabData.contents, "id", "<panel>", "panel_"..tab.id)
    menu.helpers.replaceInData(tabData.contents, "text", "<title>", tab.pretty)
    menu.helpers.replaceInData(tabData.contents, "id", "<accessory>", "accessory_"..tab.id)
    self:configureAccessorySlot(tabData.contents, tab.id)

    local newTab = effectsTabField:newTab(tabData)
    newTab.pretty = tab.pretty
    newTab.description = tab.description
    newTab.iconWidget.noAutoCrop = true
    newTab.tabWidget.toolTip = tab.pretty

    if not self.firstSubTab then
      self.firstSubTab = newTab
      self.currentSubTab = newTab
    end
  end

  if self.firstSubTab then
    self.firstSubTab:select()
  end

  function effectsTabField:onTabChanged(tab)
    effectsTab:clearSelection()
    effectsTab.currentSubTab = tab
    effectsTab.listTimer = 0
    if menu.initialized then
      menu.resetInfoPanel()
    end
  end

  self:bindControls()
  self:setupAccessory()
end

function effectsTab:configureAccessorySlot(contents, subTabId)
  local slotId = "accessory_"..subTabId
  for _, child in ipairs(contents) do
    if type(child) == "table" and child.id == slotId then
      if subTabId == "active" then
        table.insert(child.children, {
          type = "panel", style = "concave", children = {
            {type = "layout", size = {246, 20}, mode = "manual", children = {
              {id = "accessoryBack", type = "image", noAutoCrop = true, position = {0, 0}, file = "accessoryback.png:unselected"},
              {id = "accessoryLabel", type = "label", position = {24, 6}, size = {216, 9}, text = ""},
              {id = "accessoryButton", type = "iconButton", size = {246, 20}},
              {id = "accessory", type = "itemSlot", position = {1, 1}, glyph = "backingimagering.png", autoInteract = true}
            }}
          }
        })
      else
        child.visible = false
      end
    end
  end
end

function effectsTab:bindControls()
  function accessoryButton:onClick()
    effectsTab:selectAccessory()
  end

  function effectLevelUp:onClick()
    local effect = effectsTab.selectedEffect
    if effect and effectsTab.codexLevel < (effect.levels or 1) then
      effectsTab.codexLevel = metagui.checkShift() and effect.levels or (effectsTab.codexLevel + 1)
      effectLevelValue:setText(string.format("%s/%s", effectsTab.codexLevel, effect.levels))
      effectsTab:setEffectStats(effectsTab.selectedKey, effect)
    end
  end

  function effectLevelDown:onClick()
    local effect = effectsTab.selectedEffect
    if effect and effectsTab.codexLevel > 1 then
      effectsTab.codexLevel = metagui.checkShift() and 1 or (effectsTab.codexLevel - 1)
      effectLevelValue:setText(string.format("%s/%s", effectsTab.codexLevel, effect.levels))
      effectsTab:setEffectStats(effectsTab.selectedKey, effect)
    end
  end
end

function effectsTab:setupAccessory()
  local starPounds = menu.starPounds
  if not accessory then return end

  function accessory:acceptsItem(item)
    local accessoryType = menu.helpers.configParameter(item, "accessoryType")
    return accessoryType == "pendant" or accessoryType == "ring" or accessoryType == "trinket"
  end

  function accessory:onItemModified()
    starPounds.moduleFunc("accessories", "set", accessory:item())
    effectsTab:onAccessoryChanged()
  end

  local equipped = starPounds.moduleFunc("accessories", "get")
  local item = equipped and root.createItem(equipped) or nil
  if item and not accessory:acceptsItem(item) then
    starPounds.moduleFunc("accessories", "set", nil)
    player.giveItem(item)
  end

  accessory:setItem(starPounds.moduleFunc("accessories", "get"))
  self:onAccessoryChanged()
end

function effectsTab:onAccessoryChanged()
  if not accessory then return end

  local item = accessory:item()
  local labelText = item and menu.helpers.configParameter(root.createItem(item), "shortdescription", "") or "^lightgray;NO ACCESSORY EQUIPPED"
  accessoryLabel:setText(labelText)
  self:updateAccessoryGlyph()

  if self.accessorySelected then
    if item then
      descriptionTitle:setText(menu.helpers.configParameter(item, "shortdescription"))
      descriptionText:setText(menu.helpers.configParameter(item, "description"))
      descriptionIcon:setFile(menu.helpers.getItemIcon(item, "backingimagering.png"))
      self:setAccessoryStats(item)
      descriptionIcon:queueRedraw()
    else
      menu.resetInfoPanel()
    end
  end
end

function effectsTab:updateAccessoryGlyph()
  local starPounds = menu.starPounds
  local currentAccessory = starPounds.moduleFunc("accessories", "get")
  if currentAccessory then
    local accessoryType = menu.helpers.configParameter(currentAccessory, "accessoryType")
    for index, glyphType in ipairs(accessoryGlyphs) do
      if glyphType == accessoryType then
        self.glyphIndex = index
        break
      end
    end
  end
  self.glyphTimer = 2
  if accessory then
    accessory.glyph = metagui.path(string.format("backingimage%s.png", accessoryGlyphs[self.glyphIndex]))
    accessory:queueRedraw()
  end
end

function effectsTab:selectAccessory()
  if not accessory then return end
  local item = accessory:item()
  if not item then return end

  self:clearSelection()

  unlockPanel:setVisible(false)
  infoPanel:setVisible(false)
  effectsStatsPanel:setVisible(true)
  effectLevelSpinner:setVisible(false)
  descriptionWidget:clearChildren()

  descriptionTitle:setText(menu.helpers.configParameter(item, "shortdescription"))
  descriptionText:setText(menu.helpers.configParameter(item, "description"))
  descriptionIcon:setFile(menu.helpers.getItemIcon(item, "backingimagering.png"))
  accessoryBack:setFile("accessoryback.png:selected")
  self.accessorySelected = true

  self:setAccessoryStats(item)

  descriptionIcon:queueRedraw()
  accessoryBack:queueRedraw()
end

function effectsTab:populateList()
  if not panel_active or not panel_codex then return end
  local starPounds = menu.starPounds
  panel_active:clearChildren()
  panel_codex:clearChildren()

  local sortedKeys = {}
  for effectKey, effect in pairs(self.definitions) do
    if not effect.hidden then
      table.insert(sortedKeys, effectKey)
    end
  end
  table.sort(sortedKeys, function(a, b)
    local aDef = self.definitions[a]
    local bDef = self.definitions[b]
    local aType = aDef.type or "neutral"
    local bType = bDef.type or "neutral"
    if aType ~= bType then
      return (typePriority[aType] or 0) > (typePriority[bType] or 0)
    end
    return aDef.pretty:lower() < bDef.pretty:lower()
  end)

  for _, effectKey in ipairs(sortedKeys) do
    local effect = self.definitions[effectKey]
    if starPounds.moduleFunc("effects", "get", effectKey) then
      panel_active:addChild(self:buildEffectWidget("active", effectKey, effect))
      _ENV["active_"..effectKey.."Effect"].onClick = function()
        self:selectEffect(effectKey, effect)
      end
    end
    if menu.isAdmin or starPounds.moduleFunc("effects", "hasDiscovered", effectKey) then
      panel_codex:addChild(self:buildEffectWidget("codex", effectKey, effect))
      _ENV["codex_"..effectKey.."Effect"].onClick = function()
        self:selectEffect(effectKey, effect)
      end
    end
  end
end

function effectsTab:buildEffectWidget(subTabId, effectKey, effect)
  local starPounds = menu.starPounds
  local height = root.imageSize(metagui.path(string.format("%s_effectback.png:default.selected", subTabId)))[2]
  local selectedState = self.selectedKey == effectKey and "selected" or "unselected"
  local effectType = effect.type or "default"

  local effectWidget = {
    id = string.format("%s_%sEffect_parent", subTabId, effectKey),
    type = "layout", size = {246, height}, mode = "manual", children = {
      {id = string.format("%s_%sEffect_back", subTabId, effectKey), type = "image", noAutoCrop = true, position = {0, 0}, file = string.format("%s_effectback.png:%s.%s", subTabId, effectType, selectedState)},
      {id = string.format("%s_%sEffect_name", subTabId, effectKey), type = "label", position = {15, 6}, size = {216, 9}, align = "center", text = effect.pretty},
      {id = string.format("%s_%sEffect_icon", subTabId, effectKey), type = "image", noAutoCrop = true, position = {1, 1}, file = string.format("icons/effects/%s.png", effectKey)},
      {id = string.format("%s_%sEffect", subTabId, effectKey), type = "iconButton", size = {246, 20}}
    }
  }

  if subTabId == "active" then
    local effectData = starPounds.moduleFunc("effects", "get", effectKey)
    local durationColour = starPounds.isEnabled() and "^lightgray;" or "^darkgray;"
    local durationText = effectData.duration and menu.helpers.formatTime(effectData.duration) or "--:--"
    table.insert(effectWidget.children, 3, {
      id = string.format("%s_%sEffect_duration", subTabId, effectKey),
      type = "label", position = {22, 6}, size = {216, 9}, align = "right",
      text = durationColour..durationText
    })

    local levelWidget = {
      id = string.format("%s_%sEffect_levels", subTabId, effectKey),
      type = "layout", position = {59, 21}, size = {128, 5}, spacing = 5, mode = "horizontal",
      children = {"spacer"}
    }
    local levels = effect.levels or 1
    if levels <= 10 then
      for i = 1, levels do
        levelWidget.children[i + 1] = {
          id = string.format("%s_%sEffect_level_%s", subTabId, effectKey, i),
          type = "image", noAutoCrop = true,
          file = string.format("levels.png:%s.%s", effectType, (effectData.level >= i) and "on" or "off")
        }
      end
    else
      levelWidget.children[#levelWidget.children + 1] = {
        id = string.format("%s_%sEffect_level_label", subTabId, effectKey),
        type = "label", fontSize = 6, align = "center",
        text = string.format("^gray;%s / %s", effectData.level, levels)
      }
    end
    levelWidget.children[#levelWidget.children + 1] = "spacer"
    table.insert(effectWidget.children, 3, levelWidget)
  end

  return effectWidget
end

function effectsTab:selectEffect(effectKey, effect)
  unlockPanel:setVisible(false)
  infoPanel:setVisible(false)
  effectsStatsPanel:setVisible(true)
  descriptionWidget:clearChildren()

  if self.selectedKey ~= effectKey then
    self:clearSelection()
  elseif self.accessorySelected and accessoryBack then
    accessoryBack:setFile("accessoryback.png:unselected")
    accessoryBack:queueRedraw()
    self.accessorySelected = false
  end

  if effectKey and self.currentSubTab then
    local newBack = _ENV[string.format("%s_%sEffect_back", self.currentSubTab.id, effectKey)]
    if newBack then
      newBack:setFile(string.format("%s_effectback.png:%s.selected", self.currentSubTab.id, effect.type or "default"))
      newBack:queueRedraw()
    end

    descriptionTitle:setText(effect.pretty)
    descriptionText:setText(effect.description)
    descriptionIcon:setFile(string.format("icons/effects/%s.png", effectKey))
    descriptionIcon:queueRedraw()
  end

  self.selectedKey = effectKey
  self.selectedEffect = effect

  -- Show the level preview spinner for multi-level codex entries.
  if self.currentSubTab and self.currentSubTab.id == "codex" and effect and (effect.levels or 1) > 1 then
    self.codexLevel = 1
    effectLevelValue:setText(string.format("%s/%s", self.codexLevel, effect.levels))
    effectLevelSpinner:setVisible(true)
  else
    effectLevelSpinner:setVisible(false)
  end

  self:setEffectStats(effectKey, effect)
end

function effectsTab:clearSelection()
  if self.selectedKey and self.currentSubTab then
    local oldBack = _ENV[string.format("%s_%sEffect_back", self.currentSubTab.id, self.selectedKey)]
    if oldBack then
      oldBack:setFile(string.format("%s_effectback.png:%s.unselected", self.currentSubTab.id, (self.selectedEffect and self.selectedEffect.type) or "default"))
      oldBack:queueRedraw()
    end
  end
  if self.accessorySelected and accessoryBack then
    accessoryBack:setFile("accessoryback.png:unselected")
    accessoryBack:queueRedraw()
  end
  self.selectedKey = nil
  self.selectedEffect = nil
  self.accessorySelected = false
end

function effectsTab:setEffectStats(effectKey, effect)
  if not effect then return end
  local starPounds = menu.starPounds

  local statNames = {}
  local statValues = {}
  local effectData = starPounds.moduleFunc("effects", "get", effectKey)

  if effect.stats then
    local lvl = effect.levels or 1
    if self.currentSubTab and self.currentSubTab.id == "codex" then
      lvl = self.codexLevel or 1
    elseif effectData then
      lvl = effectData.level
    end

    for _, stat in ipairs(effect.stats) do
      local modStat = starPounds.moduleFunc("stats", "getRaw", stat[1])
      local amount = stat[3] + (stat[4] or 0) * (lvl - 1)
      local statColour = modStat.colour and ("^#"..modStat.colour..";") or ""
      statNames[#statNames + 1] = string.format("%s%s:^reset;", statColour, modStat.pretty)
      statValues[#statValues + 1] = menu.helpers.formatStatOperation(modStat, stat[2], amount)
    end

    if starPounds.hasOption("showDebug") then
      statNames[#statNames + 1] = ""
      statValues[#statValues + 1] = ""
      local weight = 0
      for _, stat in ipairs(effect.stats) do
        local modStat = starPounds.moduleFunc("stats", "getRaw", stat[1])
        local negative = modStat.negative
        local amount = stat[3] + (stat[4] or 0) * (lvl - 1)
        if stat[2] == "sub" then negative = not negative end
        if stat[2] == "mult" then amount = amount - 1 end
        weight = weight + (amount * modStat.weight) * (negative and -1 or 1)
      end
      statNames[#statNames + 1] = "^#665599;Stat Weight:"
      statValues[#statValues + 1] = string.format("%s%s", weight > 0 and "^green;" or (weight < 0 and "^red;" or ""), weight)
    end
  end

  effectStats:setText(table.concat(statNames, "\n^reset;"))
  effectStatValues:setText(table.concat(statValues, "\n^reset;"))
end

function effectsTab:setAccessoryStats(item)
  if not item then return end
  local starPounds = menu.starPounds

  local statNames = {}
  local statValues = {}

  if item.parameters and item.parameters.stats then
    for _, stat in ipairs(item.parameters.stats) do
      local modStat = starPounds.moduleFunc("stats", "getRaw", stat.name)
      local statColour = modStat.colour and ("^#"..modStat.colour..";") or ""
      statNames[#statNames + 1] = string.format("%s%s:^reset;", statColour, modStat.pretty)
      statValues[#statValues + 1] = menu.helpers.formatAccessoryStatValue(modStat, stat.modifier)
    end

    if starPounds.hasOption("showDebug") then
      statNames[#statNames + 1] = ""
      statValues[#statValues + 1] = ""
      local weight = 0
      for _, stat in ipairs(item.parameters.stats) do
        local modStat = starPounds.moduleFunc("stats", "getRaw", stat.name)
        local amount = (stat.modifier or 0) * modStat.weight
        weight = weight + amount * (modStat.negative and -1 or 1)
      end
      statNames[#statNames + 1] = "^#665599;Stat Weight:"
      statValues[#statValues + 1] = string.format("%s%s", weight > 0 and "^green;" or (weight < 0 and "^red;" or ""), weight)
    end
  end

  effectStats:setText(table.concat(statNames, "\n^reset;"))
  effectStatValues:setText(table.concat(statValues, "\n^reset;"))
end

function effectsTab:refreshActiveList()
  local starPounds = menu.starPounds

  for effectKey, effect in pairs(self.definitions) do
    local effectData = starPounds.moduleFunc("effects", "get", effectKey)
    local effectConfig = starPounds.moduleFunc("effects", "getConfig", effectKey)
    local widgetParent = _ENV[string.format("active_%sEffect_parent", effectKey)]
    local widgetDuration = _ENV[string.format("active_%sEffect_duration", effectKey)]
    local widgetLevels = _ENV[string.format("active_%sEffect_levels", effectKey)]

    if effectData and not effectConfig.hidden then
      if widgetParent then
        if widgetDuration then
          local duration = effectData.displayDuration or effectData.duration
          local colour = starPounds.isEnabled() and "^lightgray;" or "^darkgray;"
          widgetDuration:setText(colour..(duration and menu.helpers.formatTime(duration) or "--:--"))
        end
        if widgetLevels then
          local levels = effect.levels or 1
          if levels <= 10 then
            for i = 1, levels do
              local levelIcon = _ENV[string.format("active_%sEffect_level_%s", effectKey, i)]
              levelIcon:setFile(string.format("levels.png:%s.%s", effect.type or "default", (effectData.level >= i) and "on" or "off"))
              levelIcon:queueRedraw()
            end
          else
            local levelLabel = _ENV[string.format("active_%sEffect_level_label", effectKey)]
            levelLabel:setText(string.format("^gray;%s / %s", effectData.level, levels))
          end
        end
      else
        self:populateList()
      end
      if self.selectedKey == effectKey then
        self:setEffectStats(effectKey, effect)
      end
    else
      if widgetParent then widgetParent:delete() end
      if self.selectedKey == effectKey then
        menu.resetInfoPanel()
      end
    end
  end
end

function effectsTab:update(dt)
  if not self.tab then return end

  self.listTimer = math.max(self.listTimer - dt, 0)
  if self.listTimer == 0 and menu.isCurrentTab("effects") and self.currentSubTab and self.currentSubTab.id == "active" then
    self.listTimer = 0.25
    self:refreshActiveList()
  end

  self.glyphTimer = math.max(self.glyphTimer - dt, 0)
  if self.glyphTimer == 0 then
    self.glyphTimer = 2
    self.glyphIndex = (self.glyphIndex % #accessoryGlyphs) + 1
    self:updateAccessoryGlyph()
  end
end

function effectsTab:onEnter()
  if self.firstSubTab then
    self.firstSubTab:select()
    self.firstSubTab.contents:setVisible(true)
  end
  self:populateList()
end

function effectsTab:onLeave()
  self:clearSelection()
end

function effectsTab:onAdminChanged()
  if menu.isCurrentTab("effects") then
    self:populateList()
  end
end

function effectsTab:onStatChanged(trace)
  if (trace == "accessories:set" or not trace) and accessory then
    accessory:setItem(menu.starPounds.moduleFunc("accessories", "get"))
    self:onAccessoryChanged()
  end
end

function effectsTab:onOptionChanged()
  if accessory then
    accessory:setItem(menu.starPounds.moduleFunc("accessories", "get"))
    self:onAccessoryChanged()
  end
end

function effectsTab:getInfoPanel()
  if self.currentSubTab then
    return {
      title = self.currentSubTab.pretty,
      description = self.currentSubTab.description,
      icon = string.format("icons/tabs/effects_%s.png", self.currentSubTab.id)
    }
  end
  return nil
end

menu.tabs.effects = effectsTab
