-- Shared util script.
local helpers = {}

function helpers.isAdmin(starPounds)
  return player.isAdmin() or starPounds.hasOption("admin") or false
end

function helpers.setButtonImage(targetWidget, baseImage, crop)
  targetWidget:setImage(baseImage, baseImage, baseImage..(crop or ""))
end
-- Small optimisation. Doesn't redraw the label if the text is the same.
function helpers.setLabelText(label, text)
  if not label then return end
  local formatted = metagui.formatText(text)
  if label.text == formatted then return end
  if label.size and label.size[1] > 0 then
    label.text = formatted
    label:queueRedraw()
  else
    label:setText(text)
  end
end
-- Updates a widget without making the whole window update.
function helpers.updateGeometry(targetWidget)
  if not targetWidget then return end
  if targetWidget.size and targetWidget.size[1] > 0 and targetWidget.size[2] > 0 then
    targetWidget:updateGeometry(true)
    targetWidget:applyGeometry()
  else
    targetWidget:queueGeometryUpdate()
  end
end
-- Same as the normal setVisible, but doesn't trigger the whole window to be redrawn if skipRedraw is true.
function helpers.setVisible(targetWidget, visible, skipRedraw)
  visible = not not visible
  if targetWidget.visible == visible then return false end
  if not skipRedraw then
    targetWidget:setVisible(visible)
    return true
  end
  targetWidget.visible = visible
  if not visible then
    targetWidget:applyGeometry()
    for _, child in pairs(targetWidget.children or {}) do
      if child.applyGeometry then child:applyGeometry() end
    end
  end
  return true
end
-- Skip preferredSize checks on hidden widgets.
function helpers.skipHiddenSize(targetWidget)
  if not targetWidget then return end
  targetWidget.preferredSize = util.wrapFunction(targetWidget.preferredSize, function(preferredSize, self, width)
    if not self.visible then return {0, 0} end
    return preferredSize(self, width)
  end)
end
-- Makes listItems (including tabs) play button hover sounds.
function helpers.addHoverSound(targetWidget)
  if not targetWidget then return end
  targetWidget.onMouseEnter = util.wrapFunction(targetWidget.onMouseEnter, function(onMouseEnter, self)
    onMouseEnter(self)
    if theme and theme.onButtonHover then
      theme.onButtonHover(self)
    end
  end)
end

function helpers.configParameter(item, keyName, defaultValue)
  if item.parameters and item.parameters[keyName] ~= nil then
    return item.parameters[keyName]
  end
  local itemConfig = root.itemConfig(item)
  if itemConfig and itemConfig.config and itemConfig.config[keyName] ~= nil then
    return itemConfig.config[keyName]
  end
  return defaultValue
end

function helpers.replaceInData(data, keyName, value, replaceValue)
  if type(data) ~= "table" then return end
  for k, v in pairs(data) do
    if (k == keyName or keyName == nil) and (v == value or value == nil) then
      data[k] = replaceValue
    else
      helpers.replaceInData(v, keyName, value, replaceValue)
    end
  end
end

function helpers.titleCase(str)
  if not str or str == "" then return "Default" end
  return (str:gsub("^%l", string.upper):gsub("([_%-%s])(%l)", function(_, ch)
    return " "..ch:upper()
  end))
end

function helpers.stripColourCodes(str)
  return (str or ""):gsub("%^.-;", "")
end
-- Quick a/an helper.
function helpers.articleFor(str)
  local firstChar = helpers.stripColourCodes(str):sub(1, 1)
  return string.find(firstChar, "[AEIOUaeiou]") and "an" or "a"
end

function helpers.getItemIcon(item, fallback)
  local inventoryIcon = helpers.configParameter(item, "inventoryIcon")
  if type(inventoryIcon) == "table" then
    inventoryIcon = inventoryIcon[1] and inventoryIcon[1].image
  end
  if type(inventoryIcon) == "string" and inventoryIcon ~= "" then
    if inventoryIcon:sub(1, 1) == "/" then
      return inventoryIcon
    end
    return root.itemConfig(item).directory..inventoryIcon
  end
  return fallback
