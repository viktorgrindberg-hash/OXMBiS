-- Lists.lua: reads the OXM lists and judges a player's loot choice against them. No frames in here.
local _, ns = ...

local ipairs, pairs, tonumber = ipairs, pairs, tonumber

ns.ClassSpecs = {
	DRUID = { "Balance", "Feral", "Guardian", "Restoration" },
	HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
	MAGE = { "Arcane", "Fire", "Frost" },
	PALADIN = { "Holy", "Protection", "Retribution" },
	PRIEST = { "Discipline", "Holy", "Shadow" },
	ROGUE = { "Assassination", "Combat", "Subtlety" },
	SHAMAN = { "Elemental", "Enhancement", "Restoration" },
	WARLOCK = { "Affliction", "Demonology", "Destruction" },
	WARRIOR = { "Arms", "Fury", "Protection" },
}
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- Slots an item can go in, for items that are on none of the lists.
local EQUIP_SLOTS = {
	INVTYPE_HEAD = { 0 }, INVTYPE_NECK = { 1 }, INVTYPE_SHOULDER = { 2 }, INVTYPE_CLOAK = { 3 },
	INVTYPE_CHEST = { 4 }, INVTYPE_ROBE = { 4 }, INVTYPE_WRIST = { 5 }, INVTYPE_HAND = { 6 },
	INVTYPE_WAIST = { 7 }, INVTYPE_LEGS = { 8 }, INVTYPE_FEET = { 9 }, INVTYPE_FINGER = { 10, 11 },
	INVTYPE_TRINKET = { 12, 13 }, INVTYPE_WEAPON = { 14, 15 }, INVTYPE_2HWEAPON = { 14 },
	INVTYPE_WEAPONMAINHAND = { 14 }, INVTYPE_WEAPONOFFHAND = { 15 }, INVTYPE_SHIELD = { 15 },
	INVTYPE_HOLDABLE = { 15 }, INVTYPE_RANGED = { 16 }, INVTYPE_RANGEDRIGHT = { 16 },
	INVTYPE_THROWN = { 16 }, INVTYPE_RELIC = { 16 },
}
local EMPTY = {}

-- lists["DRUID|Feral"] = { items = { [itemID] = { rank, set } }, slots = { [slot] = { bisItemID, ... } } }
-- rank 0 is BiS, 1 is Alt 1 and so on.
local lists, itemSlots = {}, {}

local function AddPiece(list, key, slot, set, id, rank)
	local setName = set == "b" and ns.SetNames[key] or nil
	local old = list.items[id]
	if not old or rank < old.rank then list.items[id] = { rank = rank, set = setName } end
	if rank == 0 then
		list.slots[slot] = list.slots[slot] or {}
		table.insert(list.slots[slot], { id = id, set = setName })
	end
	itemSlots[id] = itemSlots[id] or {}
	itemSlots[id][slot] = true
end

for _, raw in ipairs(ns.RawLists) do
	local key, body = raw:match("^(.-)=(.*)$")
	local list = { items = {}, slots = {} }
	for slot, set, ids in body:gmatch("(%d+)([ab])([%d,]+)") do
		local rank = 0
		for id in ids:gmatch("%d+") do
			id = tonumber(id)
			if id > 0 then AddPiece(list, key, tonumber(slot), set, id, rank) end
			rank = rank + 1
		end
	end
	lists[key] = list
end

function ns.HasList(class, spec) return lists[class .. "|" .. spec] ~= nil end

-- The items a drop stands for: itself, or what the token turns into for that class.
local function Pieces(itemID, class)
	local token = ns.Tokens[itemID]
	if not token then return { itemID } end
	return token[class] or token.ALL or EMPTY
end

--- @return table? { rank, set, id }, or nil when the item is not on that spec's list
function ns.Rank(itemID, class, spec)
	local list = lists[class .. "|" .. spec]
	if not list then return nil end
	local best
	for _, id in ipairs(Pieces(itemID, class)) do
		local entry = list.items[id]
		if entry and (not best or entry.rank < best.rank) then
			best = { rank = entry.rank, set = entry.set, id = id }
		end
	end
	return best
end

function ns.RankText(entry)
	local text = entry.rank == 0 and "BiS" or "Alt " .. entry.rank
	return entry.set and text .. " (" .. entry.set .. ")" or text
end

local function SlotsFor(itemID, class)
	local slots = {}
	for _, id in ipairs(Pieces(itemID, class)) do
		for slot in pairs(itemSlots[id] or EMPTY) do slots[slot] = true end
		if not next(slots) then
			local _, _, _, equipLoc = C_Item.GetItemInfoInstant(id)
			for _, slot in ipairs(EQUIP_SLOTS[equipLoc] or EMPTY) do slots[slot] = true end
		end
	end
	return slots
end

