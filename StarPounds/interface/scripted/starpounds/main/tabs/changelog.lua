-- Changelog tab: versioned update browser with clickable feature nodes.
local changelogTab = {}

local borderIdle = "?border=1;ffffff00;00000000"
local borderSelected = "?border=1;ffffffaa;00000000"
local nodesPerRow = 8

local function setNodeImages(button, baseImage, border)
  local bordered = baseImage..border
  button:setImage(bordered, bordered.."?brightness=20", bordered.."?brightness=-20")
end

function changelogTab:loadConfig()
  self.entries = root.assetJson("/scripts/starpounds/changelog.config")
end

function changelogTab:init()
  self.selectedNode = nil
  self.tab = tabField:newTab(tabField.data.changelogTab)
  self.tab.pretty = "Changelog"
  self.tab.description = "Use this menu to view updates and changes to ^#ccbbff;StarPounds^reset;!"
  self.tab.module = self
  self.tab:setVisible(false)
  changelogTabField.bottomBar:setVisible(false)

  function changelogButton:onClick()
    local defaultTab = menu.getDefaultTab()
    if menu.currentTab == changelogTab.tab and defaultTab then
      defaultTab:select()
    else
      changelogTab.tab:select()
    end
  end

  function changelogTabField:onTabChanged()
    changelogTab:clearSelection()
    if menu.initialized then
      menu.resetInfoPanel()
    end
  end

  self.firstSubTab = nil
  for i = #self.entries, 1, -1 do
    local entry = self.entries[i]
    local textWidgets, nodes = self:buildVersionWidgets(entry, i)
    local tabData = {
      id = "changelog_"..i,
      title = " "..entry.version,
      contents = copy(changelogTabField.data)
    }

    menu.helpers.replaceInData(tabData.contents, "text", "<title>", "v"..entry.version)
    menu.helpers.replaceInData(tabData.contents, "children", "<textWidgets>", textWidgets)

    local newTab = changelogTabField:newTab(tabData)
    if not self.firstSubTab then
      self.firstSubTab = newTab
    end

    for _, node in ipairs(nodes) do
      if _ENV[node.id] then
        _ENV[node.id].onClick = function()
          self:onNodeClick(node)
        end
      end
    end
  end

  if self.firstSubTab then
    self.firstSubTab:select()
  end
end

function changelogTab:buildVersionWidgets(entry, versionIndex)
  local textWidgets = {}
  local nodes = {}

  for groupIndex, group in ipairs(entry.groups or {}) do
    if group.name then
      table.insert(textWidgets, {1, {type = "label", align = "center", fontSize = 10, text = "^shadow;"..group.name}, 1})
    elseif textWidgets[#textWidgets] == 1 then
      textWidgets[#textWidgets] = nil
    end

    local groupNodes = group.nodes or {}
    local currentRow = {type = "layout", mode = "horizontal", children = {"spacer"}}
    for nodeIndex, node in ipairs(groupNodes) do
      local nodeId = string.format("changelogNode_%s_%s_%s", versionIndex, groupIndex, nodeIndex)
      local baseImage = node.image..borderIdle
      table.insert(currentRow.children, {
        id = nodeId,
        type = "iconButton",
        image = baseImage,
        hoverImage = baseImage.."?brightness=20",
        pressImage = baseImage.."?brightness=-20",
        toolTip = node.toolTip
      })
      table.insert(nodes, {
        id = nodeId,
        text = node.text,
        image = node.image,
        title = node.title or node.toolTip
      })

      if nodeIndex % nodesPerRow == 0 then
        table.insert(currentRow.children, "spacer")
        table.insert(textWidgets, currentRow)
        if nodeIndex ~= #groupNodes then
          currentRow = {type = "layout", mode = "horizontal", children = {"spacer"}}
        end
      elseif nodeIndex ~= #groupNodes then
        table.insert(currentRow.children, 4)
      end
    end

    if #groupNodes % nodesPerRow ~= 0 then
      table.insert(currentRow.children, "spacer")
      table.insert(textWidgets, currentRow)
    end
    table.insert(textWidgets, 1)
  end

  if textWidgets[#textWidgets] == 1 then
    textWidgets[#textWidgets] = nil
  end

  return textWidgets, nodes
end

function changelogTab:onNodeClick(node)
  if self.selectedNode and self.selectedNode.id == node.id then
    self:clearSelection()
    menu.resetInfoPanel()
    return
  end

  self:clearSelection()
  self.selectedNode = {id = node.id, image = node.image}
  setNodeImages(_ENV[node.id], node.image, borderSelected)

  if menu.tabs.skills then
    menu.tabs.skills:clearSelection()
  end

  unlockPanel:setVisible(false)
  infoPanel:setVisible(false)
  if effectsStatsPanel then effectsStatsPanel:setVisible(false) end

  descriptionTitle:setText("^shadow;"..node.title)
  descriptionIcon:setFile(node.image)
  descriptionIcon:queueRedraw()
  descriptionText:setText(node.text)
  descriptionWidget:clearChildren()
end

function changelogTab:clearSelection()
  if self.selectedNode and _ENV[self.selectedNode.id] then
    setNodeImages(_ENV[self.selectedNode.id], self.selectedNode.image, borderIdle)
  end
  self.selectedNode = nil
end

function changelogTab:onEnter()
  if self.firstSubTab then
    self.firstSubTab:select()
    self.firstSubTab.contents:setVisible(true)
  end
end

function changelogTab:onLeave()
  self:clearSelection()
end

menu.tabs.changelog = changelogTab
