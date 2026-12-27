-- Column.lua: the OXM, RC loot and Barrow columns in RCLootCouncil's voting frame, added through its own column API.
local _, ns = ...

local RC = _G.RCLootCouncil
if not RC then return end
local VotingFrame = RC:GetModule("RCVotingFrame", true)
if not (VotingFrame and VotingFrame.AddColumn) then
	print("|cffff8c1aOXM BiS:|r this RCLootCouncil version has no column support, so the OXM column is off.")
	return
end

local COLUMN = "oxm"
local WIDTH = 110
local ICON_SIZE = 16
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local NOT_READY = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local WAITING = "Interface\\RaidFrame\\ReadyCheck-Waiting"

local COLORS = {
	ok = { 0.2, 1, 0.2 },
	better = { 1, 0.82, 0 },
	unknown = { 1, 0.82, 0 },
	wrong = { 1, 0.25, 0.25 },
	info = { 0.6, 0.6, 0.6 },
}
local SORT = { wrong = 1, better = 2, unknown = 3, ok = 4, info = 5 }
local EXPLAIN = {
	ok = "Matches OXM",
	better = "Worth more than they answered",
	unknown = "Can't tell",
	wrong = "Does not match OXM",
}

local UNLISTED = {
	UPGRADE = "Can still be an upgrade, OXM only lists BiS and alts",
	OS = "Fine as offspec, but on no OXM list for this class",
}

local function ItemID(link)
	return link and (C_Item.GetItemInfoInstant(link))
end

local function ItemText(id)
	local name, link = C_Item.GetItemInfo(id)
	if link then return link end
	C_Item.RequestLoadItemDataByID(id)
	return name or ("item " .. id)
end

--- The verdict for a candidate on the item being shown.
--- @return table? verdict, string? answer text
local function Verdict(name)
	local session = VotingFrame:GetCurrentSession()
	local item = VotingFrame:GetLootTable()[session]
	local candidate = item and item.candidates and item.candidates[name]
	local itemID = item and ItemID(item.link)
	if not candidate or not itemID then return nil end
	local response = candidate.response
	if response == "AWARDED" then response = candidate.real_response end
	-- Buttons are numbers. Strings are states such as "WAIT", "PASS" and "AUTOPASS", which are nothing to judge.
	local text = type(response) == "number" and RC:GetResponse(item.typeCode or item.equipLoc, response).text or nil
	local spec, fromOXM = ns.SpecOf(name)
	return ns.Judge(itemID, candidate.class, spec, text and ns.AnswerKind(text)), text, candidate.class, spec, itemID, fromOXM
end

local function ShowTooltip(frame, name)
	local verdict, answer, class, spec, itemID, fromOXM = Verdict(name)
	if not verdict then return end
	local expected = verdict.expected
	GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
	if expected and expected[1] then
		GameTooltip:SetHyperlink("item:" .. expected[1].id)
		GameTooltip:AddLine(" ")
	end

	local r, g, b = ns.ClassColor(class)
	GameTooltip:AddLine(("%s - %s %s"):format(name, spec or "unknown spec", ns.ClassName(class)), r, g, b)
	if fromOXM then GameTooltip:AddLine("Spec taken from OXM, talents not read yet", 0.7, 0.7, 0.7) end
	if answer then GameTooltip:AddDoubleLine("Answered", answer, 1, 1, 1, 1, 1, 1) end
	local color = COLORS[verdict.status]
	GameTooltip:AddDoubleLine("OXM says", verdict.text, 1, 1, 1, color[1], color[2], color[3])
	local explain = UNLISTED[verdict.unlisted or ""] or EXPLAIN[verdict.status]
	if explain then GameTooltip:AddLine(explain, color[1], color[2], color[3]) end
	if verdict.noList then GameTooltip:AddLine("OXM has no " .. ns.PhaseName .. " list for this spec.", 0.7, 0.7, 0.7) end

	if expected and #expected > 0 then
		GameTooltip:AddLine("BiS in this slot:", 1, 0.55, 0.1)
		for _, piece in ipairs(expected) do
			GameTooltip:AddDoubleLine(ItemText(piece.id), piece.set or "", 1, 1, 1, 0.7, 0.7, 0.7)
		end
	end

	-- What the item is for the rest of the class: shows an offspec, and covers for an unknown spec.
	local header
	for _, other in ipairs(ns.ClassSpecs[class]) do
		local entry = other ~= spec and ns.Rank(itemID, class, other)
		if entry then
			if not header then
				GameTooltip:AddLine("This item for other " .. ns.ClassName(class) .. " specs:", 1, 0.55, 0.1)
				header = true
			end
			GameTooltip:AddDoubleLine(other, ns.RankText(entry), r, g, b, 1, 1, 1)
		end
	end
	GameTooltip:Show()
