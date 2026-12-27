-- Specs.lua: finds out what everyone in the group is specced as.
-- Forever has one spec ID per class, so the real spec is the talent tree with the most points. We get it from
--   1. LibSpecialization, which BigWigs and EllesmereUI users share automatically
--   2. our own talents, for ourselves
--   3. inspecting group members, one at a time and out of combat. This also reads their gear (Loot.lua)
--   4. the OXM import, until one of the others has answered
local _, ns = ...

local TREE_SPEC = {
	[11582] = "Arcane", [11594] = "Fire", [11601] = "Frost",
	[11328] = "Balance", [11347] = "Feral", [11340] = "Restoration",
	[11372] = "Beast Mastery", [11371] = "Marksmanship", [11370] = "Survival",
	[11486] = "Holy", [11541] = "Protection", [11559] = "Retribution",
	[11608] = "Discipline", [11615] = "Holy", [11622] = "Shadow",
	[11580] = "Assassination", [11573] = "Combat", [11572] = "Subtlety",
	[11326] = "Elemental", [11363] = "Enhancement", [11362] = "Restoration",
	[11629] = "Affliction", [11636] = "Demonology", [11637] = "Destruction",
	[11650] = "Arms", [11657] = "Fury", [11670] = "Protection",
}
local FERAL_TREE = 11347
local CAT_NODE = 104945 -- Shredding Attacks: three points means cat, same test as LibSpecialization
local CAT_POINTS = 3

local INSPECT_EVERY = 3     -- seconds between looking for someone to inspect
local ASK_AGAIN = 60        -- seconds before the same player is asked again
local INSPECT_VALID = 1200  -- seconds an inspected spec is trusted

local specs = {}  -- [name] = { spec, source = "shared"|"inspect", at }
local asked = {}  -- [guid] = time
local geared = {} -- [name] = time we last read their worn gear

local function IsSecret(value) return issecretvalue and issecretvalue(value) or false end

--- Forever names are "First Last"; drop a realm if there is one.
local function CleanName(name)
	if not name or IsSecret(name) then return nil end
	return (name:match("^([^%-]+)"))
end

local function UnitFullName(unit)
	local first, last = UnitName(unit)
	if not first or IsSecret(first) or IsSecret(last) then return nil end
	if last and last ~= "" then first = first .. " " .. last end
	return CleanName(first)
end

local function Remember(name, spec, source)
	if not name or not spec then return end
	local old = specs[name]
	if source == "inspect" and old and old.source == "shared" then return end
	specs[name] = { spec = spec, source = source, at = GetTime() }
	if (not old or old.spec ~= spec) and ns.OnSpecsChanged then ns.OnSpecsChanged() end
end

--- @return string? spec, boolean? fromOXM true when it is only what OXM has, not their talents
function ns.SpecOf(name)
	name = CleanName(name)
	local entry = name and specs[name]
	if entry then return entry.spec end
	local spec = name and ns.ImportedSpec(name)
	return spec, spec and true
end

local function ReadGear(unit, name)
	if not name then return end
	local ids = {}
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		local id = GetInventoryItemID(unit, slot)
		if id and not IsSecret(id) then ids[#ids + 1] = id end
	end
	if #ids == 0 then return end -- not loaded yet
	geared[name] = GetTime()
	ns.SeeGear(name, ids)
end

--- The spec of a talent config: ours, or the one being inspected.
function ns.ReadSpec(configID)
	local config = configID and C_Traits.GetConfigInfo(configID)
	local treeID = config and config.treeIDs and config.treeIDs[1]
	if not treeID then return nil end
	local groupIDs = {}
	for _, group in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(treeID) or {}) do
		if TREE_SPEC[group.groupID] then groupIDs[#groupIDs + 1] = group.groupID end
	end
	if #groupIDs == 0 then return nil end
	local best, most = nil, 0
	for _, info in ipairs(C_Traits.GetGroupCurrencyInfo(configID, groupIDs) or {}) do
		local currency = info.currencyInfos and info.currencyInfos[1]
		local spent = currency and currency.spent or 0
		if spent > most then best, most = info.traitNodeGroupID, spent end
	end
	if best == FERAL_TREE then
		local node = C_Traits.GetNodeInfo(configID, CAT_NODE)
		return node and node.ranksPurchased == CAT_POINTS and "Feral" or "Guardian"
	end
	return TREE_SPEC[best]
end

local function ReadOwn()
	local ok, spec = pcall(ns.ReadSpec, C_ClassTalents.GetActiveConfigID())
	if ok then Remember(UnitFullName("player"), spec, "shared") end
end

local function OnShared(treeID, role, _, name)
	local spec = TREE_SPEC[treeID]
	if treeID == FERAL_TREE and role == "TANK" then spec = "Guardian" end
	Remember(CleanName(name), spec, "shared")
end

local registered
local function RegisterShared()
	if registered or not LibStub then return end
	local lib = LibStub("LibSpecialization", true)
	if not lib then return end
	lib.RegisterGroup(ns, OnShared)
	registered = true
end

local function GroupUnits()
	local units = {}
	local prefix, count = "party", GetNumSubgroupMembers()
	if IsInRaid() then prefix, count = "raid", GetNumGroupMembers() end
	for i = 1, count do units[i] = prefix .. i end
	return units
end

local function NeedsInspect(unit, now)
	if UnitIsUnit(unit, "player") or not UnitIsConnected(unit) then return false end
	local guid, name = UnitGUID(unit), UnitFullName(unit) or ""
	local entry, gearAt = specs[name], geared[name]
	if not guid or IsSecret(guid) then return false end
	local knowSpec = entry and (entry.source == "shared" or now - entry.at < INSPECT_VALID)
	if knowSpec and gearAt and now - gearAt < INSPECT_VALID then return false end
	if asked[guid] and now - asked[guid] < ASK_AGAIN then return false end
	return CanInspect(unit) and CheckInteractDistance(unit, 1)
end

local function InspectNext()
	if not IsInGroup() or InCombatLockdown() then return end
	if InspectFrame and InspectFrame:IsShown() then return end -- don't swap out the player someone is looking at
	local now = GetTime()
	for _, unit in ipairs(GroupUnits()) do
		if NeedsInspect(unit, now) then
			asked[UnitGUID(unit)] = now
			NotifyInspect(unit)
			return
		end
	end
end

local function OnInspectReady(guid)
	if not guid or IsSecret(guid) then return end
	for _, unit in ipairs(GroupUnits()) do
		local unitGUID = UnitGUID(unit)
		if unitGUID and not IsSecret(unitGUID) and unitGUID == guid then
			ReadGear(unit, UnitFullName(unit))
			if not (C_Traits.HasValidInspectData and C_Traits.HasValidInspectData()) then return end
			local ok, spec = pcall(ns.ReadSpec, Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID)
			if ok then Remember(UnitFullName(unit), spec, "inspect") end
			return
		end
	end
end

RegisterShared()

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("TRAIT_CONFIG_UPDATED")
events:RegisterEvent("INSPECT_READY")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:SetScript("OnEvent", function(_, event, arg)
	if event == "INSPECT_READY" then return OnInspectReady(arg) end
	if event == "PLAYER_LOGIN" then
		ns.LoadImport()
		RegisterShared()
		C_Timer.NewTicker(INSPECT_EVERY, InspectNext)
	end
	ReadGear("player", UnitFullName("player"))
	if event ~= "PLAYER_EQUIPMENT_CHANGED" then ReadOwn() end
end)
