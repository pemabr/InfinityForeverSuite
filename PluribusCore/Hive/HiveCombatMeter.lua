-- PluribusCore Integrated Combat Meter (HiveCombatMeter)
-- Self-contained real-time Damage (DPS), Healing (HPS) & Deaths tracker for WoW Classic Era / Forever 1.60.1
-- Strictly Lua 5.1 compatible, zero external addon dependencies.

local PluribusCombatMeter = {
	mode = "dps", -- dps | hps | deaths
	inCombat = false,
	startTime = nil,
	duration = 0,
	actors = {},  -- [name] = { name, class, damage, healing, deaths }
	deaths = {},  -- { { name, class, time, killer, spell, amount } }
	frame = nil,
	initialized = false,
	lastRefresh = 0,
}

_G.PluribusCombatMeter = PluribusCombatMeter
_G.PluribusHiveCombatMeter = PluribusCombatMeter

local function CleanName(raw)
	if not raw then return "Unknown" end
	return tostring(raw):gsub("%-.+$", "")
end

local function ResolveUnitClass(name)
	if not name then return "WARRIOR" end
	local clean = CleanName(name)
	if UnitName and UnitClass then
		if CleanName(UnitName("player")) == clean then
			local _, c = UnitClass("player")
			if c then return c end
		end
		if IsInRaid and IsInRaid() then
			local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
			for i = 1, math.min(40, n) do
				local u = "raid" .. i
				if UnitExists(u) and CleanName(UnitName(u)) == clean then
					local _, c = UnitClass(u)
					if c then return c end
				end
			end
		elseif GetNumGroupMembers or GetNumPartyMembers then
			local n = (GetNumGroupMembers and GetNumGroupMembers()) or (GetNumPartyMembers and GetNumPartyMembers()) or 0
			for i = 1, math.min(4, n) do
				local u = "party" .. i
				if UnitExists(u) and CleanName(UnitName(u)) == clean then
					local _, c = UnitClass(u)
					if c then return c end
				end
			end
		end
	end
	if _G.PluribusHive and _G.PluribusHive.members and _G.PluribusHive.members[clean] then
		return _G.PluribusHive.members[clean].class or "WARRIOR"
	end
	return "WARRIOR"
end

local function IsFriendlyGroupMember(flags, name)
	if not name then return false end
	if UnitName and CleanName(UnitName("player")) == CleanName(name) then
		return true
	end
	if flags and bit and bit.band then
		local affilMask = (COMBATLOG_OBJECT_AFFILIATION_MINE or 1)
			+ (COMBATLOG_OBJECT_AFFILIATION_PARTY or 2)
			+ (COMBATLOG_OBJECT_AFFILIATION_RAID or 4)
		if bit.band(flags, affilMask) > 0 then
			return true
		end
	end
	return false
end

local function EnsureActor(name)
	local clean = CleanName(name)
	local a = PluribusCombatMeter.actors[clean]
	if not a then
		a = {
			name = clean,
			class = ResolveUnitClass(clean),
			damage = 0,
			healing = 0,
			deaths = 0,
		}
		PluribusCombatMeter.actors[clean] = a
	end
	return a
end

function PluribusCombatMeter:GetDuration()
	if self.inCombat and self.startTime then
		return math.max(1, (GetTime and GetTime() or 0) - self.startTime)
	end
	return math.max(1, self.duration or 0)
end

function PluribusCombatMeter:Reset()
	self.actors = {}
	self.deaths = {}
	self.duration = 0
	self.startTime = self.inCombat and (GetTime and GetTime() or 0) or nil
	self:Refresh(true)
	if _G.PluribusUIFramework then
		_G.PluribusUIFramework:ShowNotification("Combat Meter Segment zurückgesetzt.", 2.0)
	end
end

