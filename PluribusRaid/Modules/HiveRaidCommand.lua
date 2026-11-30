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
		if InCombatLockdown and InCombatLockdown() then return end
		if not PluribusRaidCommand.config.noteLocked then selfF:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(selfF)
		if InCombatLockdown and InCombatLockdown() then return end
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
				if _G.PluribusUtils and _G.PluribusUtils.IsSecret and _G.PluribusUtils:IsSecret(bName) then
					bName = nil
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
		if _G.PluribusOfficerDashboard and _G.PluribusOfficerDashboard.AdjustPlayerDKP then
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
		{ id = "note",        label = "Raid-Notiz (MRT)",  w = 132 },
		{ id = "consumables", label = "Consumables",       w = 114 },
		{ id = "inspect",     label = "Buff & WB Check",   w = 128 },
		{ id = "exchange",    label = "Gilden-Marktplatz", w = 134 },
		{ id = "clm",         label = "CLM Loot & DKP",    w = 122 },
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
		tx = tx + td.w + 5
	end

	local body = CreateFrame("Frame", nil, f.content)
	body:SetPoint("TOPLEFT", f.content, "TOPLEFT", 12, -36)
	body:SetPoint("BOTTOMRIGHT", f.content, "BOTTOMRIGHT", -12, 10)
	f.body = body

	if UI.MakeResizable then
		UI:MakeResizable(f, {
			key = "raidcmd",
			minW = 660,
			minH = 420,
			maxW = 1140,
			maxH = 820,
			onResize = function(nw, nh, isFinal)
				if isFinal and f:IsVisible() then
					PluribusRaidCommand:RefreshWindow()
				end
			end,
		})
	end

	f:Hide()
	self.window = f
	return f
end

function PluribusRaidCommand:Open(tabId)
	if not self.initialized and self.Initialize then self:Initialize() end
	if tabId then self.activeTab = tabId end
	local f = self:CreateWindow()
	if not f then return end
	f:Show()
	if _G.PluribusUIFramework and _G.PluribusUIFramework.BringToFront then
		_G.PluribusUIFramework:BringToFront(f)
	end
	self:RefreshWindow()
end

