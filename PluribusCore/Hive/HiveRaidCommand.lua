-- Pluribus Raid Command, Guild Exchange & Loot Council Suite
-- Original Pluribus Suite implementation for WoW Classic 1.12–1.15 & Warcraft Forever 1.60.1.
-- Credits & Community Inspiration:
--   * Method Raid Tools / Exorsus Raid Tools (Shared On-Screen Raid Note, Raid Buff/Consumable/WorldBuff Inspector, Cooldowns)
--   * Guild Trade Center (Guild WTB/WTS/Free/Crafting Work Order Board synced over guild addon comms)
--   * CoreLootManager / CLM (Unified DKP/EPGP/Loot Council Raid Roster, Boss Kill Awards, Standby Bench & Bidding Bridge)
-- Strict Lua 5.1, zero CLEU, 100% Blizzard-taint-free.

PluribusRaidCommand = {
	initialized = false,
	window = nil,
	noteOverlay = nil,
	activeTab = "note",     -- note | inspect | exchange | clm
	exchangeFilter = "ALL", -- ALL | WTS | WTB | CRAFT | FREE
	config = {
		showNoteOverlay = false,
		noteLocked = false,
		noteAlpha = 0.88,
		notePoint = { "TOPLEFT", 24, -220 },
		raidNoteText = "{skull} MT: MainTank\n{cross} OT: OffTank\nHeiler: Grp 1-2 Priester · Grp 3-4 Paladin/Schamane\nHinweis: Weltbuffs & Fläschchen vor Pull prüfen!",
		exchangePosts = {}, -- { id, author, kind, itemText, qty, priceText, note, ts }
		clmStandby = {},    -- [playerName] = addedTs
		clmBossBonus = 15,
		clmOnTimeBonus = 10,
	},
}
_G.PluribusRaidCommand = PluribusRaidCommand

local RAID_ICON_TAGS = {
	["{star}"]     = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t",
	["{circle}"]   = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_2:12:12|t",
	["{diamond}"]  = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:12:12|t",
	["{triangle}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_4:12:12|t",
	["{moon}"]     = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_5:12:12|t",
	["{square}"]   = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_6:12:12|t",
	["{cross}"]    = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:12:12|t",
	["{skull}"]    = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:12:12|t",
}

local function FormatRaidNoteMarkup(raw)
	local s = tostring(raw or "")
	for tag, tex in pairs(RAID_ICON_TAGS) do
		s = s:gsub(tag, tex)
	end
	return s
end

function PluribusRaidCommand:SaveConfig()
	if PluribusStorageManager and PluribusStorageManager.SetAddonSetting then
		PluribusStorageManager:SetAddonSetting("PluribusRaidCommand", "config", self.config)
	end
end

function PluribusRaidCommand:LoadConfig()
	if PluribusStorageManager and PluribusStorageManager.GetAddonSetting then
		local saved = PluribusStorageManager:GetAddonSetting("PluribusRaidCommand", "config")
		if type(saved) == "table" then
			for k, v in pairs(saved) do self.config[k] = v end
		end
	end
	if type(self.config.exchangePosts) ~= "table" then self.config.exchangePosts = {} end
	if type(self.config.clmStandby) ~= "table" then self.config.clmStandby = {} end
	if type(self.config.notePoint) ~= "table" then self.config.notePoint = { "TOPLEFT", 24, -220 } end
end

-- ============================================================================
-- 1. MRT-INSPIRED FLOATING RAID NOTE OVERLAY & SYNC
-- ============================================================================
function PluribusRaidCommand:CreateNoteOverlay()
	if self.noteOverlay then return self.noteOverlay end
	local UI = _G.PluribusUIFramework
	if not UI then return nil end

	local f = CreateFrame("Frame", "PluribusRaidNoteOverlay", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	f:SetSize(276, 154)
	local pt = self.config.notePoint or { "TOPLEFT", 24, -220 }
	f:SetPoint(pt[1] or "TOPLEFT", UIParent, pt[1] or "TOPLEFT", pt[2] or 24, pt[3] or -220)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(selfF)
		if not PluribusRaidCommand.config.noteLocked then selfF:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(selfF)
		selfF:StopMovingOrSizing()
		local p, _, _, x, y = selfF:GetPoint()
		PluribusRaidCommand.config.notePoint = { p or "TOPLEFT", math.floor(x or 24), math.floor(y or -220) }
		PluribusRaidCommand:SaveConfig()
	end)
	UI:ApplyBackdrop(f, 0.04, 0.06, 0.10, self.config.noteAlpha or 0.88, 0.22, 0.58, 0.88, 0.85)

	local hdr = UI:CreateLabel(f, "|cff38bdf8Raid-Notiz|r", 1, 1, 1, "GameFontHighlightSmall")
	hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -6)

	local closeBtn = UI:CreateButton(f, "x", 16, 15, function()
		PluribusRaidCommand.config.showNoteOverlay = false
		PluribusRaidCommand:SaveConfig()
		f:Hide()
	end)
	closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

	local editBtn = UI:CreateButton(f, "Edit", 30, 15, function()
		PluribusRaidCommand:Open("note")
	end)
	editBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)

	local body = UI:CreateLabel(f, "", 0.92, 0.95, 1.0, "GameFontHighlightSmall")
	body:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -24)
	body:SetWidth(260)
	body:SetJustifyH("LEFT")
	f.body = body

	f:Hide()
	self.noteOverlay = f
	return f
