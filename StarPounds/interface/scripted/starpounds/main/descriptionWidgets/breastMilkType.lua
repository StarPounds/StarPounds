local milkTypes = {
  {
    liquid = "milk",
    name = "Milk",
    colour = "^white;",
    icon = "breastMilk",
    toolTip = "Produce milk."
  },
  {
    liquid = "starpoundschocolateliquid",
    name = "Chocolate",
    colour = "^#c7884e;",
    skill = "breastChocolate",
    toolTip = "Produce ^#c7884e;chocolate milk^reset;."
  },
  {
    liquid = "bees_liquidhoney",
    name = "Honey",
    colour = "^yellow;",
    skill = "breastHoney",
    toolTip = "Produce ^yellow;honey^reset;."
  }
}

local function getStarPounds()
  return (menu and menu.starPounds) or getmetatable "".starPounds
end

local function getMilkType()
  local starPounds = getStarPounds()
  local breastData = starPounds.moduleFunc("data", "get", "breasts")
  local breasts = (breastData and breastData.type) and breastData or starPounds.moduleFunc("breasts", "get")
  return (breasts and breasts.type) or "milk"
end

local function hasMilkType(option)
  return not option.skill or (getStarPounds().moduleFunc("skills", "unlockedLevel", option.skill) or 0) > 0
end

local function skillPretty(skillName)
  local skillConfig = menu and menu.tabs and menu.tabs.skills and menu.tabs.skills.all and menu.tabs.skills.all[skillName]
  return (skillConfig and skillConfig.pretty) or skillName
end

local function center(child, width, height)
  return {
    type = "layout",
    mode = "horizontal",
    size = {width, height},
    expandMode = {0, 0},
    spacing = 0,
    children = {
      "spacer",
      {
        type = "layout",
        mode = "vertical",
        expandMode = {0, 1},
        spacing = 0,
        children = {"spacer", child, "spacer"}
      },
      "spacer"
    }
  }
end

descriptionFunctions.breastMilkType = descriptionFunctions.breastMilkType or function(containerWidget)
  local starPounds = getStarPounds()
  local currentMilkType = getMilkType()
  -- Only show 3 rows of milk types, scrollable for the rest.
  local height = 16
  local spacing = 1
  local visibleRows = 3
  local scrollHeight = visibleRows * height + (visibleRows - 1) * spacing

  local milkLayouts = {}
  local checkboxes = {}

  for _, option in ipairs(milkTypes) do
    local unlocked = hasMilkType(option)
    local layout = {
      type = "layout",
      mode = "horizontal",
      expandMode = {1, 0},
      spacing = 2,
      children = {
        center(unlocked and {
          id = "milkTypeCheck_"..option.liquid,
          type = "checkBox",
          radioGroup = "breastMilkType",
          value = option.liquid,
          checked = currentMilkType == option.liquid,
          toolTip = option.toolTip
        } or {
          type = "image",
          noAutoCrop = true,
          file = "descriptionWidgets/breastMilkTypeLocked.png"
        }, 12, height),
        {
          type = "image",
          noAutoCrop = true,
          file = string.format("icons/skills/%s.png%s", (option.skill or option.icon), unlocked and "" or "?multiply=8888")
        },
        {
          type = "layout",
          mode = "vertical",
          expandMode = {1, 1},
          spacing = 0,
          children = {
            "spacer",
            {
              type = "label",
              align = "left",
              expandMode = {1, 0},
              text = unlocked and string.format("%s%s^reset;", option.colour or "", option.name) or ("^gray;"..option.name)
            },
            "spacer"
          }
        }
      }
    }

    if not unlocked then
      local skillName = skillPretty(option.skill)
      layout = {
        type = "layout",
        mode = "stack",
        expandMode = {1, 0},
        children = {
          layout,
          {
            id = "milkTypeLocked_"..option.liquid,
            type = "iconButton",
            size = {12, height},
            expandMode = {1, 1},
            toolTip = string.format("^red;Locked^reset;\n^gray;Requires %s%s^gray;.", option.colour, skillName)
          }
        }
      }
    end

    milkLayouts[#milkLayouts + 1] = layout
  end

  containerWidget:addChild({
    type = "panel",
    style = "concave",
    mode = "vertical",
    expandMode = {1, 0},
    spacing = 1,
    children = {
      {
        type = "label",
        align = "center",
        expandMode = {1, 0},
        text = "Milk Type"
      },
      {
        type = "scrollArea",
        id = "breastMilkTypeScroll",
        expandMode = {1, 0},
        children = {
          {
            type = "layout",
            mode = "vertical",
            expandMode = {1, 0},
            spacing = spacing,
            children = milkLayouts
          }
        }
      }
    }
  })

  local scrollArea = _ENV["breastMilkTypeScroll"]
  if scrollArea then
    function scrollArea:preferredSize()
      return {0, scrollHeight}
    end
  end

  local function updateCheckboxes()
    local currentType = getMilkType()
    local activeWidget
    for _, entry in ipairs(checkboxes) do
      if currentType == entry.option.liquid then
        activeWidget = entry.widget
      else
        entry.widget:setChecked(false)
      end
    end
    if activeWidget then activeWidget:setChecked(true) end
  end

  local function selectMilkType(option)
    if not starPounds.isEnabled() then
      widget.playSound("/sfx/interface/clickon_error.ogg")
      return updateCheckboxes()
    end
    starPounds.moduleFunc("breasts", "setMilkType", option.liquid)
    if option.skill and (starPounds.moduleFunc("skills", "unlockedLevel", "breastMilk") or 0) == 0 then
      starPounds.moduleFunc("skills", "upgrade", "breastMilk")
      if menu and menu.tabs and menu.tabs.skills then
        menu.tabs.skills:checkSkills()
        menu.tabs.skills:updateSelectedSkill()
      end
    end
    updateCheckboxes()
  end

  for _, option in ipairs(milkTypes) do
    if hasMilkType(option) then
      local checkWidget = _ENV["milkTypeCheck_"..option.liquid]
      if checkWidget then
        checkboxes[#checkboxes + 1] = {option = option, widget = checkWidget}
        checkWidget.onClick = function() selectMilkType(option) end
      end
    else
      local lockButton = _ENV["milkTypeLocked_"..option.liquid]
      if lockButton then
        lockButton.onClick = function() widget.playSound("/sfx/interface/clickon_error.ogg") end
      end
    end
  end

  updateCheckboxes()
end