--- The items OXM has as BiS where this drop would go. Main list first, then the side set.
function ns.Expected(itemID, class, spec)
	local list, out, seen = lists[class .. "|" .. spec], {}, {}
	if not list then return out end
	local slots = SlotsFor(itemID, class)
	for _, wantSet in ipairs({ false, true }) do
		for slot = 0, 16 do
			for _, piece in ipairs(slots[slot] and list.slots[slot] or EMPTY) do
				if (piece.set ~= nil) == wantSet and not seen[piece.id] then
					seen[piece.id] = true
					out[#out + 1] = piece
				end
			end
		end
	end
	return out
end

--- Every spec that has the item, best rank first: { class, spec, rank, set }
function ns.WhoWants(itemID)
	local out = {}
	for order, class in ipairs(CLASS_ORDER) do
		for index, spec in ipairs(ns.ClassSpecs[class]) do
			local entry = ns.Rank(itemID, class, spec)
			if entry then
				out[#out + 1] = {
					class = class, spec = spec, rank = entry.rank, set = entry.set,
					sort = entry.rank * 10000 + (entry.set and 1000 or 0) + order * 10 + index,
				}
			end
		end
	end
	table.sort(out, function(a, b) return a.sort < b.sort end)
	return out
end

--- What kind of answer a RCLootCouncil button is, read from its text.
--- @return "BIS"|"NEED"|"UPGRADE"|"OS"|nil
function ns.AnswerKind(text)
	text = " " .. (text or ""):lower():gsub("[^%w]+", " ") .. " "
	if text:find(" os ") or text:find("off ?spec") or text:find("greed") then return "OS" end
	if text:find(" bis ") or text:find("best in slot") then return "BIS" end
	if text:find("up+grade") or text:find(" minor ") then return "UPGRADE" end
	if text:find("main ?spec") or text:find(" need ") or text:find(" ms ") then return "NEED" end
end

local function JudgeSpec(itemID, class, spec, kind)
	if not ns.HasList(class, spec) then return { status = "unknown", text = "No list", noList = true } end
	local entry = ns.Rank(itemID, class, spec)
	local rank = entry and entry.rank
	local result = { spec = spec, entry = entry, text = entry and ns.RankText(entry) or "Not listed" }
	if not kind then
		result.status = "info"
	elseif not entry and kind == "UPGRADE" then
		-- OXM only lists BiS and alts. Plenty of other items are upgrades, so this is not a wrong answer.
		result.status, result.unlisted = "ok", "UPGRADE"
	elseif not entry then
		result.status = "wrong"
	elseif kind == "BIS" then
		result.status = rank == 0 and "ok" or "wrong"
	elseif kind == "UPGRADE" then
		result.status = rank == 0 and "better" or "ok"
	else -- NEED: anything on the list
		result.status = "ok"
	end
	if result.status == "wrong" then result.expected = ns.Expected(itemID, class, spec) end
	return result
end

local function JudgeOffspec(itemID, class, mainSpec)
	local best
	for _, spec in ipairs(ns.ClassSpecs[class]) do
		local entry = spec ~= mainSpec and ns.Rank(itemID, class, spec)
		if entry and (not best or entry.rank < best.entry.rank) then
			best = { status = "ok", spec = spec, entry = entry, text = ns.RankText(entry) .. " " .. spec }
		end
	end
	if best then return best end
	local main = mainSpec and ns.Rank(itemID, class, mainSpec)
	if main then
		-- Clicked OS on something their own main spec has listed.
		return { status = "better", spec = mainSpec, entry = main, text = ns.RankText(main) .. " " .. mainSpec }
	end
	return { status = "ok", text = "Not listed", unlisted = "OS" } -- fine as offspec, just on no list
end

--- Judge one answer.
--- status: "ok" right, "better" the item is worth more than they said, "wrong", "unknown", "info" (no answer to judge)
--- @param spec string? nil when we don't know what the player is specced as
--- @param kind string? from ns.AnswerKind, nil when they have not answered or passed
function ns.Judge(itemID, class, spec, kind)
	local specs = ns.ClassSpecs[class]
	if not specs then return nil end
	if kind == "OS" then return JudgeOffspec(itemID, class, spec) end
	if spec then return JudgeSpec(itemID, class, spec, kind) end

	-- Spec unknown: only give a verdict when it is the same whichever spec they are.
	local first
	for _, name in ipairs(specs) do
		if ns.HasList(class, name) then
			local result = JudgeSpec(itemID, class, name, kind)
			if not first then
				first = result
			elseif first.status ~= result.status or first.text ~= result.text then
				return { status = "unknown", text = "Spec?" }
			end
		end
	end
	if #specs > 0 and first then
		for _, name in ipairs(specs) do
			if not ns.HasList(class, name) then return { status = "unknown", text = "Spec?" } end
		end
		first.spec, first.expected = nil, nil -- the BiS piece differs per spec, so don't point at one
	end
	return first
end