end

function PluribusRaidCommand:RefreshNoteOverlay()
	local f = self:CreateNoteOverlay()
	if not f then return end
	if not self.config.showNoteOverlay then f:Hide(); return end
	local formatted = FormatRaidNoteMarkup(self.config.raidNoteText or "")
	f.body:SetText(formatted)
	local _, lines = formatted:gsub("\n", "")
	f:SetHeight(math.max(76, math.min(280, 42 + (lines + 1) * 15)))
	f:Show()
end

function PluribusRaidCommand:BroadcastRaidNote(text)
	self.config.raidNoteText = tostring(text or "")
	self.config.showNoteOverlay = true
	self:SaveConfig()
	self:RefreshNoteOverlay()
	if _G.PluribusHive and _G.PluribusHive.Send then
		local encoded = self.config.raidNoteText:gsub("|", " "):gsub("\r", ""):gsub("\n", "\\n"):sub(1, 210)
		local ch = (IsInRaid and IsInRaid()) and "RAID" or "GUILD"
		pcall(_G.PluribusHive.Send, _G.PluribusHive, "RNOTE", encoded, ch)
	end
	if _G.PluribusUIFramework then
		_G.PluribusUIFramework:ShowNotification("Raid-Notiz an Gruppe/Gilde gesendet!", 2.2)
	end
end

function PluribusRaidCommand:HandleIncomingNote(sender, payload)
	if not payload or payload == "" then return end
	self.config.raidNoteText = tostring(payload):gsub("\\n", "\n")
	self.config.showNoteOverlay = true
	self:SaveConfig()
	self:RefreshNoteOverlay()
	if _G.PluribusUIFramework then
		_G.PluribusUIFramework:ShowNotification("Neue Raid-Notiz von " .. tostring(sender or "Raidleiter") .. " empfangen!", 2.5)
	end
end

-- ============================================================================
-- 2. MRT-INSPIRED RAID BUFF / FLASK / WORLD BUFF INSPECTOR
-- ============================================================================
local WORLD_BUFF_KEYS = { "rallying cry", "schlachtruf", "spirit of zandalar", "geist von zandalar", "songflower", "liedblume", "fengus", "slip'kik", "mol'dar", "warchief", "kriegshäuptling" }
local FLASK_KEYS      = { "flask", "fläschchen", "titan", "supreme power", "oberste macht", "distilled wisdom", "destillierte weisheit" }
local FOOD_KEYS       = { "well fed", "satt" }

