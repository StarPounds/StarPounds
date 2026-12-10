-- Options tab.
local optionsTab = {}

function optionsTab:loadConfig()
  local starPounds = menu.starPounds
  self.options = {}
  for _, option in ipairs(starPounds.options) do
    local isValid = (not option.oSBOnly and not option.retailOnly)
      or (option.oSBOnly and starPounds.openStarbound)
      or (option.retailOnly and not starPounds.openStarbound)
    if isValid then
      table.insert(self.options, option)
    end
  end

  self.subTabs = root.assetJson("/scripts/starpounds/options.config:tabs")
  self.subTabs[#self.subTabs + 1] = {
    id = "miscellaneous",
    description = "Miscellaneous Options"
  }
end

function optionsTab:init()
  self.tab = tabField:newTab(tabField.data.optionsTab)
  self.tab.pretty = "Options"
  self.tab.description = "This menu allows you to set options for ^#ccbbff;StarPounds^reset;!\n\nOptions can be used to toggle some gameplay effects, visuals, sounds, and more!"
  self.tab.module = self
  self.tab:setVisible(false)
  optionsTabField.bottomBar:setVisible(false)

  function optionsButton:onClick()
    local defaultTab = menu.getDefaultTab()
    if menu.currentTab == optionsTab.tab and defaultTab then
      defaultTab:select()
    else
      optionsTab.tab:select()
    end
  end

  self.firstSubTab = nil
  for i, tab in ipairs(self.subTabs) do
    local tabData = copy(tab)
    tabData.title = ""
    tabData.icon = string.format("icons/tabs/options_%s.png%s", tab.id, "?border=2;00000000;00000000?crop=0;2;18;19")
    tabData.contents = copy(optionsTabField.data)
    menu.helpers.replaceInData(tabData.contents, "id", "<panel>", "panel_"..tab.id)
    menu.helpers.replaceInData(tabData.contents, "text", "<title>", tab.description)

    if i == #self.subTabs then
      optionsTabField.tabScroll.children[1]:addChild({type = "spacer"})
    end

    local newTab = optionsTabField:newTab(tabData)
    newTab.iconWidget.noAutoCrop = true
    newTab.tabWidget.toolTip = tab.description
    if not self.firstSubTab then
      self.firstSubTab = newTab
    end
  end

  if self.firstSubTab then
    self.firstSubTab:select()
  end

  for _, option in ipairs(self.options) do
    self:addOptionRow(option)
  end
end

