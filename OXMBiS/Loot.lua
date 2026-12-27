-- Loot.lua: how many pieces a player has had, from RCLootCouncil's history and from The Barrow Deeps.
-- An addon can't read OXM or the Armory, so Barrow Deeps pieces are the sum of
--   1. the OXM import (/oxm), which OXM fills from the Armory
--   2. gear we have seen the player wear (Specs.lua inspects the group), remembered between sessions
--   3. RCLootCouncil's history, for Barrow Deeps items given out with it
local _, ns = ...

local EMPTY = {}
local imported = { date = "", players = {} }

local isBarrow, piecesOf = {}, {}
for _, id in ipairs(ns.BarrowItems) do
	isBarrow[id] = true
	local token = ns.Tokens[id]
	if token then
		piecesOf[id] = {}
		for _, pieces in pairs(token) do
			for _, piece in ipairs(pieces) do
				isBarrow[piece] = true
				piecesOf[id][piece] = true
			end
		end
	end
end

local function DB()
	OXMBiSDB = OXMBiSDB or {}
	OXMBiSDB.seen = OXMBiSDB.seen or {}
	return OXMBiSDB
end

local function Changed()
	if ns.OnSpecsChanged then ns.OnSpecsChanged() end
end

--- @return table? { date, players = { [name] = { spec, items = { id, ... } } } }, number? players
function ns.ParseImport(text)
	local date, body = (text or ""):match("^%s*OXM1;(%d+%-%d+%-%d+);(.*;)END%s*$")
	if not date then return nil end
	local players, count = {}, 0
	for name, spec, ids in body:gmatch("([^:;]+):([^:;]*):([%d,]*);") do
		local items = {}
		for id in ids:gmatch("%d+") do items[#items + 1] = tonumber(id) end
		players[name] = { spec = spec == "BeastMastery" and "Beast Mastery" or spec, items = items }
		count = count + 1
	end
	if count == 0 then return nil end
	return { date = date, players = players }, count
end

--- What one import has that the one before it did not.
--- @return table { from, to, count, { name, spec, oldSpec, items = { id, ... } }..., joined = { name, ... } }
local function Compare(old, new)
	local out = { from = old.date, to = new.date, count = 0, joined = {} }
	for name, player in pairs(new.players) do
		local before = old.players[name]
		if not before then
			-- Everything they own would look new, so only say that they were added.
			out.joined[#out.joined + 1] = name
		else
			local had, items = {}, {}
			for _, id in ipairs(before.items) do had[id] = true end
			for _, id in ipairs(player.items) do
				if not had[id] then items[#items + 1] = id end
			end
			if #items > 0 then
				out[#out + 1] = {
					name = name, spec = player.spec, items = items,
					oldSpec = before.spec ~= player.spec and before.spec or nil,
				}
				out.count = out.count + #items
			end
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	table.sort(out.joined)
	return out
end

--- Take a pasted import into use and save it.
--- @return number? players, string? date, table? news: as Compare. nil if the text is not an import.
function ns.Import(text)
	local result, count = ns.ParseImport(text)
	if not result then return nil end
	local news = Compare(imported, result)
	-- Importing the same thing twice must not wipe the last real news.
	if news.count > 0 or #news.joined > 0 then DB().news = news end
	DB().import = text
	imported = result
	Changed()
	return count, result.date, news
end

function ns.LoadImport()
	local shipped, saved = ns.ParseImport(ns.PlayerSnapshot), ns.ParseImport(DB().import)
	imported = saved and (not shipped or saved.date >= shipped.date) and saved or shipped or imported
end

function ns.ImportDate() return imported.date end

--- The spec OXM has for a player, for when nobody in game has told us.
function ns.ImportedSpec(name)
	local player = imported.players[name]
	return player and player.spec ~= "" and player.spec or nil
end

--- Remember the Barrow Deeps pieces in some worn gear.
function ns.SeeGear(name, ids)
	local seen, new = DB().seen, false
	if not seen[name] then
		seen[name] = {}
		new = true
	end
	for _, id in ipairs(ids) do
		if isBarrow[id] and not seen[name][id] then
			seen[name][id] = true
			new = true
		end
	end
	if new then Changed() end
end

local function History(name)
	local RC = _G.RCLootCouncil
	local db = RC and RC.GetHistoryDB and RC:GetHistoryDB()
	return db and db[name] or EMPTY
end

-- A piece is BiS when OXM says so, or when the player answered BiS for it in RCLootCouncil.
-- "claimed" marks the second kind when OXM does not agree.
local function Finish(out, class, spec)
	out.bis, out.claimed = 0, 0
	out.known = class ~= nil and spec ~= nil and ns.HasList(class, spec)
	for _, item in ipairs(out) do
		item.entry = out.known and ns.Rank(item.id, class, spec) or nil
		local listed = item.entry ~= nil and item.entry.rank == 0
		local answered = item.response ~= nil and ns.AnswerKind(item.response) == "BIS"
		item.isBis = listed or answered
		item.claimed = out.known and answered and not listed
		if item.isBis then out.bis = out.bis + 1 end
		if item.claimed then out.claimed = out.claimed + 1 end
	end
	return out
end

--- Everything awarded in RCLootCouncil, newest first. Banking, disenchant and other award reasons are left out.
--- @return table { { id, link, response, date, entry }, ..., bis = number, known = boolean }
function ns.HistoryLoot(name, class, spec)
	local out, history = {}, History(name)
	for i = #history, 1, -1 do
		local won = history[i]
		local id = won.lootWon and C_Item.GetItemInfoInstant(won.lootWon)
		if id and not won.isAwardReason then
			out[#out + 1] = { id = id, link = won.lootWon, response = won.response, date = won.date }
		end
	end
	return Finish(out, class, spec)
end

--- Barrow Deeps pieces the player owns, each counted once.
--- @return table as ns.HistoryLoot, plus noData when we know nothing at all about the player
function ns.BarrowLoot(name, class, spec)
	local out, has = {}, {}
	local function Add(id, response)
		if not isBarrow[id] then return end
		if not has[id] then
			has[id] = { id = id }
			out[#out + 1] = has[id]
		end
		has[id].response = response or has[id].response
	end
	local player, seen = imported.players[name], DB().seen[name]
	for _, id in ipairs(player and player.items or EMPTY) do Add(id) end
	for id in pairs(seen or EMPTY) do Add(id) end
	for _, won in ipairs(History(name)) do
		local id = won.lootWon and not won.isAwardReason and C_Item.GetItemInfoInstant(won.lootWon)
		if id then
			-- A token that has been handed in is already counted as its piece.
			local handedIn
			for piece in pairs(piecesOf[id] or EMPTY) do handedIn = handedIn or has[piece] and piece end
			Add(handedIn or id, won.response)
		end
	end
	table.sort(out, function(a, b) return a.id < b.id end)
	-- OXM only tracks pieces on its lists, so an empty answer for a spec without a list says nothing.
	local tracked = player and ns.HasList(class or "", player.spec) or false
	out.noData = not tracked and not seen and #out == 0
	return Finish(out, class, spec)
end

-- OXM's export has no class, and three spec names belong to two classes each. RCLootCouncil's history knows it,
-- otherwise it is the class whose list has the most of what the player owns.
local function ClassOf(name, spec)
	local won = History(name)[1]
	if won and won.class and ns.HasList(won.class, spec) then return won.class end
	local best, most, tie
	for class in pairs(ns.ClassSpecs) do
		if ns.HasList(class, spec) then
			local hits = 0
			for _, id in ipairs(imported.players[name] and imported.players[name].items or EMPTY) do
				if ns.Rank(id, class, spec) then hits = hits + 1 end
			end
			if not best or hits > most then
				best, most, tie = class, hits, false
			elseif hits == most then
				tie = true
			end
		end
	end
	return not tie and best or nil
end

--- The news as chat lines, one per player.
function ns.NewsLines(news)
	local lines = {}
	if news.count == 0 and #news.joined == 0 then
		lines[1] = ("Nothing new on OXM since the last import (%s)."):format(news.from)
		return lines
	end
	lines[1] = ("%d new pieces on OXM, %s to %s:"):format(news.count, news.from, news.to)
	for _, player in ipairs(news) do
		local class, parts = ClassOf(player.name, player.spec), {}
		for _, id in ipairs(player.items) do
			local _, link = C_Item.GetItemInfo(id)
			local entry = class and ns.Rank(id, class, player.spec)
			parts[#parts + 1] = (link or "item " .. id)
				.. (entry and (entry.rank == 0 and " |cff33ff33" or " |cffffd100") .. ns.RankText(entry) .. "|r" or "")
				.. (isBarrow[id] and " |cff999999Barrow|r" or "")
		end
		local color = class and RAID_CLASS_COLORS[class]
		local name = color and color.colorStr and ("|c%s%s|r"):format(color.colorStr, player.name) or player.name
		-- Another spec means another list on OXM, which can bring up pieces they have had for long.
		local switched = player.oldSpec and (" |cffff9933(%s, was %s: may be old pieces)|r"):format(player.spec, player.oldSpec) or ""
		lines[#lines + 1] = name .. switched .. ": " .. table.concat(parts, ", ")
	end
	if #news.joined > 0 then
		lines[#lines + 1] = "New players on OXM: " .. table.concat(news.joined, ", ")
	end
	return lines
end

-- Item links have to be loaded from the server first. Wait for them, but not for more than about 3 seconds.
local function PrintNews(news, try)
	local missing = false
	for _, player in ipairs(news) do
		for _, id in ipairs(player.items) do
			if not C_Item.GetItemInfo(id) then
				missing = true
				C_Item.RequestLoadItemDataByID(id)
			end
		end
	end
	if missing and (try or 0) < 6 then
		C_Timer.After(0.5, function() PrintNews(news, (try or 0) + 1) end)
		return
	end
	for _, line in ipairs(ns.NewsLines(news)) do print("|cffff8c1aOXM:|r " .. line) end
end

-- /oxm: a window to paste a new import in. /oxm new: print the latest news again.
local window
local function CreateWindow()
	local frame = CreateFrame("Frame", "OXMBiSImport", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(460, 300)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	tinsert(UISpecialFrames, "OXMBiSImport")

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("TOP", 0, -6)
	title:SetText("OXM BiS - import")
	frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.status:SetPoint("TOPLEFT", 16, -34)
	frame.status:SetPoint("TOPRIGHT", -16, -34)
	frame.status:SetJustifyH("LEFT")

	local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 16, -66)
	scroll:SetPoint("BOTTOMRIGHT", -36, 44)
	local box = CreateFrame("EditBox", nil, scroll)
	box:SetMultiLine(true)
	box:SetMaxLetters(0)
	box:SetAutoFocus(false)
	box:SetFontObject("ChatFontSmall")
	box:SetSize(400, 180)
	box:SetScript("OnEscapePressed", function() frame:Hide() end)
	scroll:SetScrollChild(box)
	frame.box = box

	local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	button:SetSize(120, 24)
	button:SetPoint("BOTTOM", 0, 12)
	button:SetText("Import")
	button:SetScript("OnClick", function()
		local count, date, news = ns.Import(box:GetText())
		if count then
			frame.status:SetText(("|cff33ff33Imported %d players from OXM, %s.|r %d new pieces, listed in chat. /oxm new shows the list again."):format(count, date, news.count))
			PrintNews(news)
			box:SetText("")
			box:ClearFocus()
		else
			frame.status:SetText("|cffff4040That is not a complete OXM export. Copy all of it and try again.|r")
		end
	end)
	return frame
end

SLASH_OXMBIS1 = "/oxm"
SlashCmdList.OXMBIS = function(text)
	if (text or ""):lower():match("^%s*(%a*)") == "new" then
		local news = DB().news
		if news then PrintNews(news) else print("|cffff8c1aOXM:|r Nothing to show yet. Import with /oxm first.") end
		return
	end
	window = window or CreateWindow()
	window.status:SetText("Paste the text from the OXM bookmark (Ctrl+V) and press Import. In use now: " .. imported.date)
	window:Show()
	window.box:SetFocus()
end