function PluribusRaidCommand:ScanRaidBuffs()
	local units = {}
	if IsInRaid and IsInRaid() then
		local n = (GetNumGroupMembers and GetNumGroupMembers()) or (GetNumRaidMembers and GetNumRaidMembers()) or 0
		for i = 1, math.min(40, n) do table.insert(units, "raid" .. i) end
	elseif IsInGroup and IsInGroup() then
		table.insert(units, "player")
		for i = 1, 4 do if UnitExists and UnitExists("party" .. i) then table.insert(units, "party" .. i) end end
	else
		table.insert(units, "player")
	end

	local rows = {}
	for _, u in ipairs(units) do
		if UnitExists and UnitExists(u) then
			local name = (UnitName and UnitName(u)) or u
			local cls = "WARRIOR"
			if UnitClass then local _, c = UnitClass(u); if c then cls = c end end
			local hasFort, hasMotw, hasInt, hasFlask, hasFood, wbCount = false, false, false, false, false, 0

			for i = 1, 40 do
				local bName
				if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
					local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, u, i)
					if not ok or not a then break end
					bName = a.name
				elseif UnitBuff then
					bName = UnitBuff(u, i)
					if not bName then break end
				else
					break
				end
				if bName then
					local low = bName:lower()
					if low:find("fortitude", 1, true) or low:find("seelenstärke", 1, true) then hasFort = true end
					if low:find("wild", 1, true) or low:find("wildnis", 1, true) then hasMotw = true end
					if low:find("intellect", 1, true) or low:find("brilliance", 1, true) or low:find("intelligenz", 1, true) or low:find("brillanz", 1, true) then hasInt = true end
					for _, k in ipairs(FLASK_KEYS) do if low:find(k, 1, true) then hasFlask = true; break end end
					for _, k in ipairs(FOOD_KEYS) do if low:find(k, 1, true) then hasFood = true; break end end
					for _, k in ipairs(WORLD_BUFF_KEYS) do if low:find(k, 1, true) then wbCount = wbCount + 1; break end end
				end
			end

			table.insert(rows, {
				name = tostring(name):gsub("%-.+$", ""),
				class = cls,
				hasFort = hasFort,
				hasMotw = hasMotw,
				hasInt = hasInt,
				hasFlask = hasFlask,
				hasFood = hasFood,
				wbCount = wbCount,
			})
		end
	end
	return rows
end

-- ============================================================================
-- 3. GUILD EXCHANGE (Guild Trade Center Parity: WTS / WTB / CRAFT / FREE)
-- ============================================================================
function PluribusRaidCommand:PostExchangeOrder(kind, itemText, qty, priceText, note)
	itemText = tostring(itemText or ""):match("^%s*(.-)%s*$")
	if itemText == "" then return false end
	local me = (_G.PluribusHive and _G.PluribusHive.GetPlayerShortName and _G.PluribusHive:GetPlayerShortName()) or (UnitName and UnitName("player")) or "Player"
	local post = {
		id = tostring(time()) .. "_" .. tostring(math.random(100, 999)),
		author = me,
		kind = kind or "WTS",
		itemText = itemText:sub(1, 48),
		qty = math.max(1, tonumber(qty) or 1),
		priceText = tostring(priceText or "VB"):sub(1, 20),
		note = tostring(note or ""):sub(1, 48),
		ts = time(),
	}
	table.insert(self.config.exchangePosts, 1, post)
	while #self.config.exchangePosts > 60 do table.remove(self.config.exchangePosts) end
	self:SaveConfig()

	if _G.PluribusHive and _G.PluribusHive.Send then
		local wire = string.format("%s|%s|%d|%s|%s", post.kind, post.itemText:gsub("|", ""), post.qty, post.priceText:gsub("|", ""), post.note:gsub("|", ""))
		pcall(_G.PluribusHive.Send, _G.PluribusHive, "GEX", wire, "GUILD")
	end
	return true
end

function PluribusRaidCommand:HandleIncomingExchange(sender, payload)
	if not sender or not payload then return end
	local kind, itemText, qtyStr, priceText, note = tostring(payload):match("^([^|]+)|([^|]+)|([^|]+)|([^|]*)|(.*)$")
	if not kind or not itemText then return end
	local short = tostring(sender):gsub("%-.+$", "")
	table.insert(self.config.exchangePosts, 1, {
		id = tostring(time()) .. "_" .. short,
		author = short,
		kind = kind,
		itemText = itemText,
		qty = tonumber(qtyStr) or 1,
		priceText = priceText ~= "" and priceText or "VB",
		note = note or "",
		ts = time(),
	})
	while #self.config.exchangePosts > 60 do table.remove(self.config.exchangePosts) end
	self:SaveConfig()
	if self.window and self.window:IsVisible() and self.activeTab == "exchange" then
		self:RefreshWindow()
	end
end

