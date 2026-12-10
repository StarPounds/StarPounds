require "/scripts/messageutil.lua"
require "/scripts/util.lua"
require "/scripts/starpounds_metaguiSliderFix.lua"

local starPounds = getmetatable "".starPounds
descriptionFunctions = {}
menu = {
  starPounds = starPounds,
  tabs = {},
  helpers = nil,
  defaultTheme = "default",
  currentTab = nil,
  isAdmin = false,
  enableUpgrades = false,
  initialized = false
}

require(metagui.path("helpers.lua"))
require(metagui.path("tabs/overview.lua"))
require(metagui.path("tabs/skills.lua"))
require(metagui.path("tabs/effects.lua"))
require(metagui.path("tabs/traits.lua"))
require(metagui.path("tabs/options.lua"))
require(metagui.path("tabs/changelog.lua"))

local titleFix = false
local statListener = nil
local controllerTimer = 0.5
local controllerBlinking = false
local currentLevel = nil
local currentExperience = nil
local experienceBarWidth = nil

local function getTotalExperience()
  local digestionExperience = starPounds.modules and starPounds.modules.stomach and starPounds.modules.stomach.digestionExperience or 0
  return (starPounds.experience or 0) + digestionExperience
end

local function updateAdminButtons()
  weightDecrease:setVisible(menu.isAdmin)
  weightIncrease:setVisible(menu.isAdmin)
  unlockAll:setVisible(menu.isAdmin)
  barPadding:setVisible(not menu.isAdmin)
end

local function setProgress(experienceValue, levelValue)
  local experienceConfig = starPounds.moduleFunc("experience", "config")
  local levelRequirement = experienceConfig.experienceAmount * (1 + levelValue * experienceConfig.experienceIncrement)
  local progress = math.min((experienceValue or 0)/levelRequirement, 1)

  menu.helpers.setLabelText(experienceText, string.format("%s XP", levelValue))

  local barWidth = math.floor(70 * (progress or 0) + 0.5)
  if experienceBarWidth ~= barWidth then
    experienceBarWidth = barWidth
    experienceBar:setFile(string.format("theme/%s/bar.png?crop;0;0;%s;14", menu.defaultTheme, barWidth))
    if experienceBar.parent.size and experienceBar.parent.size[1] > 0 then
      experienceBar.parent:updateGeometry()
    else
      experienceBar.parent:queueGeometryUpdate()
    end
  end
end

local function updateControllerButton(dt)
  local pressCrop = "?border=1;00000000;00000000?crop=1;2;19;21"
  if player.hasItem("starpoundscontroller") then
    if controllerBlinking then
      controllerBlinking = false
      menu.helpers.setButtonImage(spawnController, "controller.png:default", pressCrop)
    end
    return
  end

  controllerTimer = (controllerTimer or 0.5) - dt
  if controllerTimer <= 0 then
    controllerTimer = 0.5
    controllerBlinking = not controllerBlinking
    local frameName = controllerBlinking and "blink" or "default"
    menu.helpers.setButtonImage(spawnController, "controller.png:"..frameName, pressCrop)
  end
end

function menu.isCurrentTab(tabId)
  return menu.currentTab ~= nil and menu.currentTab.id == tabId
end

function menu.getDefaultTab()
  return menu.tabs.skills.firstTab
    or menu.tabs.overview.tab
    or menu.tabs.traits.tab
    or menu.tabs.effects.tab
end

function menu.resetInfoPanel()
  if not menu.currentTab then return end

  menu.tabs.skills:clearSelection()
  menu.tabs.effects:clearSelection()
  menu.tabs.changelog:clearSelection()
  descriptionWidget:clearChildren()

  local overviewOpen = menu.isCurrentTab("overview")
  descriptionIcon:setVisible(not overviewOpen)
  descriptionIconSpacer:setVisible(not overviewOpen)
  descriptionTextSpacer:setVisible(not overviewOpen)
  descriptionText:setVisible(not overviewOpen)
  descriptionSpacer:setVisible(not overviewOpen)
  descriptionWidget:setVisible(not overviewOpen)
  overviewStatusPanel:setVisible(overviewOpen)
  overviewSidebarPanel:setVisible(overviewOpen)

  infoPanel:setVisible(false)
  unlockPanel:setVisible(false)
  if effectsStatsPanel then effectsStatsPanel:setVisible(false) end
  if effectLevelSpinner then effectLevelSpinner:setVisible(false) end

  if overviewOpen then
    menu.tabs.overview:updateSidebar()
    return
  end

  local tab = menu.currentTab
  local info = (tab.module and tab.module.getInfoPanel) and tab.module:getInfoPanel(tab) or nil
  local titleText = (info and info.title) or tab.pretty
  local descText = (info and info.description) or tab.description
  local iconPath = (info and info.icon) or string.format("icons/tabs/%s.png", tab.id)

  descriptionTitle:setText(titleText or "")
  descriptionText:setText(descText or "")
  descriptionIcon:setFile(iconPath)
  descriptionIcon:queueRedraw()