end

local function Widgets(frame)
	local w = frame.oxmBiS
	if w then return w end
	w = {}
	w.border = frame:CreateTexture(nil, "BACKGROUND")
	w.icon = frame:CreateTexture(nil, "ARTWORK")
	w.icon:SetSize(ICON_SIZE, ICON_SIZE)
	w.icon:SetPoint("LEFT", frame, "LEFT", 2, 0)
	w.border:SetPoint("TOPLEFT", w.icon, "TOPLEFT", -1, 1)
	w.border:SetPoint("BOTTOMRIGHT", w.icon, "BOTTOMRIGHT", 1, -1)
	w.label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	w.label:SetPoint("LEFT", w.icon, "RIGHT", 4, 0)
	w.label:SetPoint("RIGHT", frame, "RIGHT", -2, 0)
	w.label:SetJustifyH("LEFT")
	w.label:SetWordWrap(false)
	frame.oxmBiS = w
	return w
end

local function IconFor(verdict)
	if verdict.status == "info" then return nil end
	if verdict.status == "unknown" then return WAITING end
	if verdict.status == "wrong" then
		local piece = verdict.expected and verdict.expected[1]
		local icon = piece and select(5, C_Item.GetItemInfoInstant(piece.id))
		return icon or NOT_READY, icon ~= nil
	end
	return READY
end