function PluribusCombatMeter:GetSortedRows(mode)
	mode = mode or self.mode or "dps"
	local dur = self:GetDuration()
	local rows = {}
	if mode == "deaths" then
		for _, d in ipairs(self.deaths) do
			table.insert(rows, d)
		end
		return rows
	end
	for _, a in pairs(self.actors) do
		local total = (mode == "hps") and (a.healing or 0) or (a.damage or 0)
		if total > 0 then
			table.insert(rows, {
				name = a.name,
				class = a.class,
				total = total,
				perSec = total / dur,
			})
		end
	end
	table.sort(rows, function(x, y) return x.total > y.total end)
	return rows
end

function PluribusCombatMeter:FormatReport(mode, limit)
	mode = mode or self.mode or "dps"
	limit = limit or 5
	local dur = self:GetDuration()
	local rows = self:GetSortedRows(mode)
	local lines = {
		string.format("[Pluribus Combat Meter] %s (%.1fs)", mode == "hps" and "Healing (HPS)" or (mode == "deaths" and "Deaths" or "Damage (DPS)"), dur)
	}
	if mode == "deaths" then
		for i = 1, math.min(limit, #rows) do
			local d = rows[i]
			table.insert(lines, string.format("%d. %s — %s (%s)", i, d.name, d.killer or "Unknown", d.timeStr or ""))
		end
	else
		for i = 1, math.min(limit, #rows) do
			local r = rows[i]
			table.insert(lines, string.format("%d. %s: %d (%.1f/s)", i, r.name, math.floor(r.total), r.perSec))
		end
	end
	return lines
end

function PluribusCombatMeter:ReportToChat()
	local lines = self:FormatReport(self.mode, 5)
	if #lines <= 1 then
		if _G.PluribusUIFramework then
			_G.PluribusUIFramework:ShowNotification("Keine Kampfdaten im aktuellen Segment.", 2.0)
		end
		return
	end
	local channel = nil
	if IsInRaid and IsInRaid() then
		channel = "RAID"
	elseif GetNumGroupMembers and GetNumGroupMembers() > 1 then
		channel = "PARTY"
	end
	for _, ln in ipairs(lines) do
		if channel and SendChatMessage then
			pcall(SendChatMessage, ln, channel)
		else
			print("|cff38bdf8" .. ln .. "|r")
		end
	end
end

function PluribusCombatMeter:CreateWindow()
	if self.frame then return self.frame end
	local UI = _G.PluribusUIFramework
	if not UI then return nil end

	local f = UI:CreateFrame("PluribusCombatMeterFrame", UIParent, 480, 390, "Pluribus Combat Meter", "Live DPS · HPS · Deaths")
	f:SetPoint("CENTER", UIParent, "CENTER", 160, 0)

	local tabs = {
		{ id = "dps", label = "Damage (DPS)", w = 128 },
		{ id = "hps", label = "Healing (HPS)", w = 128 },
		{ id = "deaths", label = "Deaths", w = 90 },
	}
	f.tabBtns = {}
	local tx = 14
	for _, td in ipairs(tabs) do
		local b = UI:CreateButton(f.content, td.label, td.w, 24, function()
			PluribusCombatMeter.mode = td.id
			PluribusCombatMeter:Refresh(true)
		end)
		b:SetPoint("TOPLEFT", f.content, "TOPLEFT", tx, -6)
		f.tabBtns[td.id] = b
		tx = tx + td.w + 6
	end

	local durLbl = UI:CreateLabel(f.content, "|cff94a3b8Segment:|r Current  ·  |cff94a3b8Dauer:|r 0.0s", 0.82, 0.88, 0.96, "GameFontHighlightSmall")
	durLbl:SetPoint("TOPLEFT", f.content, "TOPLEFT", 14, -38)
	f.durLbl = durLbl

	local repBtn = UI:CreateButton(f.content, "Report", 70, 22, function()
		PluribusCombatMeter:ReportToChat()
	end, true)
	repBtn:SetPoint("TOPRIGHT", f.content, "TOPRIGHT", -14, -34)

	local rstBtn = UI:CreateButton(f.content, "Reset", 64, 22, function()
		PluribusCombatMeter:Reset()
	end)
	rstBtn:SetPoint("RIGHT", repBtn, "LEFT", -6, 0)

	local listCard = UI:CreateCard(f.content, 452, 272)
	listCard:SetPoint("TOPLEFT", f.content, "TOPLEFT", 14, -64)

	local scroll = UI:CreateScrollFrame(listCard, "PluribusCombatMeterScroll", 436, 258)
	scroll:SetPoint("TOPLEFT", listCard, "TOPLEFT", 8, -7)
	f.scroll = scroll

	f:Hide()
	self.frame = f
	return f
end

function PluribusCombatMeter:Refresh(force)
	local f = self.frame
	if not f or not f:IsVisible() then return end
	local now = GetTime and GetTime() or 0
	if not force and (now - (self.lastRefresh or 0)) < 0.35 then return end
	self.lastRefresh = now

	local UI = _G.PluribusUIFramework
	if not UI then return end

	for id, b in pairs(f.tabBtns or {}) do
		if b.SetActiveState then b:SetActiveState(id == self.mode) end
	end

	local dur = self:GetDuration()
	if f.durLbl then
		f.durLbl:SetText(string.format("|cff94a3b8Segment:|r %s  ·  |cff94a3b8Dauer:|r %.1fs",
			self.inCombat and "|cff4ade80Im Kampf|r" or "Aktuell", dur))
	end

	local sc = f.scroll.content
	UI:ClearContainer(sc)
	local rows = self:GetSortedRows(self.mode)
	if #rows == 0 then
		local empty = UI:CreateLabel(sc, "|cff94a3b8Noch keine Kampfdaten aufgezeichnet. Starte einen Kampf für Live-DPS/HPS.|r", nil, nil, nil, "GameFontHighlightSmall")
		empty:SetPoint("TOPLEFT", sc, "TOPLEFT", 8, -10)
		empty:SetWidth(400)
		sc:SetHeight(240)
		return
	end

	local y = -2
	if self.mode == "deaths" then
		for idx, d in ipairs(rows) do
			local row = UI:CreateListRow(sc, 412, 24, idx)
			row:SetPoint("TOPLEFT", sc, "TOPLEFT", 0, y)
			local _, _, _, hex = UI:GetClassColor(d.class)
			local lbl = UI:CreateLabel(row, string.format("|cff94a3b8%s|r  %s%s|r  |cfff87171getötet von %s|r",
				d.timeStr or "", hex, d.name, d.killer or "Unbekannt"), 1, 1, 1, "GameFontHighlightSmall")
			lbl:SetPoint("LEFT", row, "LEFT", 8, 0)
			y = y - 26
		end
	else
		local maxVal = rows[1].total > 0 and rows[1].total or 1
		local sumTotal = 0
		for _, r in ipairs(rows) do sumTotal = sumTotal + r.total end
		if sumTotal <= 0 then sumTotal = 1 end

		for idx, r in ipairs(rows) do
			local cr, cg, cb = UI:GetClassColor(r.class)
			local bar = UI:CreateStatusBar(sc, 412, 22, cr, cg, cb)
			bar:SetPoint("TOPLEFT", sc, "TOPLEFT", 0, y)
			local pct = (r.total / maxVal) * 100
			local share = (r.total / sumTotal) * 100
			bar:SetBarData(
				pct,
				string.format("%d. %s", idx, r.name),
				string.format("%d (%.1f/s · %.0f%%)", math.floor(r.total), r.perSec, share),
				cr, cg, cb
			)
			y = y - 25
		end
	end
	sc:SetHeight(math.max(240, math.abs(y) + 8))
end

function PluribusCombatMeter:Toggle(mode)
	if mode then self.mode = mode end
	local f = self:CreateWindow()
	if not f then return end
	if f:IsVisible() and not mode then
		f:Hide()
	else
		f:Show()
		self:Refresh(true)
	end
end

function PluribusCombatMeter:Show(mode)
	if mode then self.mode = mode end
	local f = self:CreateWindow()
	if not f then return end
	f:Show()
	self:Refresh(true)
end

function PluribusCombatMeter:OnCombatLogEvent(...)
	local subevent, sourceName, sourceFlags, destName, destFlags, a1, a2, a3, a4
	if CombatLogGetCurrentEventInfo then
		local _, se, _, _, sName, sFlags, _, _, dName, dFlags, _, p12, p13, p14, p15 = CombatLogGetCurrentEventInfo()
		subevent, sourceName, sourceFlags, destName, destFlags = se, sName, sFlags, dName, dFlags
		a1, a2, a3, a4 = p12, p13, p14, p15
	else
		local _, se, _, sName, sFlags, _, dName, dFlags, p9, p10, p11, p12 = ...
		subevent, sourceName, sourceFlags, destName, destFlags = se, sName, sFlags, dName, dFlags
		a1, a2, a3, a4 = p9, p10, p11, p12
	end
	if not subevent then return end

	if subevent == "SWING_DAMAGE" then
		if IsFriendlyGroupMember(sourceFlags, sourceName) then
			local amt = tonumber(a1) or 0
			if amt > 0 then
				local act = EnsureActor(sourceName)
				act.damage = act.damage + amt
				self:Refresh(false)
			end
		end
	elseif subevent == "SPELL_DAMAGE" or subevent == "RANGE_DAMAGE" or subevent == "SPELL_PERIODIC_DAMAGE" or subevent == "DAMAGE_SHIELD" then
		if IsFriendlyGroupMember(sourceFlags, sourceName) then
			local amt = tonumber(a4) or tonumber(a1) or 0
			if amt > 0 then
				local act = EnsureActor(sourceName)
				act.damage = act.damage + amt
				self:Refresh(false)
			end
		end
	elseif subevent == "SPELL_HEAL" or subevent == "SPELL_PERIODIC_HEAL" then
		if IsFriendlyGroupMember(sourceFlags, sourceName) then
			local amt = tonumber(a4) or tonumber(a1) or 0
			if amt > 0 then
				local act = EnsureActor(sourceName)
				act.healing = act.healing + amt
				self:Refresh(false)
			end
		end
	elseif subevent == "UNIT_DIED" then
		if IsFriendlyGroupMember(destFlags, destName) then
			local act = EnsureActor(destName)
			act.deaths = (act.deaths or 0) + 1
			table.insert(self.deaths, 1, {
				name = act.name,
				class = act.class,
				killer = sourceName and CleanName(sourceName) or "Combat",
				timeStr = date and date("%H:%M:%S") or "",
			})
			while #self.deaths > 40 do table.remove(self.deaths) end
			self:Refresh(true)
		end
	end
end

function PluribusCombatMeter:Initialize()
	if self.initialized then return end
	self.initialized = true

	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "PLAYER_REGEN_DISABLED")
	pcall(f.RegisterEvent, f, "PLAYER_REGEN_ENABLED")
	pcall(f.RegisterEvent, f, "COMBAT_LOG_EVENT_UNFILTERED")
	f:SetScript("OnEvent", function(_, event, ...)
		if event == "PLAYER_REGEN_DISABLED" then
			PluribusCombatMeter.inCombat = true
			PluribusCombatMeter.startTime = GetTime and GetTime() or 0
			PluribusCombatMeter.duration = 0
			PluribusCombatMeter.actors = {}
			PluribusCombatMeter.deaths = {}
			PluribusCombatMeter:Refresh(true)
		elseif event == "PLAYER_REGEN_ENABLED" then
			if PluribusCombatMeter.startTime then
				PluribusCombatMeter.duration = math.max(1, (GetTime and GetTime() or 0) - PluribusCombatMeter.startTime)
			end
			PluribusCombatMeter.inCombat = false
			PluribusCombatMeter:Refresh(true)
		elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
			PluribusCombatMeter:OnCombatLogEvent(...)
		end
	end)
end

return PluribusCombatMeter