-- ============================================================================
-- 4. CORELOOTMANAGER (CLM) BRIDGE: BOSS AWARDS, STANDBY BENCH & AUCTION
-- ============================================================================
function PluribusRaidCommand:AwardRaidPoints(points, reason)
	points = tonumber(points) or 10
	reason = tostring(reason or "Raid Boss Kill")
	local count = 0
	local dkp = _G.PluribusDKP or _G.PluribusDKPManager
	local recipients = {}

	if IsInRaid and IsInRaid() then
		local n = (GetNumGroupMembers and GetNumGroupMembers()) or (GetNumRaidMembers and GetNumRaidMembers()) or 0
		for i = 1, math.min(40, n) do
			local nm = UnitName and UnitName("raid" .. i)
			if nm then recipients[nm:gsub("%-.+$", "")] = true end
		end
	else
		local me = UnitName and UnitName("player")
		if me then recipients[me:gsub("%-.+$", "")] = true end
	end
	-- Include CLM Standby Bench!
	for nm in pairs(self.config.clmStandby or {}) do
		recipients[nm] = true
	end

	for nm in pairs(recipients) do
		count = count + 1
		if dkp and dkp.AddPoints then
			pcall(dkp.AddPoints, dkp, nm, points, reason)
		elseif _G.PluribusOfficerDashboard and _G.PluribusOfficerDashboard.AdjustPlayerDKP then
			pcall(_G.PluribusOfficerDashboard.AdjustPlayerDKP, _G.PluribusOfficerDashboard, nm, points, reason)
		end
	end
	if _G.PluribusUIFramework then
		_G.PluribusUIFramework:ShowNotification(string.format("CLM Punkte vergeben: +%d DKP an %d Spieler (inkl. Standby) — %s", points, count, reason), 3.0)
	end
	return count
end

-- ============================================================================
-- UNIFIED OBSIDIAN WINDOW (Raid Note | Buff Check | Guild Exchange | CLM Loot)
-- ============================================================================
function PluribusRaidCommand:CreateWindow()
	if self.window then return self.window end
	local UI = _G.PluribusUIFramework
	if not UI then return nil end

	local f = UI:CreateFrame("PluribusRaidCommandWindow", UIParent, 760, 520, "Pluribus Raid Command & Exchange", "Raid-Notiz · Buff-Check · Gilden-Marktplatz · CLM Loot Council")
	f:SetPoint("CENTER")

	local tabs = {
		{ id = "note",     label = "Raid-Notiz (MRT)",     w = 148 },
		{ id = "inspect",  label = "Buff & WB Check",      w = 142 },
		{ id = "exchange", label = "Gilden-Marktplatz",    w = 152 },
		{ id = "clm",      label = "CLM Loot & DKP",       w = 144 },
	}
	f.tabBtns = {}
	local tx = 14
	for _, td in ipairs(tabs) do
		local b = UI:CreateButton(f.content, td.label, td.w, 24, function()
			PluribusRaidCommand.activeTab = td.id
			PluribusRaidCommand:RefreshWindow()
		end)
		b:SetPoint("TOPLEFT", f.content, "TOPLEFT", tx, -6)
		f.tabBtns[td.id] = b
		tx = tx + td.w + 6
	end

	local body = CreateFrame("Frame", nil, f.content)
	body:SetPoint("TOPLEFT", f.content, "TOPLEFT", 12, -36)
	body:SetPoint("BOTTOMRIGHT", f.content, "BOTTOMRIGHT", -12, 10)
	f.body = body

	f:Hide()
	self.window = f
	return f
end

function PluribusRaidCommand:Open(tabId)
	if tabId then self.activeTab = tabId end
	local f = self:CreateWindow()
	if not f then return end
	f:Show()
	self:RefreshWindow()
end

function PluribusRaidCommand:Toggle(tabId)
	local f = self:CreateWindow()
	if not f then return end
	if f:IsVisible() and (not tabId or tabId == self.activeTab) then
		f:Hide()
	else
		self:Open(tabId)
	end
end