local function UpdateCell(_, frame, data, _, _, realrow, column)
	local w = Widgets(frame)
	local name = data[realrow].name
	local verdict = Verdict(name)
	data[realrow].cols[column].value = verdict and SORT[verdict.status] or 9
	if not verdict then
		w.icon:Hide()
		w.border:Hide()
		w.label:SetText("")
		frame:SetScript("OnEnter", nil)
		frame:SetScript("OnLeave", nil)
		return
	end

	local color = COLORS[verdict.status]
	local icon, isItem = IconFor(verdict)
	w.icon:SetShown(icon ~= nil)
	if icon then w.icon:SetTexture(icon) end
	-- A tick on an item worth more than they said is gold instead of green.
	w.icon:SetDesaturated(verdict.status == "better")
	if verdict.status == "better" then w.icon:SetVertexColor(1, 0.82, 0) else w.icon:SetVertexColor(1, 1, 1) end
	w.border:SetShown(isItem == true)
	w.border:SetColorTexture(color[1], color[2], color[3])
	w.label:SetText(verdict.text)
	-- Green tick with grey text: fine as an upgrade or offspec, but on no list.
	if verdict.unlisted then color = COLORS.info end
	w.label:SetTextColor(color[1], color[2], color[3])
	frame:SetScript("OnEnter", function() ShowTooltip(frame, name) end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Score(name)
	local verdict = Verdict(name)
	return verdict and SORT[verdict.status] or 9
end

-- The two loot columns: "3 (1)" is three pieces, one of them BiS for their spec. "3 (1*)" when that includes
-- a piece they answered BiS on although it is not BiS on OXM, "3 (1?)" when we can't check it against a list.
local function BisText(loot)
	if loot.known then return loot.bis .. (loot.claimed > 0 and "*" or "") end
	return loot.bis > 0 and loot.bis .. "?" or "?"
end

local function CountsFor(name, getLoot)
	local item = VotingFrame:GetLootTable()[VotingFrame:GetCurrentSession()]
	local candidate = item and item.candidates and item.candidates[name]
	if not candidate then return nil end
	local spec = ns.SpecOf(name)
	return getLoot(name, candidate.class, spec), candidate.class, spec
end

local function ShowLootTooltip(frame, name, title, getLoot, isBarrow)
	local loot, class, spec = CountsFor(name, getLoot)
	if not loot then return end
	GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
	local r, g, b = ns.ClassColor(class)
	GameTooltip:AddLine(("%s - %s"):format(name, title), r, g, b)
	GameTooltip:AddDoubleLine("Pieces", ("%d, %s BiS for %s"):format(#loot, BisText(loot), spec or "unknown spec"), 1, 1, 1, 1, 1, 1)
	for _, item in ipairs(loot) do
		local right = item.entry and ns.RankText(item.entry) or loot.known and "Not listed" or "?"
		if item.response then right = item.response .. (item.claimed and "*" or "") .. ", " .. right end
		local cr, cg, cb = 0.7, 0.7, 0.7
		if item.claimed then cr, cg, cb = 1, 0.55, 0.1 elseif item.isBis then cr, cg, cb = 0.2, 1, 0.2 elseif item.entry then cr, cg, cb = 1, 0.82, 0 end
		GameTooltip:AddDoubleLine(item.link or ItemText(item.id), right, 1, 1, 1, cr, cg, cb)
	end
	if loot.claimed > 0 then GameTooltip:AddLine("* valt BiS utan att vara på bislista", 1, 0.55, 0.1) end
	if isBarrow then
		if loot.noData then GameTooltip:AddLine("Not on OXM and not inspected yet.", 1, 0.82, 0) end
		GameTooltip:AddLine("From OXM " .. ns.ImportDate() .. " and gear seen on inspect.", 0.5, 0.5, 0.5)
	end
	GameTooltip:Show()
end

local function CompareBy(score)
	return function(st, rowa, rowb, sortbycol)
		local column = st.cols[sortbycol]
		local a, b = st:GetRow(rowa), st:GetRow(rowb)
		if not (a and b) then return false end
		local scoreA, scoreB = score(a.name), score(b.name)
		if scoreA == scoreB then return a.name < b.name end
		if (column.sort or column.defaultsort or 1) == 1 then return scoreA < scoreB end
		return scoreA > scoreB
	end
end

local function LootColumn(colName, header, title, width, getLoot, isBarrow)
	return {
		name = header, colName = colName, width = width, align = "CENTER", defaultsort = 1,
		comparesort = CompareBy(function(name)
			local loot = CountsFor(name, getLoot)
			return loot and #loot + loot.bis / 100 or -1
		end),
		DoCellUpdate = function(_, frame, data, _, _, realrow, column)
			local name = data[realrow].name
			local loot = CountsFor(name, getLoot)
			data[realrow].cols[column].value = loot and #loot or 0
			if not loot then
				frame.text:SetText("")
				frame:SetScript("OnEnter", nil)
				frame:SetScript("OnLeave", nil)
				return
			end
			if loot.noData then
				frame.text:SetText("|cff808080-|r")
			elseif #loot == 0 then
				frame.text:SetText("|cff8080800|r")
			else
				local color = loot.claimed > 0 and "ffff8c1a" or "ff33ff33"
				frame.text:SetText(("%d |c%s(%s)|r"):format(#loot, color, BisText(loot)))
			end
			frame:SetScript("OnEnter", function() ShowLootTooltip(frame, name, title, getLoot, isBarrow) end)
			frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end,
	}
end

local function AddLootColumns()
	VotingFrame:AddColumn(LootColumn("oxmHistory", "RC loot", "RCLootCouncil history", 55, ns.HistoryLoot), COLUMN, "after")
	VotingFrame:AddColumn(LootColumn("oxmBarrow", "Barrow", "The Barrow Deeps", 55, ns.BarrowLoot, true), "oxmHistory", "after")
end

local function AddColumn()
	if not VotingFrame.scrollCols or VotingFrame:GetColumnIndex(COLUMN) then return end
	VotingFrame:AddColumn({
		name = "OXM", colName = COLUMN, width = WIDTH, defaultsort = 1,
		DoCellUpdate = UpdateCell, comparesort = CompareBy(Score),
	}, "response", "after")
	AddLootColumns()
end

-- RCLootCouncil has built its column list by now, but not the window. Try again at login just in case.
AddColumn()
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", AddColumn)

function ns.OnSpecsChanged()
	local frame = VotingFrame.frame
	if frame and frame:IsShown() then VotingFrame:Update() end
end