end

function helpers.trimNumber(value, decimals)
  return string.format("%."..(decimals or 2).."f", value or 0):gsub("%.?0+$", "")
end

function helpers.formatWeight(starPounds, weight)
  local unitKey = starPounds.getOption("weightUnit") or "metric"
  local unit = starPounds.settings.units[unitKey]
  local converted = (weight or 0) * unit[2]
  local formatted
  if math.abs(converted) >= 1000 and unitKey ~= "cow" then
    formatted = tostring(math.round(converted))
  else
    formatted = helpers.trimNumber(converted, unitKey == "cow" and 2 or 1)
  end
  return string.format("%s%s", formatted, unit[1])
end

function helpers.formatTime(seconds)
  local total = math.ceil(seconds)
  local minutes = math.floor(total/60)
  local remainder = total % 60
  return string.format("%d:%02d", minutes, remainder)
end

function helpers.formatStatNumber(modStat, value)
  if modStat.flat then
    return helpers.trimNumber(value or 0, 2)
  end
  return helpers.trimNumber((value or 0) * 100, 1).."%"
end

function helpers.formatStatDelta(modStat, delta)
  local isPositive = (modStat.negative and delta < 0) or (not modStat.negative and delta > 0)
  local sign = delta >= 0 and "+" or "-"
  local amount = modStat.flat
    and helpers.trimNumber(math.abs(delta), 2)
    or (helpers.trimNumber(math.abs(delta) * 100, 1).."%")
  return string.format("%s%s%s^reset;", isPositive and "^green;" or "^red;", sign, amount)
end

function helpers.formatStatMult(modStat, mult)
  local colour = "^gray;"
  if math.abs(mult - 1) >= 0.0005 then
    local isPositive = (modStat.negative and mult < 1) or (not modStat.negative and mult > 1)
    colour = isPositive and "^green;" or "^red;"
  end
  return string.format("%s%sx^reset;", colour, helpers.trimNumber(mult, 2))
end