function PluribusRaidCommand:RefreshWindow()
	local f = self.window
	if not f or not f:IsVisible() then return end
	local UI = _G.PluribusUIFramework
	if not UI then return end

	for id, b in pairs(f.tabBtns or {}) do
		if b.SetActiveState then b:SetActiveState(id == self.activeTab) end
	end

	local p = f.body
	UI:ClearContainer(p)
	local w = 720
	local tab = self.activeTab

	-- TAB 1: RAID NOTE (MRT)
	if tab == "note" then
		local card = UI:CreateSection(p, "Geteilte Raid-Notiz (Icons: {skull} {cross} {square} {moon} {star} {triangle} {diamond} {circle})", w, 444)
		card:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2)

		local ovBtn = UI:CreateButton(card, self.config.showNoteOverlay and "Overlay: AN" or "Overlay: AUS", 112, 22, function()
			PluribusRaidCommand.config.showNoteOverlay = not PluribusRaidCommand.config.showNoteOverlay
			PluribusRaidCommand:SaveConfig()
			PluribusRaidCommand:RefreshNoteOverlay()
			PluribusRaidCommand:RefreshWindow()
		end, self.config.showNoteOverlay)
		ovBtn:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -28)

		local lockBtn = UI:CreateButton(card, self.config.noteLocked and "Gesperrt" or "Bewegbar", 92, 22, function()
			PluribusRaidCommand.config.noteLocked = not PluribusRaidCommand.config.noteLocked
			PluribusRaidCommand:SaveConfig()
			PluribusRaidCommand:RefreshWindow()
		end)
		lockBtn:SetPoint("LEFT", ovBtn, "RIGHT", 6, 0)

		local eb = CreateFrame("EditBox", nil, card, BackdropTemplateMixin and "BackdropTemplate" or nil)
		eb:SetMultiLine(true)
		eb:SetAutoFocus(false)
		eb:SetFontObject("GameFontHighlightSmall")
		eb:SetSize(w - 24, 240)
		eb:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -58)
		eb:SetTextInsets(8, 8, 8, 8)
		UI:ApplyBackdrop(eb, 0.04, 0.06, 0.10, 0.96, 0.24, 0.34, 0.48, 0.95)
		eb:SetText(self.config.raidNoteText or "")
		eb:SetScript("OnEscapePressed", function(selfE) selfE:ClearFocus() end)

		local sendBtn = UI:CreateButton(card, "An Raid / Gilde senden", 168, 22, function()
			PluribusRaidCommand:BroadcastRaidNote(eb:GetText())
			PluribusRaidCommand:RefreshWindow()
		end, true)
		sendBtn:SetPoint("LEFT", lockBtn, "RIGHT", 8, 0)

		local saveBtn = UI:CreateButton(card, "Lokal speichern", 118, 22, function()
			PluribusRaidCommand.config.raidNoteText = eb:GetText()
			PluribusRaidCommand:SaveConfig()
			PluribusRaidCommand:RefreshNoteOverlay()
			PluribusRaidCommand:RefreshWindow()
		end)
		saveBtn:SetPoint("LEFT", sendBtn, "RIGHT", 6, 0)

		-- Live Preview
		local prevCard = UI:CreateCard(card, w - 24, 120)
		prevCard:SetPoint("TOPLEFT", eb, "BOTTOMLEFT", 0, -10)
		local pHdr = UI:CreateLabel(prevCard, "|cff38bdf8Live-Vorschau:|r", 1, 1, 1, "GameFontHighlightSmall")
		pHdr:SetPoint("TOPLEFT", prevCard, "TOPLEFT", 8, -6)
		local pTxt = UI:CreateLabel(prevCard, FormatRaidNoteMarkup(self.config.raidNoteText or ""), 0.92, 0.96, 1.0, "GameFontHighlightSmall")
		pTxt:SetPoint("TOPLEFT", prevCard, "TOPLEFT", 8, -22)
		pTxt:SetWidth(w - 42)
		pTxt:SetJustifyH("LEFT")

	-- TAB 2: RAID BUFF / FLASK / WORLD BUFF INSPECTOR
	elseif tab == "inspect" then
		local rows = self:ScanRaidBuffs()
		local hdr = UI:CreateLabel(p, string.format("|cff38bdf8Raid Buff & Consumable Inspector|r (%d Spieler gescannt)", #rows), 1, 1, 1, "GameFontHighlightSmall")
		hdr:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -4)

		local refBtn = UI:CreateButton(p, "Neu scannen", 104, 20, function() PluribusRaidCommand:RefreshWindow() end, true)
		refBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -2)

		local cdBtn = UI:CreateButton(p, "Cooldown-Leiste", 114, 20, function()
			if _G.PluribusHiveUI and _G.PluribusHiveUI.ToggleCooldownOverlay then _G.PluribusHiveUI:ToggleCooldownOverlay() end
		end)
		cdBtn:SetPoint("RIGHT", refBtn, "LEFT", -6, 0)

		local scroll = UI:CreateScrollFrame(p, "PluribusRaidInspectScroll", w, 412)
		scroll:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -28)
		local sc = scroll.content
		local sy = -4
		for idx, r in ipairs(rows) do
			local row = UI:CreateListRow(sc, w - 26, 26, idx)
			row:SetPoint("TOPLEFT", sc, "TOPLEFT", 2, sy)
			local _, _, _, hex = UI:GetClassColor(r.class)
			local function ok(b, lbl) return b and ("|cff4ade80" .. lbl .. "|r") or ("|cff64748b" .. lbl .. "|r") end
			local wbStr = r.wbCount > 0 and ("|cfffbbf24WB:" .. r.wbCount .. "|r") or "|cff64748bWB:0|r"
			local line = string.format("%s%-15s|r  %s  ·  %s  ·  %s  ·  %s  ·  %s  ·  %s",
				hex, r.name:sub(1, 15), ok(r.hasFort, "Seelenst."), ok(r.hasMotw, "MdW"), ok(r.hasInt, "Int"), ok(r.hasFlask, "Fläschchen"), ok(r.hasFood, "Food"), wbStr)
			local l = UI:CreateLabel(row, line, 1, 1, 1, "GameFontHighlightSmall")
			l:SetPoint("LEFT", row, "LEFT", 8, 0)
			sy = sy - 28
		end
		sc:SetHeight(math.max(400, math.abs(sy) + 12))

	-- TAB 3: GUILD EXCHANGE (GUILD TRADE CENTER PARITY)
	elseif tab == "exchange" then
		local postCard = UI:CreateSection(p, "Neues Gilden-Angebot / Crafting-Auftrag (Guild Exchange)", w, 74)
		postCard:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2)

		local kindSel = "WTS"
		local kindBtn
		kindBtn = UI:CreateButton(postCard, "Typ: WTS", 78, 22, function()
			local order = { WTS = "WTB", WTB = "CRAFT", CRAFT = "FREE", FREE = "WTS" }
			kindSel = order[kindSel] or "WTS"
			kindBtn:SetText("Typ: " .. kindSel)
		end)
		kindBtn:SetPoint("TOPLEFT", postCard, "TOPLEFT", 10, -28)

		local itemBox = UI:CreateInputBox(postCard, 210, 22)
		itemBox:SetPoint("LEFT", kindBtn, "RIGHT", 6, 0)
		itemBox:SetText("Item / Rezeptname")

		local qtyBox = UI:CreateInputBox(postCard, 44, 22)
		qtyBox:SetPoint("LEFT", itemBox, "RIGHT", 6, 0)
		qtyBox:SetText("1")

		local priceBox = UI:CreateInputBox(postCard, 92, 22)
		priceBox:SetPoint("LEFT", qtyBox, "RIGHT", 6, 0)
		priceBox:SetText("20g / Gratis")

		local noteBox = UI:CreateInputBox(postCard, 134, 22)
		noteBox:SetPoint("LEFT", priceBox, "RIGHT", 6, 0)
		noteBox:SetText("Notiz")

		local sendBtn = UI:CreateButton(postCard, "Posten", 96, 22, function()
			if PluribusRaidCommand:PostExchangeOrder(kindSel, itemBox:GetText(), qtyBox:GetText(), priceBox:GetText(), noteBox:GetText()) then
				PluribusRaidCommand:RefreshWindow()
			end
		end, true)
		sendBtn:SetPoint("LEFT", noteBox, "RIGHT", 6, 0)

		-- Filter pills
		local fx = 2
		for _, flt in ipairs({ "ALL", "WTS", "WTB", "CRAFT", "FREE" }) do
			local fb = UI:CreateButton(p, flt, 76, 20, function()
				PluribusRaidCommand.exchangeFilter = flt
				PluribusRaidCommand:RefreshWindow()
			end)
			fb:SetPoint("TOPLEFT", p, "TOPLEFT", fx, -82)
			if fb.SetActiveState then fb:SetActiveState(self.exchangeFilter == flt) end
			fx = fx + 80
		end

		local scroll = UI:CreateScrollFrame(p, "PluribusGuildExchangeScroll", w, 336)
		scroll:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -108)
		local sc = scroll.content
		local sy = -4
		local shown = 0
		for idx, post in ipairs(self.config.exchangePosts or {}) do
			if self.exchangeFilter == "ALL" or post.kind == self.exchangeFilter then
				shown = shown + 1
				local row = UI:CreateListRow(sc, w - 26, 30, shown)
				row:SetPoint("TOPLEFT", sc, "TOPLEFT", 2, sy)
				local kCol = post.kind == "FREE" and "|cff4ade80" or (post.kind == "WTB" and "|cfffbbf24" or (post.kind == "CRAFT" and "|cffa855f7" or "|cff38bdf8"))
				local l1 = UI:CreateLabel(row, string.format("%s[%s]|r |cffffffff%dx %s|r  |cffffd700(%s)|r  |cff94a3b8von %s · %s|r",
					kCol, post.kind, post.qty or 1, post.itemText, post.priceText or "VB", post.author, post.note or ""), 1, 1, 1, "GameFontHighlightSmall")
				l1:SetPoint("LEFT", row, "LEFT", 8, 0)
				l1:SetPoint("RIGHT", row, "RIGHT", -110, 0)
				if l1.SetWordWrap then l1:SetWordWrap(false) end

				local wBtn = UI:CreateButton(row, "Flüstern", 72, 20, function()
					if SendChatMessage then
						pcall(SendChatMessage, string.format("[Gilden-Markt] Interesse an: %s (%dx %s)", post.kind, post.qty or 1, post.itemText), "WHISPER", nil, post.author)
					end
				end)
				wBtn:SetPoint("RIGHT", row, "RIGHT", -32, 0)

				local dBtn = UI:CreateButton(row, "X", 22, 20, function()
					table.remove(PluribusRaidCommand.config.exchangePosts, idx)
					PluribusRaidCommand:SaveConfig()
					PluribusRaidCommand:RefreshWindow()
				end)
				dBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
				sy = sy - 32
			end
		end
		if shown == 0 then
			local empty = UI:CreateLabel(sc, "Noch keine Gilden-Angebote oder Crafting-Aufträge vorhanden. Erstelle oben deinen ersten Eintrag!", 0.68, 0.76, 0.86)
			empty:SetPoint("TOPLEFT", sc, "TOPLEFT", 8, -10)
		end
		sc:SetHeight(math.max(320, math.abs(sy) + 12))

	-- TAB 4: CORELOOTMANAGER (CLM) BRIDGE — BOSS AWARDS, STANDBY BENCH & LOOT AUCTION
	elseif tab == "clm" then
		local topCard = UI:CreateSection(p, "CoreLootManager (CLM) — Raid-Punktevergabe, Auktion & Loot-Verlauf", w, 120)
		topCard:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2)

		local b1 = UI:CreateButton(topCard, "Boss-Kill Bonus (+" .. (self.config.clmBossBonus or 15) .. " DKP)", 172, 26, function()
			PluribusRaidCommand:AwardRaidPoints(PluribusRaidCommand.config.clmBossBonus or 15, "Boss Kill")
		end, true)
		b1:SetPoint("TOPLEFT", topCard, "TOPLEFT", 10, -28)

		local b2 = UI:CreateButton(topCard, "Pünktlichkeits-Bonus (+" .. (self.config.clmOnTimeBonus or 10) .. ")", 174, 26, function()
			PluribusRaidCommand:AwardRaidPoints(PluribusRaidCommand.config.clmOnTimeBonus or 10, "On-Time Bonus")
		end)
		b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)

		local b3 = UI:CreateButton(topCard, "DKP / EPGP Fenster", 136, 26, function()
			if _G.PluribusDKPUI and _G.PluribusDKPUI.Toggle then _G.PluribusDKPUI:Toggle()
			elseif _G.PluribusOfficerDashboard and _G.PluribusOfficerDashboard.Toggle then _G.PluribusOfficerDashboard:Toggle() end
		end)
		b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)

		local b4 = UI:CreateButton(topCard, "Loot-Auktion", 112, 26, function()
			if _G.PluribusLootUI and _G.PluribusLootUI.Toggle then _G.PluribusLootUI:Toggle()
			elseif _G.PluribusLootAuctionUI and _G.PluribusLootAuctionUI.CreateAuctionFrame then _G.PluribusLootAuctionUI:CreateAuctionFrame() end
		end)
		b4:SetPoint("LEFT", b3, "RIGHT", 6, 0)

		local b5 = UI:CreateButton(topCard, "Loot-Verlauf öffnen", 142, 24, function()
			if _G.PluribusLootHistoryUI and _G.PluribusLootHistoryUI.Toggle then _G.PluribusLootHistoryUI:Toggle()
			elseif _G.PluribusLootUI and _G.PluribusLootUI.Toggle then _G.PluribusLootUI:Toggle() end
		end)
		b5:SetPoint("TOPLEFT", topCard, "TOPLEFT", 10, -64)

		local b6 = UI:CreateButton(topCard, "Anwesenheit (Attendance)", 168, 24, function()
			if _G.PluribusAttendanceUI and _G.PluribusAttendanceUI.Toggle then _G.PluribusAttendanceUI:Toggle() end
		end)
		b6:SetPoint("LEFT", b5, "RIGHT", 6, 0)

		-- Standby Bench Manager
		local benchCard = UI:CreateSection(p, "CLM Standby-Bank (Spieler auf der Ersatzbank erhalten automatisch Raid-DKP!)", w, 314)
		benchCard:SetPoint("TOPLEFT", topCard, "BOTTOMLEFT", 0, -10)

		local sbBox = UI:CreateInputBox(benchCard, 210, 22)
		sbBox:SetPoint("TOPLEFT", benchCard, "TOPLEFT", 10, -28)
		local addSb = UI:CreateButton(benchCard, "+ Zur Standby-Bank", 140, 22, function()
			local nm = sbBox:GetText():gsub("^%s+", ""):gsub("%s+$", "")
			if nm == "" and UnitExists and UnitExists("target") and UnitIsPlayer("target") then nm = UnitName("target") end
			if nm and nm ~= "" then
				PluribusRaidCommand.config.clmStandby[nm:gsub("%-.+$", "")] = time()
				PluribusRaidCommand:SaveConfig()
				PluribusRaidCommand:RefreshWindow()
			end
		end, true)
		addSb:SetPoint("LEFT", sbBox, "RIGHT", 6, 0)

		local clrSb = UI:CreateButton(benchCard, "Bank leeren", 96, 22, function()
			PluribusRaidCommand.config.clmStandby = {}
			PluribusRaidCommand:SaveConfig()
			PluribusRaidCommand:RefreshWindow()
		end)
		clrSb:SetPoint("LEFT", addSb, "RIGHT", 6, 0)

		local scroll = UI:CreateScrollFrame(benchCard, "PluribusCLMStandbyScroll", w - 16, 244)
		scroll:SetPoint("TOPLEFT", benchCard, "TOPLEFT", 8, -58)
		local sc = scroll.content
		local sy = -4
		local sNames = {}
		for nm in pairs(self.config.clmStandby or {}) do table.insert(sNames, nm) end
		table.sort(sNames)
		for idx, nm in ipairs(sNames) do
			local row = UI:CreateListRow(sc, w - 42, 24, idx)
			row:SetPoint("TOPLEFT", sc, "TOPLEFT", 2, sy)
			local l = UI:CreateLabel(row, "|cff4ade80[Standby]|r |cffffffff" .. nm .. "|r", 1, 1, 1, "GameFontHighlightSmall")
			l:SetPoint("LEFT", row, "LEFT", 8, 0)
			local rm = UI:CreateButton(row, "Entfernen", 76, 18, function()
				PluribusRaidCommand.config.clmStandby[nm] = nil
				PluribusRaidCommand:SaveConfig()
				PluribusRaidCommand:RefreshWindow()
			end)
			rm:SetPoint("RIGHT", row, "RIGHT", -6, 0)
			sy = sy - 26
		end
		if #sNames == 0 then
			local e = UI:CreateLabel(sc, "Keine Spieler auf der Standby-Bank. Trage Namen ein oder wähle ein Ziel an und klicke '+ Zur Standby-Bank'.", 0.68, 0.76, 0.86)
			e:SetPoint("TOPLEFT", sc, "TOPLEFT", 8, -8)
		end
		sc:SetHeight(math.max(230, math.abs(sy) + 12))
	end
end

function PluribusRaidCommand:Initialize()
	if self.initialized then return end
	self.initialized = true
	self:LoadConfig()
	if _G.PluribusHive and _G.PluribusHive.RegisterHandler then
		_G.PluribusHive:RegisterHandler("RNOTE", function(sender, body)
			PluribusRaidCommand:HandleIncomingNote(sender, body)
		end)
		_G.PluribusHive:RegisterHandler("GEX", function(sender, body)
			PluribusRaidCommand:HandleIncomingExchange(sender, body)
		end)
	end
	self:RefreshNoteOverlay()
end

return PluribusRaidCommand