function PluribusRaidCommand:Toggle(tabId)
	if not self.initialized and self.Initialize then self:Initialize() end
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
	if not self.config and self.LoadConfig then self:LoadConfig() end
	self.config = self.config or {}

	for id, b in pairs(f.tabBtns or {}) do
		if b.SetActiveState then b:SetActiveState(id == self.activeTab) end
	end

	local p = f.body
	UI:ClearContainer(p)
	local w = math.max(620, math.floor((f:GetWidth() or 760) - 40))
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
					if SendChatMessage and not (InCombatLockdown and InCombatLockdown()) then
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

		local b3 = UI:CreateButton(topCard, "DKP / EPGP Ledger", 136, 26, function()
			if _G.PluribusOfficerDashboard then
				_G.PluribusOfficerDashboard.current_tab = "dkp_management"
				_G.PluribusOfficerDashboard:Show()
			end
		end)
		b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)

		local b4 = UI:CreateButton(topCard, "Loot-Audit", 112, 26, function()
			if _G.PluribusOfficerDashboard then
				_G.PluribusOfficerDashboard.current_tab = "loot_audits"
				_G.PluribusOfficerDashboard:Show()
			end
		end)
		b4:SetPoint("LEFT", b3, "RIGHT", 6, 0)

		local b5 = UI:CreateButton(topCard, "Loot-Tracker öffnen", 142, 24, function()
			local gj = _G.PluribusGearAdvisor or _G.PluribusHiveGearJudge
			if gj and gj.ToggleLootTracker then gj:ToggleLootTracker() end
		end)
		b5:SetPoint("TOPLEFT", topCard, "TOPLEFT", 10, -64)

		local b6 = UI:CreateButton(topCard, "Gilden-Roster (GRM)", 168, 24, function()
			if _G.PluribusHiveGRM and _G.PluribusHiveGRM.Toggle then _G.PluribusHiveGRM:Toggle() end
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

	-- TAB 5: PERSONALIZED RAID CONSUMABLES ADVISOR (Per Class, Spec & Selected Raid!)
	elseif tab == "consumables" then
		local raids = {
			{ key = "mc",     label = "Molten Core" },
			{ key = "onyxia", label = "Onyxia" },
			{ key = "bwl",    label = "BWL" },
			{ key = "zg",     label = "Zul'Gurub" },
			{ key = "aq20",   label = "AQ20" },
			{ key = "aq40",   label = "AQ40" },
			{ key = "naxx",   label = "Naxxramas" },
		}
		local selRaid = self.config.selectedRaid or "mc"
		local rx = 2
		for _, rd in ipairs(raids) do
			local rw = (#rd.label >= 10) and 98 or 78
			local rb = UI:CreateButton(p, rd.label, rw, 22, function()
				PluribusRaidCommand.config.selectedRaid = rd.key
				PluribusRaidCommand:SaveConfig()
				PluribusRaidCommand:RefreshWindow()
			end, selRaid == rd.key)
			rb:SetPoint("TOPLEFT", p, "TOPLEFT", rx, -2)
			rx = rx + rw + 4
		end

		local plan = self:GetRaidConsumablesForPlayer(selRaid)
		local readyCount, totalCount = 0, #plan.items
		local missingItems = {}
		for _, it in ipairs(plan.items) do
			if (it.haveTotal or 0) >= (it.qty or 1) then
				readyCount = readyCount + 1
			else
				table.insert(missingItems, it)
			end
		end
		local readyPct = totalCount > 0 and math.floor((readyCount / totalCount) * 100 + 0.5) or 100

		local sumCard = UI:CreateCard(p, w, 66)
		sumCard:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -28)
		local sHdr = UI:CreateLabel(sumCard, string.format(
			"|cff38bdf8%s|r  |cff94a3b8— Empfohlen für|r |cfffbbf24%s (%s)|r",
			plan.raidTitle, plan.specLabel, plan.roleLabel), 1, 1, 1, "GameFontNormalSmall")
		sHdr:SetPoint("TOPLEFT", sumCard, "TOPLEFT", 10, -8)

		local restockBtn = UI:CreateButton(sumCard, "Fehlende -> Restocker", 150, 20, function()
			local added = 0
			if _G.PluribusHiveRestocker and _G.PluribusHiveRestocker.SetTarget then
				for _, it in ipairs(missingItems) do
					pcall(function() _G.PluribusHiveRestocker:SetTarget(it.id, it.qty or 2) end)
					added = added + 1
				end
			end
			if added > 0 then
				UI:ShowNotification("|cff4ade80" .. added .. " fehlende Raid-Consumables in den Auto-Restocker übernommen!|r", 2.8)
			elseif #missingItems == 0 then
				UI:ShowNotification("|cff4ade80Du bist zu 100% bereit für " .. plan.raidTitle .. "!|r", 2.4)
			else
				local missNames = {}
				for _, it in ipairs(missingItems) do
					table.insert(missNames, string.format("%dx %s", math.max(1, (it.qty or 1) - (it.haveTotal or 0)), it.name))
				end
				print("|cff38bdf8[Pluribus Consumables — " .. plan.raidTitle .. "]|r Fehlend: " .. table.concat(missNames, ", "))
				UI:ShowNotification("|cfffbbf24Einkaufsliste für " .. plan.raidTitle .. " im Chat ausgegeben.|r", 2.8)
			end
		end, #missingItems > 0)
		restockBtn:SetPoint("TOPRIGHT", sumCard, "TOPRIGHT", -10, -6)

		if UI.CreateVisualGauge then
			local gr, gg, gb = 0.24, 0.84, 0.48
			if readyPct < 50 then gr, gg, gb = 0.92, 0.34, 0.34
			elseif readyPct < 100 then gr, gg, gb = 0.94, 0.68, 0.20 end
			local ttLines = {
				{ left = "Bereit:", right = string.format("%d / %d (%d%%)", readyCount, totalCount, readyPct) },
				{ left = "Raid-Hinweis:", right = plan.raidTip or "-" },
			}
			for _, it in ipairs(missingItems) do
				table.insert(ttLines, {
					left = "  Fehlt: " .. tostring(it.name),
					right = string.format("|cfff87171%d / %d|r", it.haveTotal or 0, it.qty or 1),
				})
			end
			local rg = UI:CreateVisualGauge(sumCard, w - 20, 22, {
				pct = readyPct, r = gr, g = gg, b = gb,
				label = "Raid-Vorbereitung (" .. plan.raidTitle .. ")",
				rightText = string.format("%d / %d bereit", readyCount, totalCount),
				tooltipTitle = "Consumables-Status: " .. plan.raidTitle,
				tooltipLines = ttLines,
			})
			rg:SetPoint("BOTTOMLEFT", sumCard, "BOTTOMLEFT", 10, 8)
		end

		local listCard = UI:CreateCard(p, w, 344)
		listCard:SetPoint("TOPLEFT", sumCard, "BOTTOMLEFT", 0, -6)
		listCard:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -2, 2)
		local scroll = UI:CreateScrollFrame(listCard, "PluribusConsumablesScroll", w - 16, 330)
		scroll:SetPoint("TOPLEFT", listCard, "TOPLEFT", 8, -7)
		scroll:SetPoint("BOTTOMRIGHT", listCard, "BOTTOMRIGHT", -24, 7)

		local sc = scroll.content
		local cy = -2
		local rowW = math.max(540, w - 38)
		for idx, it in ipairs(plan.items) do
			local row = UI:CreateListRow(sc, rowW, 38, idx)
			row:SetPoint("TOPLEFT", sc, "TOPLEFT", 0, cy)

			local _, iLink, iQual = PluribusUtils:GetItemInfo(it.id)
			local slotIcon = UI:CreateItemSlot(row, 28, { itemID = it.id, link = iLink, quality = iQual or 2 })
			slotIcon:SetPoint("LEFT", row, "LEFT", 6, 0)

			local catCol = (it.cat == "Raid-Schutz" and "|cfffbbf24")
				or (it.cat == "Fläschchen" and "|cffc084fc")
				or (it.cat == "Waffe" and "|cff38bdf8")
				or "|cff94a3b8"
			local nameL = UI:CreateLabel(row, string.format("%s[%s]|r |cffffffff%s|r", catCol, it.cat, it.name), 1, 1, 1, "GameFontHighlightSmall")
			nameL:SetPoint("TOPLEFT", slotIcon, "TOPRIGHT", 8, -2)

			local whyL = UI:CreateLabel(row, tostring(it.reason or ""), 0.64, 0.74, 0.86, "GameFontHighlightSmall")
			whyL:SetPoint("BOTTOMLEFT", slotIcon, "BOTTOMRIGHT", 8, 2)

			local have = it.haveTotal or 0
			local want = math.max(1, it.qty or 1)
			local pct = math.min(100, math.floor((have / want) * 100 + 0.5))
			local br, bg, bb = 0.24, 0.84, 0.48
			if have == 0 then br, bg, bb = 0.92, 0.34, 0.34
			elseif have < want then br, bg, bb = 0.94, 0.68, 0.20 end

			if UI.CreateVisualGauge then
				local g = UI:CreateVisualGauge(row, 152, 20, {
					pct = pct, r = br, g = bg, b = bb,
					label = have >= want and "|cff4ade80Bereit|r" or string.format("%d / %d", have, want),
					rightText = "",
					tooltipTitle = it.name,
					tooltipLines = {
						{ left = "Taschen:", right = tostring(it.haveBags or 0) },
						{ left = "Gesamt (inkl. Bank):", right = tostring(have) },
						{ left = "Empfohlen für " .. plan.raidTitle .. ":", right = tostring(want) .. "x" },
						tostring(it.reason or ""),
					},
				})
				g:SetPoint("RIGHT", row, "RIGHT", -8, 0)
			end
			cy = cy - 40
		end
		sc:SetHeight(math.max(300, math.abs(cy) + 12))
	end
end

-- ============================================================================
-- PER-RAID & PER-CLASS/SPEC CONSUMABLES ENGINE (Warcraft Forever 1.60.1)
-- ============================================================================
local RAID_META = {
	mc     = { title = "Molten Core",          tip = "Feuerschutztränke (Ragnaros/Geddon) & Entfluchen/Reinigung" },
	onyxia = { title = "Onyxia's Lair",        tip = "Feuerschutztrank gegen Tiefen Atem + Onyxienschuppenumhang" },
	bwl    = { title = "Blackwing Lair",       tip = "Onyxienschuppenumhang Pflicht! Feuer- & Schattenschutz + Trank der Erholung" },
	zg     = { title = "Zul'Gurub (20er)",     tip = "Naturschutz & Giftentfernung (Venoxis/Hakkar)" },
	aq20   = { title = "Ruins of AQ (AQ20)",   tip = "Naturschutz & Arkanschutz (Moam/Ossirian)" },
	aq40   = { title = "Ahn'Qiraj (AQ40)",     tip = "Viel Naturschutz (Huhuran/Viscidus) + Schattenschutz (C'Thun) + LIPs" },
	naxx   = { title = "Naxxramas",            tip = "Frostschutz (Sapphiron/KT) + Schattenschutz (Loatheb) + Untoten-Öl/Wetzstein" },
}

function PluribusRaidCommand:GetRaidConsumablesForPlayer(raidKey)
	raidKey = RAID_META[raidKey] and raidKey or "mc"
	local meta = RAID_META[raidKey]
	local cls = (_G.PluribusHive and _G.PluribusHive.GetPlayerClass and _G.PluribusHive:GetPlayerClass()) or (select(2, UnitClass("player"))) or "WARRIOR"
	local specKey, specLabel = "Standard", cls
	if _G.PluribusGearAdvisor and _G.PluribusGearAdvisor.GetActiveProfile then
		local sk, prof = _G.PluribusGearAdvisor:GetActiveProfile()
		specKey = sk or specKey
		specLabel = (prof and prof.label) or specKey
	end

	-- Determine role archetype from class + talent spec
	local role = "MELEE"
	local roleLabel = "Nahkampf-DPS"
	if specKey == "Protection" or specKey == "FeralBear" then
		role, roleLabel = "TANK", "Tank"
	elseif specKey == "Holy" or specKey == "Restoration" then
		role, roleLabel = "HEALER", "Heiler"
	elseif cls == "HUNTER" then
		role, roleLabel = "HUNTER", "Jäger (Fernkampf)"
	elseif cls == "MAGE" or cls == "WARLOCK" or specKey == "Shadow" or specKey == "Elemental" or specKey == "Balance" then
		role, roleLabel = "CASTER", "Zauber-DPS"
	end

	local list = {}
	local function Add(id, name, cat, qty, reason)
		local haveBags = (GetItemCount and GetItemCount(id, false)) or 0
		local haveTotal = (GetItemCount and GetItemCount(id, true)) or haveBags
		table.insert(list, {
			id = id, name = name, cat = cat, qty = qty, reason = reason,
			haveBags = haveBags, haveTotal = haveTotal,
		})
	end

	-- 1. Role & Class Core Consumables
	if role == "TANK" then
		Add(13510, "Fläschchen der Titanen", "Fläschchen", 1, "+1200 Gesundheit — absoluter Pflicht-Puffer für Bosse")
		Add(13452, "Elixier des Mungos", "Elixier", 3, "+25 Beweglichkeit & +2% Krit (Ausweichen + Bedrohung)")
		Add(13445, "Elixier der überragenden Verteidigung", "Elixier", 3, "+450 Rüstung für geringeren Boss-Schaden")
		Add(13455, "Großer Steinschildtrank", "Trank", 5, "+2000 Rüstung für 2 Min bei schweren Boss-Phasen")
		Add(3825,  "Elixier der Seelenstärke", "Elixier", 3, "+120 Gesundheit (stapelt mit Titanen)")
		Add(20452, "Geräucherte Wüstenknödel", "Buff-Food", 5, "+20 Stärke für maximale Bedrohung")
		if cls == "WARRIOR" then
			Add(12404, "Verdichteter Wetzstein", "Waffe", 4, "+8 Waffenschaden für mehr Wut & Bedrohung")
		elseif cls == "PALADIN" then
			Add(20749, "Hervorragendes Zauberöl", "Waffe", 2, "+36 Zaubermacht für Weihe- & Heilig-Bedrohung")
		end
	elseif role == "HEALER" then
		Add(13511, "Fläschchen der destillierten Weisheit", "Fläschchen", 1, "+2000 Mana für lange Bosskämpfe")
		Add(20007, "Magierbluttrank", "Elixier", 3, "+12 Mana alle 5 Sek. (1 Std.)")
		Add(20748, "Hervorragendes Manaöl", "Waffe", 2, "+12 MP5 & +25 Heilung auf der Waffe")
		Add(13444, "Erheblicher Manatrank", "Trank", 10, "Sofortiges Mana in kritischen Heilphasen")
		Add(20520, "Dunkelrune", "Trank", 5, "Zusätzliches Mana auf eigenem Cooldown (stapelt mit Manatrank)")
		Add(13931, "Nachtflossensuppe", "Buff-Food", 6, "+8 Mana alle 5 Sek.")
	elseif role == "CASTER" then
		Add(13512, "Fläschchen der obersten Macht", "Fläschchen", 1, "+150 Zaubermacht für 2 Stunden")
		Add(13454, "Großes Arkanelixier", "Elixier", 3, "+35 Zaubermacht (Basis für alle Caster)")
		if cls == "MAGE" and specKey == "Fire" then
			Add(21546, "Elixier der großen Feuermacht", "Elixier", 3, "+40 Feuerzaubermacht (stapelt mit Arkanelixier)")
		elseif cls == "MAGE" then
			Add(17708, "Elixier der Frostmacht", "Elixier", 3, "+15 Frostzaubermacht")
		elseif cls == "WARLOCK" or specKey == "Shadow" then
			Add(9264, "Elixier der Schattenmacht", "Elixier", 3, "+40 Schattenzaubermacht (stapelt mit Arkanelixier)")
		end
		Add(20749, "Hervorragendes Zauberöl", "Waffe", 2, "+36 Zaubermacht & +1% Zauberkrit")
		Add(13444, "Erheblicher Manatrank", "Trank", 8, "Konstanter Mana-Nachschub bei langen Bossen")
		Add(20520, "Dunkelrune", "Trank", 4, "Extra-Mana ohne Trank-Cooldown")
		Add(13931, "Nachtflossensuppe", "Buff-Food", 5, "+8 MP5 für entspannte Rotation")
	elseif role == "HUNTER" then
		Add(13452, "Elixier des Mungos", "Elixier", 3, "+25 Beweglichkeit & +2% Krit")
		Add(20007, "Magierbluttrank", "Elixier", 3, "+12 MP5 für durchgehende Schüsse")
		Add(13928, "Gegrillter Kalmar", "Buff-Food", 6, "+10 Beweglichkeit")
		Add(13444, "Erheblicher Manatrank", "Trank", 6, "Mana-Nachschub in langen Kämpfen")
		Add(20520, "Dunkelrune", "Trank", 4, "Zusätzliches Mana auf eigenem CD")
	else -- MELEE
		Add(13452, "Elixier des Mungos", "Elixier", 3, "+25 Beweglichkeit & +2% Krit")
		Add(9206,  "Elixier der Riesen", "Elixier", 3, "+25 Stärke (Nahkampf-Angriffskraft)")
		Add(12820, "Winterfallfeuerwasser", "Elixier", 4, "+35 Nahkampf-Angriffskraft (20 Min)")
		Add(20452, "Geräucherte Wüstenknödel", "Buff-Food", 6, "+20 Stärke")
		if cls == "WARRIOR" then
			Add(13442, "Mächtiger Wuttrank", "Trank", 6, "Sofortige Wut + 60 Stärke im Execute/Burst")
		end
		if cls ~= "DRUID" then
			Add(12404, "Verdichteter Wetzstein", "Waffe", 4, "+8 Waffenschaden (oder Elementarwetzstein für Krit)")
		end
	end

	-- 2. Raid-Specific Protection & Encounter Consumables
	if raidKey == "mc" then
		Add(13457, "Großer Feuerschutztrank", "Raid-Schutz", 5, "Pflicht bei Ragnaros & Baron Geddon")
		Add(9030,  "Trank der Erholung", "Raid-Schutz", 3, "Entfernt Magie/Fluch/Gift (Lucifron/Gehennas)")
		Add(3387,  "Begrenzter Unverwundbarkeitstrank", "Raid-Schutz", 2, "Notfall-Aggro-Schutz bei Adds")
	elseif raidKey == "onyxia" then
		Add(13457, "Großer Feuerschutztrank", "Raid-Schutz", 3, "Schützt vor Feuerbällen & Tiefem Atem")
		Add(15138, "Umhang aus Onyxienschuppen", "Raid-Schutz", 1, "Reduziert Schattenflamme / Vorbereitung für BWL")
	elseif raidKey == "bwl" then
		Add(15138, "Umhang aus Onyxienschuppen", "Raid-Schutz", 1, "PFLICHT für Schattenflamme (Feuerschwinge bis Nefarian)")
		Add(13457, "Großer Feuerschutztrank", "Raid-Schutz", 6, "Vaelastrasz, Feuerschwinge & Flammenmaul")
		Add(13459, "Großer Schattenschutztrank", "Raid-Schutz", 3, "Nefarian Schattenflamme & Phase 2")
		Add(9030,  "Trank der Erholung", "Raid-Schutz", 4, "Chromaggus Brutgebrechen sofort entfernen")
	elseif raidKey == "zg" then
		Add(13458, "Großer Naturschutztrank", "Raid-Schutz", 3, "Hohepriester Venoxis & Hakkar Giftwolken")
		Add(5634,  "Trank der freien Aktion", "Raid-Schutz", 2, "Verhindert Betäubung bei Mandokir/Trash")
	elseif raidKey == "aq20" then
		Add(13458, "Großer Naturschutztrank", "Raid-Schutz", 3, "Buru & Ayamiss Gift-Schaden")
		Add(13461, "Großer Arkanschutztrank", "Raid-Schutz", 2, "Moam & Ossirian Arkanschaden")
	elseif raidKey == "aq40" then
		Add(13458, "Großer Naturschutztrank", "Raid-Schutz", 8, "Pflicht für Prinzessin Huhuran & Viscidus!")
		Add(13459, "Großer Schattenschutztrank", "Raid-Schutz", 4, "Zwillingsimperatoren & C'Thun")
		Add(3387,  "Begrenzter Unverwundbarkeitstrank", "Raid-Schutz", 5, "Lebensretter bei Sartura, Fankriss & Trash")
		Add(9030,  "Trank der Erholung", "Raid-Schutz", 4, "Entfernt Gift/Krankheit bei Viscidus & Huhuran")
	elseif raidKey == "naxx" then
		Add(13456, "Großer Frostschutztrank", "Raid-Schutz", 8, "Pflicht für Sapphiron & Kel'Thuzad!")
		Add(13459, "Großer Schattenschutztrank", "Raid-Schutz", 6, "Pflicht für Loatheb & Vier Reiter!")
		Add(13458, "Großer Naturschutztrank", "Raid-Schutz", 4, "Heigan & Maexxna Gift-Salve")
		if role == "CASTER" or role == "HEALER" then
			Add(23123, "Gesegnetes Zauberöl", "Waffe", 3, "+60 Zaubermacht gegen Untote (Naxxramas BiS!)")
		elseif role ~= "HUNTER" and cls ~= "DRUID" then
			Add(23122, "Geweihter Wetzstein", "Waffe", 4, "+100 Angriffskraft gegen Untote (Naxxramas BiS!)")
		end
		Add(3387,  "Begrenzter Unverwundbarkeitstrank", "Raid-Schutz", 5, "Notfallschutz bei Patchwerk, Anub & Trash")
	end

	return {
		raidKey = raidKey,
		raidTitle = meta.title,
		raidTip = meta.tip,
		cls = cls,
		specKey = specKey,
		specLabel = specLabel,
		role = role,
		roleLabel = roleLabel,
		items = list,
	}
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
