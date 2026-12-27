-- Tooltip.lua: "Warrior Fury ... BiS" lines on every item tooltip.
local _, ns = ...

local COLORS = { ok = { 0.2, 1, 0.2 }, alt = { 1, 0.82, 0 } }
local cache = {}

function ns.ClassName(class)
	return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
end

function ns.ClassColor(class)
	local color = RAID_CLASS_COLORS[class]
	if color then return color.r, color.g, color.b end
	return 1, 1, 1
end

-- Specs of one class with the same rank share a line: "Mage Arcane, Fire ... BiS"
local function Lines(itemID)
	if cache[itemID] then return cache[itemID] end
	local lines, byKey = {}, {}
	for _, want in ipairs(ns.WhoWants(itemID)) do
		local text = ns.RankText(want)
		local key = want.class .. text
		if byKey[key] then
			byKey[key].specs = byKey[key].specs .. ", " .. want.spec
		else
			byKey[key] = { class = want.class, specs = want.spec, text = text, rank = want.rank }
			lines[#lines + 1] = byKey[key]
		end
	end
	cache[itemID] = lines
	return lines
end
ns.TooltipLines = Lines

local function OnItemTooltip(tooltip, data)
	local id = data and data.id
	if not id or (issecretvalue and issecretvalue(id)) then return end
	if not tooltip.AddDoubleLine or tooltip:IsForbidden() then return end
	local lines = Lines(id)
	if #lines == 0 then return end
	tooltip:AddLine("OXM " .. ns.PhaseName, 1, 0.55, 0.1)
	for _, line in ipairs(lines) do
		local r, g, b = ns.ClassColor(line.class)
		local color = line.rank == 0 and COLORS.ok or COLORS.alt
		tooltip:AddDoubleLine(ns.ClassName(line.class) .. " " .. line.specs, line.text, r, g, b,
			color[1], color[2], color[3])
	end
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