function helpers.formatStatSource(label, modStat, bonus, mult, override, isAccessory)
  local parts = {}
  if isAccessory then
    if math.abs(bonus or 0) >= 0.0005 then
      local isPositive = (modStat.negative and bonus < 0) or (not modStat.negative and bonus > 0)
      local sign = bonus >= 0 and "+" or "-"
      parts[#parts + 1] = string.format("%s%s%s%%^reset;", isPositive and "^green;" or "^red;", sign, helpers.trimNumber(math.abs(bonus) * 100, 1))
    end
  elseif math.abs(bonus or 0) >= 0.0005 then
    parts[#parts + 1] = helpers.formatStatDelta(modStat, bonus)
  end
  if mult and math.abs(mult - 1) >= 0.0005 then
    parts[#parts + 1] = helpers.formatStatMult(modStat, mult)
  end
  if override ~= nil then
    parts[#parts + 1] = string.format("^yellow;%s^reset;", helpers.formatStatNumber(modStat, override))
  end
  if #parts == 0 then return nil end
  return string.format("^gray;- %s: ^reset;%s", label, table.concat(parts, "^gray;, ^reset;"))
end

function helpers.formatStatOperation(modStat, op, amount)
  if op == "mult" then
    local isNegative = (modStat.negative and amount > 1) or (not modStat.negative and amount < 1)
    local displayAmount = modStat.invertDescriptor and (1/amount) or amount
    return string.format("%s%sx", isNegative and "^red;" or "^green;", helpers.trimNumber(displayAmount, 2))
  end
  local isNegative = (modStat.negative and amount > 0) or (not modStat.negative and amount < 0)
  if op == "sub" then isNegative = not isNegative end
  local sign = ((not modStat.invertDescriptor and op == "add") or (modStat.invertDescriptor and op == "sub")) and "+" or "-"
  local displayAmount = modStat.flat and amount or (amount * 100)
  return string.format("%s%s%s%s", isNegative and "^red;" or "^green;", sign, helpers.trimNumber(displayAmount, 2), modStat.flat and "" or "%")
end

function helpers.formatAccessoryStatValue(modStat, amount)
  amount = amount or 0
  local isNegative = (modStat.negative and amount > 0) or (not modStat.negative and amount < 0)
  local sign = ((not modStat.invertDescriptor and amount >= 0) or (modStat.invertDescriptor and amount < 0)) and "+" or "-"
  local displayAmount = math.abs(modStat.flat and amount or (amount * 100))
  return string.format("%s%s%s%s", isNegative and "^red;" or "^green;", sign, helpers.trimNumber(displayAmount, 2), modStat.flat and "" or "%")
end

function helpers.formatOptionStatLine(starPounds, stat)
  local modStat = starPounds.moduleFunc("stats", "getRaw", stat[1])
  local op, amount = stat[2], stat[3]
  local statString = ""
  if op == "mult" then
    local isNegative = (modStat.negative and amount > 1) or (not modStat.negative and amount < 1)
    local displayAmount = modStat.invertDescriptor and (1/amount) or amount
    statString = string.format("%s%s %sx", amount > 1 and "increased to" or "decreased to", isNegative and "^red;" or "^green;", helpers.trimNumber(displayAmount, 2))
  elseif op ~= "override" then
    local isNegative = (modStat.negative and amount > 0) or (not modStat.negative and amount < 0)
    if op == "sub" then isNegative = not isNegative end
    local verb = ((not modStat.invertDescriptor and op == "add") or (modStat.invertDescriptor and op == "sub")) and "increased by" or "decreased by"
    local displayAmount = modStat.flat and amount or (amount * 100)
    statString = string.format("%s%s %s%s", verb, isNegative and "^red;" or "^green;", helpers.trimNumber(displayAmount, 2), modStat.flat and "" or "%")
  end
  local statColour = modStat.colour and ("^#"..modStat.colour.."aa;") or ""
  return string.format("%s%s ^gray;%s", statColour, modStat.pretty, statString)
end

function helpers.generateStatString(starPounds, stats)
  if not stats then return "" end
  local lines = {}
  for _, stat in ipairs(stats) do
    local modStat = starPounds.moduleFunc("stats", "getRaw", stat[1])
    local valueString = helpers.formatStatOperation(modStat, stat[2], stat[3])
    local statColour = modStat.colour and ("^#"..modStat.colour..";") or ""
    lines[#lines + 1] = string.format("%s %s%s", valueString, statColour, modStat.pretty)
  end
  if #lines == 0 then return "" end
  return "\n"..table.concat(lines, "\n")
end

function helpers.formatPercentChange(delta, negative)
  local percent = math.round(delta * 100)
  local positive = negative and (percent < 0) or (percent > 0)
  return string.format("%s%s%s%%^reset;", positive and "^green;" or "^red;", percent > 0 and "+" or "", percent)
end

helpers.effectTypeColours = {
  negative = "^red;",
  neutral = "^lightgray;",
  positive = "^green;",
  special = "^yellow;",
  unique = "^yellow;",
  rare = "^yellow;"
}

function helpers.effectTypeColour(effectType)
  return helpers.effectTypeColours[effectType] or "^lightgray;"
end

helpers.ancientText = {
  a="", b="", c="", d="", e="", f="", g="", h="", i="",
  j="", k="", l="", m="", n="", o="", p="", q="", r="",
  s="", t="", u="", v="", w="", x="", y="", z=""
}

function helpers.toAncientText(str)
  return (helpers.stripColourCodes(str):lower():gsub("[a-z]", helpers.ancientText))
end

function helpers.round(num, numDecimalPlaces)
  local format = string.format("%%.%df", numDecimalPlaces or 0)
  return tonumber(string.format(format, num))
end

menu.helpers = helpers
-- Global for descriptionWidgets.
configParameter = helpers.configParameter