function optionsTab:buildOptionTooltip(option, isGlobal)
  local starPounds = menu.starPounds
  local lines = {}

  if isGlobal then
    lines[#lines + 1] = "^green;Option globally enabled.^reset;"
  end
  lines[#lines + 1] = option.description or ""

  if option.stats and not option.hideStats then
    for _, stat in ipairs(option.stats) do
      lines[#lines + 1] = menu.helpers.formatOptionStatLine(starPounds, stat)
    end
  end
  if option.footer then
    lines[#lines + 1] = option.footer
  end

  return table.concat(lines, "\n")
end

function optionsTab:buildResetButton(optionName)
  return {
    id = "optionReset_"..optionName,
    type = "iconButton", position = {230, 3}, size = {12, 14},
    image = "optionReset.png",
    hoverImage = "optionResetHover.png",
    pressImage = "optionResetHover.png".."?border=2;00000000;00000000?crop=2;2;14;16",
    toolTip = "Set to default."
  }
end

function optionsTab:buildInfoIcon(tooltip, isGlobal)
  local icon = isGlobal and "infoGlobal.png" or "info.png"
  return {
    type = "iconButton", position = {4, 5}, size = {9, 9},
    image = icon, hoverImage = icon, pressImage = icon,
    toolTip = tooltip
  }
end

function optionsTab:buildSliderChildren(option, tooltip, isGlobal)
  local children = {
    {type = "label", position = {17, 6}, size = {114, 9}, align = "left", text = option.pretty},
    {
      id = option.name.."Option",
      type = "slider", position = {128, 2}, size = {100, 16},
      min = option.min or 0,
      max = option.max or 100,
      granularity = option.step or 1,
      showThumbText = not option.hideThumbNumbers,
      showRangeText = not option.hideRangeNumbers,
      numberFormat = option.numberFormat
    },
    self:buildInfoIcon(tooltip, isGlobal)
  }
  if not isGlobal then
    table.insert(children, self:buildResetButton(option.name))
  end
  return children
end

function optionsTab:buildRadioChildren(option, tooltip, isGlobal)
  local starPounds = menu.starPounds
  local children = {
    {type = "label", position = {17, 6}, size = {229, 9}, align = "left", text = option.pretty},
    self:buildInfoIcon(tooltip, isGlobal)
  }
  if not isGlobal then
    table.insert(children, self:buildResetButton(option.name))
  end

  local count = #(option.options or {})
  for i = count, 1, -1 do
    local radioOption = option.options[i]
    local radioX = 245 - ((count - (i - 1)) * 35)
    table.insert(children, {
      id = string.format("%sOption_%s", option.name, tostring(radioOption.value)),
      type = "checkBox", position = {radioX, 9}, size = {9, 9},
      radioGroup = option.name,
      toolTip = radioOption.description or radioOption.name
    })
    local isGlobalValue = isGlobal and (starPounds.moduleFunc("options", "get", option.name) == radioOption.value)
    table.insert(children, {
      type = "label", position = {radioX + 5 - 35 / 2, 1}, size = {35, 8},
      align = "center",
      text = string.format("%s%s", isGlobalValue and "^green;" or "", radioOption.name)
    })
  end
  return children
end

function optionsTab:buildToggleChildren(option, tooltip, isGlobal)
  local labelWidget = {type = "label", position = {17, 6}, size = {229, 9}, align = "left", text = option.pretty}
  if isGlobal then
    return {
      labelWidget,
      {
        id = option.name.."Option",
        type = "iconButton", position = {4, 5}, size = {9, 9},
        toolTip = tooltip,
        image = "/interface/scripted/starpounds/options/check.png",
        hoverImage = "/interface/scripted/starpounds/options/check.png",
        pressImage = "/interface/scripted/starpounds/options/check.png"
      }
    }
  end
  return {
    labelWidget,
    {
      id = option.name.."Option",
      type = "checkBox", position = {4, 5}, size = {9, 9},
      toolTip = tooltip,
      radioGroup = option.group and option.name or nil
    }
  }
end

function optionsTab:addOptionRow(option)
  local starPounds = menu.starPounds
  local targetPanel = _ENV["panel_"..tostring(option.tab)]
  if not targetPanel then return end

  local isGlobal = starPounds.moduleFunc("options", "isGlobal", option.name)
  local tooltip = self:buildOptionTooltip(option, isGlobal)

  local panelChildren
  if option.type == "slider" then
    panelChildren = self:buildSliderChildren(option, tooltip, isGlobal)
  elseif option.type == "radio" then
    panelChildren = self:buildRadioChildren(option, tooltip, isGlobal)
  else
    panelChildren = self:buildToggleChildren(option, tooltip, isGlobal)
  end

  targetPanel:addChild({
    type = "panel", style = "concave", expandMode = {1, 0}, children = {
      {type = "layout", mode = "manual", size = {246, 20}, children = panelChildren}
    }
  })

  self:bindOptionWidget(option, isGlobal)
end

function optionsTab:bindOptionWidget(option, isGlobal)
  local starPounds = menu.starPounds

  if option.type == "slider" then
    local slider = _ENV[option.name.."Option"]
    local defaultValue = option.default or option.min or 0
    local savedValue = starPounds.getOption and starPounds.getOption(option.name) or defaultValue
    if type(savedValue) ~= "number" then savedValue = defaultValue end

    slider:setValue(savedValue)
    slider.onValueChanged = function(widgetSelf)
      if isGlobal then
        widgetSelf:setValue(savedValue)
        return
      end
      starPounds.setOption(option.name, widgetSelf.value)
    end

    if not isGlobal then
      local resetButton = _ENV["optionReset_"..option.name]
      if resetButton then
        resetButton.onClick = function()
          slider:setValue(defaultValue)
          starPounds.setOption(option.name, defaultValue)
        end
      end
    end
  elseif option.type == "radio" then
    local defaultValue = option.default or (option.options and option.options[1].value)
    local savedValue = starPounds.getOption and starPounds.getOption(option.name)
    if savedValue == nil then savedValue = defaultValue end

    local function syncRadioGroup(value)
      for _, radioOption in ipairs(option.options or {}) do
        local radioWidget = _ENV[string.format("%sOption_%s", option.name, tostring(radioOption.value))]
        if radioWidget then
          radioWidget:setChecked(value == radioOption.value)
        end
      end
    end

    for _, radioOption in ipairs(option.options or {}) do
      local radioWidget = _ENV[string.format("%sOption_%s", option.name, tostring(radioOption.value))]
      if radioWidget then
        radioWidget:setChecked(savedValue == radioOption.value)
        radioWidget.onClick = function()
          if isGlobal then
            syncRadioGroup(savedValue)
            return
          end
          starPounds.setOption(option.name, radioOption.value)
        end
      end
    end

    if not isGlobal then
      local resetButton = _ENV["optionReset_"..option.name]
      if resetButton then
        resetButton.onClick = function()
          starPounds.setOption(option.name, defaultValue)
          syncRadioGroup(defaultValue)
        end
      end
    end
  elseif not isGlobal then
    local checkBox = _ENV[option.name.."Option"]
    checkBox.onClick = function() self:toggleOption(option) end
    checkBox:setChecked(starPounds.hasOption(option.name))
  end
end

function optionsTab:toggleOption(option)
  local starPounds = menu.starPounds
  local enabled = starPounds.setOption(option.name, not starPounds.hasOption(option.name))
  if option.group then
    for _, other in ipairs(self.options) do
      if other.name ~= option.name and other.group == option.group then
        _ENV[other.name.."Option"]:setChecked(starPounds.setOption(other.name, false))
      end
    end
  end
  _ENV[option.name.."Option"]:setChecked(enabled)
end

function optionsTab:onEnter()
  if self.firstSubTab then
    self.firstSubTab:select()
    self.firstSubTab.contents:setVisible(true)
  end
end

menu.tabs.options = optionsTab