end

function init()
  local inputData = metagui.inputData
  -- Header icon buttons.
  frame.children[1].children[2]:addChild({
    id = "changelogButton", type = "iconButton",
    image = "changelog.png", hoverImage = "changeloghover.png", pressImage = "changelogpress.png",
    position = {329, -6}
  })
  frame.children[1].children[2]:addChild({
    id = "optionsButton", type = "iconButton",
    image = "options.png", hoverImage = "optionshover.png", pressImage = "optionspress.png",
    position = {344, -6}
  })

  menu.defaultTheme = inputData.theme or "default"
  menu.isAdmin = menu.helpers.isAdmin(starPounds)
  menu.enableUpgrades = inputData.isObject or menu.isAdmin

  local enableIcon = string.format("%s.png", starPounds.isEnabled() and "enabled" or "disabled")
  menu.helpers.setButtonImage(enable, enableIcon, "?border=2;00000000;00000000?crop=2;3;88;22")
  updateAdminButtons()

  experienceBarBody:setFile(string.format("theme/%s/barBody.png", menu.defaultTheme))
  experienceBarOverlay:setFile(string.format("theme/%s/barOverlay.png", menu.defaultTheme))

  currentExperience = starPounds.experience or starPounds.moduleFunc("data", "get", "experience")
  currentLevel = starPounds.level or starPounds.moduleFunc("data", "get", "level")
  setProgress(currentExperience, currentLevel)
  -- Load tab configs.
  menu.tabs.skills:loadConfig()
  menu.tabs.effects:loadConfig()
  menu.tabs.traits:loadConfig()
  menu.tabs.options:loadConfig()
  menu.tabs.changelog:loadConfig()
  -- Add overview tab.
  if not inputData.hideOverview then
    menu.tabs.overview:init()
  end
  -- Add skill tabs.
  menu.tabs.skills:init()
  tabField.tabScroll.children[1]:addChild({type = "spacer"})
  tabField.bottomBar:setVisible(false)
  -- Add effects tab.
  if not inputData.hideEffects then
    menu.tabs.effects:init()
  end
  -- Add traits tab.
  if not inputData.hideTraits then
    menu.tabs.traits:init()
  end
  -- Add (technically a tab, but hidden) options and changelog button menus.
  menu.tabs.options:init()
  menu.tabs.changelog:init()
  for _, tab in pairs(tabField.tabs) do
    menu.helpers.skipHiddenSize(tab.contents)
  end
  -- Make tab buttons play the hover sound. (I have no idea why they don't do this already)
  for _, fieldId in ipairs({"tabField", "overviewStatsTabField", "effectsTabField", "optionsTabField", "changelogTabField"}) do
    local field = _ENV[fieldId]
    if field and field.tabs then
      for _, tab in pairs(field.tabs) do
        menu.helpers.addHoverSound(tab.tabWidget)
      end
    end
  end
  -- Hide the left tab area when there's only one tab.
  local visibleTabs = #menu.tabs.skills.tabs + (not inputData.hideOverview and 1 or 0) + (not inputData.hideEffects and 1 or 0) + (not inputData.hideTraits and 1 or 0)
  if visibleTabs <= 1 then
    tabField.tabScroll:setVisible(false)
  end

  local initialTab = menu.getDefaultTab()
  if initialTab then
    menu.currentTab = initialTab
    initialTab:select()
  end

  menu.initialized = true
  menu.resetInfoPanel()
  menu.tabs.skills:checkSkills()
  if menu.isCurrentTab("overview") then
    menu.tabs.overview:refresh(true, true)
  end

  -- Check for stat/accessory changes.
  statListener = function(trace)
    if menu.tabs.overview.tab then
      menu.tabs.overview:onStatChanged(trace)
    end
    if menu.tabs.effects.tab then
      menu.tabs.effects:onStatChanged(trace)
    end
  end
  starPounds.events:on("stats:calculate", statListener)
end

function uninit()
  if starPounds and starPounds.events and statListener then
    starPounds.events:off("stats:calculate", statListener)
  end
end

function update()
  local dt = script.updateDt()
  if not titleFix then
    titleFix = true
    if metagui.inputData.title then
      metagui.setTitle(metagui.inputData.title)
      metagui.queueFrameRedraw()
    end
    if metagui.inputData.iconSuffix then
      metagui.setIcon(string.format("icon%s.png", metagui.inputData.iconSuffix or ""))
      metagui.queueFrameRedraw()
    end
    if menu.currentTab and menu.currentTab.skillTree then
      _ENV[menu.currentTab.id.."_skillTree"]:scrollTo(menu.currentTab.offset)
    end
  end

  local isAdmin = menu.helpers.isAdmin(starPounds)
  if menu.isAdmin ~= isAdmin then
    menu.isAdmin = isAdmin
    menu.enableUpgrades = metagui.inputData.isObject or menu.isAdmin
    updateAdminButtons()

    menu.tabs.skills:onAdminChanged()
    menu.tabs.traits:onAdminChanged()
    menu.tabs.effects:onAdminChanged()
    if menu.tabs.overview.tab then
      menu.tabs.overview:onAdminChanged()
    end
  end

  if currentLevel ~= starPounds.level then
    currentLevel = starPounds.level
    currentExperience = getTotalExperience()
    setProgress(currentExperience, currentLevel)

    menu.tabs.skills:onLevelChanged()
    menu.tabs.traits:onLevelChanged()
    if menu.tabs.overview.tab then
      menu.tabs.overview:onLevelChanged()
    end
  end

  updateControllerButton(dt)

  if starPounds.optionChanged then
    if menu.tabs.overview.tab then
      menu.tabs.overview:onOptionChanged()
    end
    if menu.tabs.effects.tab then
      menu.tabs.effects:onOptionChanged()
    end
  end

  menu.tabs.effects:update(dt)
  menu.tabs.overview:update(dt)

  promises:update()

  local totalExperience = getTotalExperience()
  if currentExperience ~= totalExperience then
    currentExperience = totalExperience
    setProgress(currentExperience, currentLevel)
  end
end

function tabField:onTabChanged(tab, previous)
  if not menu.initialized or not tab then return end
  if previous and previous.module and previous.module.onLeave then
    previous.module:onLeave(previous)
  end
  menu.currentTab = tab
  menu.resetInfoPanel()
  if tab.module and tab.module.onEnter then
    tab.module:onEnter(tab)
  end
end

function enable:onClick()
  local icon = string.format("%s.png", starPounds.toggleEnable() and "enabled" or "disabled")
  menu.helpers.setButtonImage(enable, icon, "?border=2;00000000;00000000?crop=2;3;88;22")
end

function spawnController:onClick()
  local itemToGive = metagui.checkShift() and root.createItem({
    name = "starpoundscontroller",
    parameters = {
      twoHanded = false,
      description = "^#ccbbff;[Click]^reset; to set or use an action.\n^gray;Cannot open the selection menu once an action is set.",
      inventoryIcon = "icons/inventory_default_oneHanded.png",
      secondaryIcon = {
        {image = "icons/inventory_default_oneHanded.png", position = {0, 0}},
        {image = "/interface/actionbar/actionbaroverlay.png?crop=1;1;17;17", position = {0, 0}}
      }
    }
  }) or "starpoundscontroller"

  if not player.hasItem(root.createItem(itemToGive), true) then
    player.giveItem(itemToGive)
  end
end

function reset:onClick()
  local confirmLayout = sb.jsonMerge(root.assetJson("/interface/confirmation/resetstarpoundsconfirmation.config"), {
    title = metagui.inputData.title or "Skills",
    icon = string.format("/interface/scripted/starpounds/main/icon%s.png", metagui.inputData.iconSuffix or ""),
    images = {
      portrait = world.entityPortrait(player.id(), "full")
    }
  })

  promises:add(player.confirm(confirmLayout), function(response)
    if response then
      world.sendEntityMessage(player.id(), "starPounds.reset")
      pane.dismiss()
    end
  end)
end

function unlockAll:onClick()
  menu.tabs.skills:unlockAll()
end

function weightDecrease:onClick()
  if metagui.checkShift() then
    starPounds.moduleFunc("size", "setWeight", 0)
  else
    starPounds.moduleFunc("size", "setSize", starPounds.currentSizeIndex - 1, math.min(starPounds.progress, 0.99))
  end
end

function weightIncrease:onClick()
  if metagui.checkShift() then
    starPounds.moduleFunc("size", "setWeight", starPounds.moduleFunc("size", "maximumWeight"))
  else
    starPounds.moduleFunc("size", "setSize", starPounds.currentSizeIndex + 1, math.max(starPounds.progress, 0.01))
  end
end
