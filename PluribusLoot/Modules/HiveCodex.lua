-- Pluribus Codex: Attunement Chronicle, Instance Atlas & Encounter Journal
-- Original Pluribus Suite implementation for WoW Classic 1.12–1.15 & Warcraft Forever 1.60.1.
-- Credits & Community Inspiration:
--   * Attune (Classic attunement step-by-step quest/key progress & guild attunement sync)
--   * Blizzard Dungeon Journal / Classic Dungeon Journal (boss tactics by role & ability overview)
--   * Instance Atlas / Atlas (wing layouts, boss ordering, entrance coordinates & quick loot jumps)
--   * Quest & Zone Database Bridge via PluribusWowheadDB & HiveNetworkDB
-- Strict Lua 5.1, zero CLEU, 100% Blizzard-taint-free.

PluribusCodex = {
	initialized = false,
	window = nil,
	activeTab = "attune",    -- attune | journal | atlas | guild
	selectedChain = "mc",
	selectedInstance = "mc",
	guildAttunements = {},   -- [playerName] = { [chainId] = pct, ts = time() }
	config = {
		autoSyncGuild = true,
		showRoleTips = "ALL", -- ALL | TANK | HEALER | DPS
		announceComplete = true,
	},
}
_G.PluribusCodex = PluribusCodex

-- ============================================================================
-- 1. CLASSIC RAID & DUNGEON ATTUNEMENT CHAINS & KEYS (Attune Parity)
-- ============================================================================
PluribusCodex.ATTUNEMENTS = {
	{
		id = "mc",
		name = "Geschmolzener Kern (MC)",
		category = "Raid",
		faction = "Neutral",
		zone = "Burning Steppes", x = 29.4, y = 38.2,
		steps = {
			{ questID = 7848, title = "Einstimmung auf den Kern", note = "Kernfragment in BRD beim MC-Portal sammeln & bei Lothos abgeben." },
		},
	},
	{
		id = "bwl",
		name = "Pechschwingenhort (BWL)",
		category = "Raid",
		faction = "Neutral",
		zone = "Burning Steppes", x = 29.4, y = 38.2,
		steps = {
			{ questID = 7761, title = "Schwarzfausts Befehl", note = "Brief vom Rüstmeister vor UBRS looten, Drakkisaths Kugel berühren." },
		},
	},
	{
		id = "onyxia_a",
		name = "Onyxias Hort (Allianz)",
		category = "Raid",
		faction = "Alliance",
		zone = "Burning Steppes", x = 84.6, y = 68.8,
		itemKey = 16309, -- Drakefire Amulet
		steps = {
			{ questID = 4182, title = "Drachkin-Bedrohung", note = "Helendis Flussbau in Morgans Wacht (Brennende Steppe)." },
			{ questID = 4183, title = "Die wahren Meister (1)", note = "Brief nach Seenhain zu Magistrat Solomon bringen." },
			{ questID = 4184, title = "Die wahren Meister (2)", note = "Nach Sturmwind zu Hochlord Bolvar Fordragon." },
			{ questID = 4185, title = "Die wahren Meister (3)", note = "Mit Lady Katrana Prestor sprechen." },
			{ questID = 4186, title = "Die wahren Meister (4)", note = "Zurück nach Seenhain & Morgans Wacht." },
			{ questID = 4223, title = "Die wahren Meister (5)", note = "Marschall Maxwell in Morgans Wacht." },
			{ questID = 4224, title = "Die wahren Meister (6)", note = "Zerknitterte Notiz in BRD finden." },
			{ questID = 4241, title = "Marschall Windsor (BRD)", note = "Marschall Windsor im BRD-Gefängnis besuchen." },
			{ questID = 4242, title = "Verlorene Hoffnung", note = "Bericht an Marschall Maxwell." },
			{ questID = 4264, title = "Eine zerknitterte Notiz", note = "Drop von BRD-Mobs -> Windsor übergeben." },
			{ questID = 4282, title = "Ein Funken Hoffnung", note = "Infos von General Zornesschmied & Golemlord Argelmach." },
			{ questID = 4322, title = "Gefängnisausbruch!", note = "Marschall Windsor aus BRD eskortieren." },
			{ questID = 6402, title = "Treffen in Sturmwind", note = "Große Sturmwind-Parade mit Windsor!" },
			{ questID = 6403, title = "Die große Maskerade", note = "Lady Prestor entlarven -> Bolvar schickt nach Winterquell." },
			{ questID = 6502, title = "Blut des Schwarzdrachen-Champions", note = "General Drakkisath in UBRS töten -> Drachenfeueramulett!" },
		},
	},
	{
		id = "onyxia_h",
		name = "Onyxias Hort (Horde)",
		category = "Raid",
		faction = "Horde",
		zone = "Badlands", x = 5.8, y = 47.6,
		itemKey = 16309, -- Drakefire Amulet
		steps = {
			{ questID = 4903, title = "Befehl des Kriegsherrn", note = "Kriegsherr Bluthauer in Kargath -> LBRS Bosse + Dokumente." },
			{ questID = 4941, title = "Eitriggs Weisheit", note = "Mit Eitrigg & Thrall in Orgrimmar sprechen." },
			{ questID = 4974, title = "Für die Horde!", note = "Kriegshäuptling Rend Schwarzfaust in UBRS töten." },
			{ questID = 6566, title = "Was der Wind erzählt", note = "Thrall in Orgrimmar." },
			{ questID = 6567, title = "Der Champion der Horde", note = "Rexxar in Desolace / Feralas finden." },
			{ questID = 6568, title = "Das Testament von Rexxar", note = "Myranda die Vettel in den Westlichen Pestländern." },
			{ questID = 6569, title = "Augen der Täuschung", note = "20 Schwarze Drachkinaugen aus UBRS." },
			{ questID = 6570, title = "Glutschwinge", note = "Mit Glutschwinge in den Düstermarschen sprechen." },
			{ questID = 6582, title = "Die Prüfung der Schädel: Scryer/Somnus/Chronalis", note = "3 Welt-Drachen in Winterquell, Sumpf & Tanaris töten." },
			{ questID = 6584, title = "Die Prüfung der Schädel: Axtroz", note = "Axtroz im Sumpfland töten." },
			{ questID = 6585, title = "Aufstieg...", note = "Zurück zu Rexxar." },
			{ questID = 6601, title = "Blut des Schwarzdrachen-Champions", note = "General Drakkisath in UBRS töten -> Drachenfeueramulett!" },
		},
	},
	{
		id = "naxx",
		name = "Naxxramas (Die Nekropole)",
		category = "Raid",
		faction = "Neutral",
		zone = "Eastern Plaguelands", x = 81.6, y = 59.8,
		steps = {
			{ questID = 9121, title = "Die Schreckenszitadelle: Naxxramas", note = "Erzmagierin Angela Dosantos (Kapelle d. Lichts). Ehrfürchtig = Gratis!" },
		},
	},
	{
		id = "keys",
		name = "Dungeon-Schlüssel & Zepter",
		category = "Keys",
		faction = "Neutral",
		zone = "Eastern Plaguelands", x = 31.2, y = 15.8,
		steps = {
			{ itemID = 7146,  title = "Der scharlachrote Schlüssel", note = "Bibliothek (SM) -> Öffnet Waffenkammer & Kathedrale." },
			{ itemID = 9240,  title = "Hammer von Zul'Farrak", note = "Altar in Jintha'Alor (Hinterland) -> Beschwört Gahz'rilla." },
			{ itemID = 11000, title = "Schattenschmiedeschlüssel (BRD)", note = "Geist von Franclorn Schmiedevater (tot vor BRD)." },
			{ itemID = 17191, title = "Zepter von Celebras (Maraudon)", note = "Portal direkt zu Prinzessin Theradras." },
			{ itemID = 18249, title = "Mondsichelschlüssel (Düsterbruch)", note = "Pusillin in DM Ost -> Öffnet DM Nord & West." },
			{ itemID = 13704, title = "Skelettschlüssel (Scholomance)", note = "Questreihe in Zugwindlager / Bollwerk." },
			{ itemID = 12382, title = "Schlüssel zur Stadt (Stratholme)", note = "Magistrat Barthilas -> Öffnet Dienstboteneingang." },
			{ itemID = 12344, title = "Siegel des Aufstiegs (UBRS)", note = "3 Edelsteine aus LBRS + Emberstrife in Düstermarschen." },
		},
	},
}

-- ============================================================================
-- 2. INSTANCE ATLAS & ENCOUNTER JOURNAL DATABASE (Dungeon Journal + Instance Atlas)
-- ============================================================================
PluribusCodex.INSTANCES = {
	{
		id = "dm", name = "Die Todesminen", kind = "Dungeon", level = "17–24", players = 5,
		zone = "Westfall", x = 42.5, y = 71.7, atlasKey = "DM",
		layout = "1. Rhahk'Zor (Tor) -> 2. Sneed (Schredder) -> 3. Gilnid (Schmelze) -> 4. Kanonentor -> 5. Mr. Smite -> 6. Kapitän Grünhaut -> 7. Edwin van Cleef (Schiffdeck) -> Bonus: Krümel.",
		bosses = {
			{ name = "Mr. Smite", tank = "Bei 66% & 33% Stun — sofort Aggro halten nach Waffenwechsel!", heal = "Hoher Schaden in Phase 3 (Hammer).", dps = "Adds (2 Piraten) zuerst töten." },
			{ name = "Edwin van Cleef", tank = "2 Defias-Leibwächter am Start + 2 weitere bei 50% abspotten.", heal = "Starker Nahkampfschaden auf Tank bei Adds.", dps = "Adds fokussieren oder CC, dann Van Cleef." },
		},
	},
	{
		id = "sm", name = "Scharlachrotes Kloster (4 Flügel)", kind = "Dungeon", level = "30–42", players = 5,
		zone = "Tirisfal Glades", x = 85.3, y = 32.2, atlasKey = "SM",
		layout = "Friedhof (Lv30-34) | Bibliothek (Lv33-38, Schlüssel!) | Waffenkammer (Lv35-40, Herod) | Kathedrale (Lv37-42, Mograine & Weißsträhne).",
		bosses = {
			{ name = "Herod (Waffenkammer)", tank = "Bei 'Klingen des Lichts' (Wirbelwind) Abstand halten.", heal = "Nach dem Tod spawnen ~20 Novizen — Mana sparen.", dps = "Während Wirbelwind aus Nahkampf-Reichweite!" },
			{ name = "Mograine & Weißsträhne", tank = "Weißsträhne unterbrechen wenn sie Mograine wiederbelebt!", heal = "Tiefschlaf trifft alle — HoTs vorher setzen.", dps = "Nach Schlaf zuerst Weißsträhne nuken & kicken!" },
		},
	},
	{
		id = "zf", name = "Zul'Farrak", kind = "Dungeon", level = "44–50", players = 5,
		zone = "Tanaris", x = 38.7, y = 20.0, atlasKey = "ZF",
		layout = "Eingang -> Antu'sul (Ost) -> Theka -> Hexendoktor Zum'rah (Gräber!) -> Pyramiden-Event (Treppe!) -> Gahz'rilla (Gong) -> Häuptling Ukorz.",
		bosses = {
			{ name = "Pyramiden-Event", tank = "Oben auf der Treppe mit den NPCs verteidigen.", heal = "Wellen kommen nonstop — kurze Trinkpausen zwischen Wellen.", dps = "AoE auf die Trolle, dann Sergeant Bly nach dem Tor." },
			{ name = "Gahz'rilla", tank = "Mit dem Rücken zur Wand tanken (Knockback!).", heal = "Frost-Atem & Stomp gegenheilen.", dps = "Aufpassen bei Hochwerfen (Fallschaden)." },
		},
	},
	{
		id = "brd", name = "Schwarzfelstiefen (BRD)", kind = "Dungeon", level = "52–60", players = 5,
		zone = "Burning Steppes", x = 29.4, y = 38.2, atlasKey = "BRD",
		layout = "Gefängnis -> Arena (Gorosh!) -> Schattenschmiedeschloss -> General Zornesschmied -> Golemlord Argelmach -> Grimmiger Säufer (Bar) -> Flamelash -> Sieben Zwerge -> Lyzeum (Fackeln!) -> Imperator Dagran Thaurissan.",
		bosses = {
			{ name = "Lyzeum (Fackelraum)", tank = "Schnell durch die nicht-Elite-Wellen ziehen, Fackelträger töten.", heal = "Immer in Bewegung bleiben (schneller Respawn!).", dps = "Beide Feuerschalen mit den Fackeln entzünden." },
			{ name = "Imperator Thaurissan", tank = "Unterbrechen/Stun bei Avatar der Flamme.", heal = "Prinzessin Moira heilt (Kicken!) — wenn Quest aktiv, Moira am Leben lassen!", dps = "Moira nur unterbrechen, nicht töten falls Quest aktiv." },
		},
	},
	{
		id = "strat", name = "Stratholme (Lebend & Untot)", kind = "Dungeon", level = "58–60", players = 5,
		zone = "Eastern Plaguelands", x = 31.2, y = 15.8, atlasKey = "Strat",
		layout = "Haupteingang (Lebend): Scharlachroter Kreuzzug -> Balnazzar. Dienstboteneingang (Untot, 45-Min Baron Run!): 3 Ziggurats -> Ramstein -> Baron Totenschwur.",
		bosses = {
			{ name = "Baron Totenschwur", tank = "Todespakt-Skelette spotten/klicken, aus Todesaura ziehen.", heal = "Konstante Gruppen-Aura + Frostnova dispellen.", dps = "Skelette sofort töten bevor Baron sie heilend opfert!" },
		},
	},
	{
		id = "scholo", name = "Scholomance", kind = "Dungeon", level = "58–60", players = 5,
		zone = "Western Plaguelands", x = 69.4, y = 72.8, atlasKey = "Scholo",
		layout = "Eingangshalle -> Knochenkeller (Rattlegore -> Schlüssel!) -> Sichtkammer -> 6 Mini-Boss-Räume -> Dunkelmeister Gandling (Endboss).",
		bosses = {
			{ name = "Dunkelmeister Gandling", tank = "Bei Teleportation in Seitenraum schnell Skelette töten.", heal = "Fluch/Magie auf Tank im Blick behalten.", dps = "Wer teleportiert wird, sofort Adds im Raum klären." },
		},
	},
	{
		id = "mc", name = "Geschmolzener Kern (MC)", kind = "Raid 40", level = "60", players = 40,
		zone = "Burning Steppes", x = 29.4, y = 38.2, atlasKey = "MC",
		layout = "1. Lucifron -> 2. Magmadar -> 3. Gehennas -> 4. Garr -> 5. Baron Geddon -> 6. Shazzrah -> 7. Sulfuron -> 8. Golemagg -> 9. Majordomus -> 10. Ragnaros (7 Runen löschen!).",
		bosses = {
			{ name = "Baron Geddon", tank = "Im Tunnel tanken, bei Inferno rauslaufen.", heal = "Magie entzaubern + 'Lebende Bombe'-Ziel hochheilen!", dps = "Lebende Bombe = SOFORT aus dem Raid an die Wand laufen!" },
			{ name = "Ragnaros", tank = "Feuerresistenz (200+), 2 Tanks für Zorn von Ragnaros.", heal = "Melee-Knockback & Söhne der Flamme abfangen.", dps = "Nach 3 Min Söhne der Flamme sofort stunnend/verbannend töten!" },
		},
	},
	{
		id = "ony", name = "Onyxias Hort", kind = "Raid 40", level = "60", players = 40,
		zone = "Dustwallow Marsh", x = 52.8, y = 76.2, atlasKey = "Onyxia",
		layout = "Eingang (Drachenfeueramulett!) -> 4 Wächter -> Onyxias Kammer (3 Phasen).",
		bosses = {
			{ name = "Onyxia", tank = "P1: Nordwand. P3: Angst-Schutz / Berserkerwut für Fear!", heal = "P2: Feuerball-Ziele heilen. P3: Tank-Spikes nach Fear.", dps = "P2: Welpen töten & Tiefem Atem ausweichen! P3: Aggro-Reset!" },
		},
	},
	{
		id = "bwl", name = "Pechschwingenhort (BWL)", kind = "Raid 40", level = "60", players = 40,
		zone = "Burning Steppes", x = 29.4, y = 38.2, atlasKey = "BWL",
		layout = "1. Razorgore (Eier) -> 2. Vaelastrasz -> 3. Brutwächter -> 4. Feuerschwinge -> 5. Schattenschwinge -> 6. Flammenmaul -> 7. Chromaggus -> 8. Nefarian.",
		bosses = {
			{ name = "Vaelastrasz der Verdorbene", tank = "Tank-Rotation bei Brennendem Adrenalin!", heal = "Unendlich Mana (Essenz der Roten) — max. Heilung spammen!", dps = "HINTER den Hinterbeinen stehen! Aggro-Limit beachten!" },
			{ name = "Chromaggus", tank = "Alle 30s Atem ansagen — Raid versteckt sich hinter Ecke (LoS!).", heal = "5 Debuff-Typen (Magie/Fluch/Gift/Krankheit/Bronze) sofort dispellen!", dps = "Sanduhr für Bronze, Zauber-Schwäche ausnutzen!" },
			{ name = "Nefarian", tank = "Onyxia-Umhang anlegen! Krieger-Klassenruf = Extra-Schaden!", heal = "Priester-Klassenruf = KEINE Direkt-Heilung (nur Schild/Renew)!", dps = "P1 Adds, P2 Boss + Klassenrufe, P3 Knochenkonstrukte AoE." },
		},
	},
	{
		id = "zg", name = "Zul'Gurub (ZG)", kind = "Raid 20", level = "60", players = 20,
		zone = "Stranglethorn Vale", x = 52.2, y = 17.5, atlasKey = "ZG",
		layout = "5 Hohepriester (Jeklik, Venoxis, Mar'li, Thekal, Arlokk) -> Blutlord Mandokir -> Jin'do -> Hakkar der Seelenschinder.",
		bosses = {
			{ name = "Hakkar der Seelenschinder", tank = "2 Tanks für Gedankenkontrolle-Übergabe.", heal = "Vergiftetes Blut von Sohn von Hakkar NICHT entfernen vor Blutentzug!", dps = "Sohn von Hakkar direkt vor Blutentzug beim Raid töten!" },
		},
	},
	{
		id = "aq40", name = "Tempel von Ahn'Qiraj (AQ40)", kind = "Raid 40", level = "60", players = 40,
		zone = "Silithus", x = 28.6, y = 92.4, atlasKey = "AQ40",
		layout = "1. Skeram -> 2. Käfertrio -> 3. Sartura -> 4. Fankriss -> 5. Viscidus -> 6. Huhuran (Naturres!) -> 7. Zwillingsimperatoren -> 8. Ouro -> 9. C'Thun.",
		bosses = {
			{ name = "Prinzessin Huhuran", tank = "30% Raserei -> 15 Soaker mit hoher Naturresistenz (200+).", heal = "Gift-Salven & Schlaf-Dispels auf Soaker.", dps = "Alle Cooldowns für die 30%-Execute-Phase aufheben!" },
			{ name = "C'Thun", tank = "Augenstrahl: 10m Abstand halten! Niemand zusammen einlaufen!", heal = "Dunkler Glanz springt — feste Gruppen-Positionen im Kreis!", dps = "Tentakel > Magen-Tentakel > Schwächungsphase auf C'Thun!" },
		},
	},
	{
		id = "naxx", name = "Naxxramas", kind = "Raid 40", level = "60", players = 40,
		zone = "Eastern Plaguelands", x = 81.6, y = 59.8, atlasKey = "Naxx",
		layout = "Arachnidenviertel (Anub, Faerlina, Maexxna) | Seuchenviertel (Noth, Heigan, Loatheb) | Militärviertel (Razuvious, Gothik, 4 Reiter) | Konstruktviertel (Flickwerk, Grobbulus, Gluth, Thaddius) | Frostwyrmhort (Saphiron, Kel'Thuzad).",
		bosses = {
			{ name = "Flickwerk (Patchwerk)", tank = "Main Tank + 2–3 Hateful-Strike-Offtanks (höchste HP!).", heal = "Konstante Spam-Heilung auf die Hateful-Tanks!", dps = "Reiner DPS-Check (7 Min Enrage)." },
			{ name = "Thaddius", tank = "Feugen & Stalagg gleichzeitig töten, dann auf Plattform springen.", heal = "Nach Polaritätswechsel sofort alle heilen.", dps = "MINUS links, PLUS rechts! Nicht falsch stehen!" },
			{ name = "Kel'Thuzad", tank = "Frostblitz (Einzelziel) IMMER unterbrechen! P3 Wächter spotten.", heal = "Eisblock (Frostgrab) sofort hochheilen (104% HP in 4s)!", dps = "10m Abstand (Frostgrab!), aus Roten Rissen (Spalt) raus!" },
		},
	},
}

-- ============================================================================
-- Attunement Completion Logic & Guild Matrix Sync
-- ============================================================================
function PluribusCodex:SaveConfig()
	if PluribusStorageManager and PluribusStorageManager.SetAddonSetting then
		PluribusStorageManager:SetAddonSetting("PluribusCodex", "config", self.config)
	end
end

function PluribusCodex:LoadConfig()
	if PluribusStorageManager and PluribusStorageManager.GetAddonSetting then
		local saved = PluribusStorageManager:GetAddonSetting("PluribusCodex", "config")
		if type(saved) == "table" then
			for k, v in pairs(saved) do self.config[k] = v end
		end
	end
end

function PluribusCodex:IsStepComplete(step)
	if not step then return false end
	if step.itemID and GetItemCount then
		local cnt = GetItemCount(step.itemID, true) or 0
		if cnt > 0 then return true end
	end
	if step.questID then
		if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
			local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, step.questID)
			if ok and done then return true end
		elseif IsQuestFlaggedCompleted then
			local ok, done = pcall(IsQuestFlaggedCompleted, step.questID)
			if ok and done then return true end
		end
	end
	return false
end

function PluribusCodex:GetChainProgress(chain)
	if not chain then return 0, 0, 0 end
	if chain.itemKey and GetItemCount and (GetItemCount(chain.itemKey, true) or 0) > 0 then
		local tot = #(chain.steps or {})
		return tot, tot, 100
	end
	local done, tot = 0, #(chain.steps or {})
	for _, st in ipairs(chain.steps or {}) do
		if self:IsStepComplete(st) then done = done + 1 end
	end
	local pct = tot > 0 and math.floor((done / tot) * 100 + 0.5) or 0
	return done, tot, pct
end

function PluribusCodex:BroadcastMyAttunements()
	if not self.config.autoSyncGuild then return end
	local myName = (_G.PluribusHive and _G.PluribusHive.GetPlayerShortName and _G.PluribusHive:GetPlayerShortName()) or (UnitName and UnitName("player")) or "Player"
	local entry = { ts = time() }
	local parts = {}
	for _, ch in ipairs(self.ATTUNEMENTS) do
		local _, _, pct = self:GetChainProgress(ch)
		entry[ch.id] = pct
		table.insert(parts, ch.id .. "=" .. tostring(pct))
	end
	self.guildAttunements[myName] = entry
	if _G.PluribusHive and _G.PluribusHive.Send then
		pcall(_G.PluribusHive.Send, _G.PluribusHive, "ATTUNE", table.concat(parts, ","), "GUILD")
	end
end

function PluribusCodex:HandleHiveAttuneMessage(sender, payload)
	if not sender or not payload then return end
	local short = tostring(sender):gsub("%-.+$", "")
	local entry = self.guildAttunements[short] or {}
	entry.ts = time()
	for id, pctStr in tostring(payload):gmatch("([%w_]+)=(%d+)") do
		entry[id] = tonumber(pctStr) or 0
	end
	self.guildAttunements[short] = entry
end

-- ============================================================================
-- Unified Obsidian Codex Window (Attunements | Journal | Atlas | Guild Matrix)
-- ============================================================================
function PluribusCodex:CreateWindow()
	if self.window then return self.window end
	local UI = _G.PluribusUIFramework
	if not UI then return nil end

	local f = UI:CreateFrame("PluribusCodexWindow", UIParent, 760, 520, "Pluribus Codex", "Einstimmungen · Dungeon Journal · Instanz-Atlas · Gilden-Matrix")
	f:SetPoint("CENTER")

	local tabs = {
		{ id = "attune",  label = "Einstimmungen",     w = 148 },
		{ id = "journal", label = "Dungeon Journal",   w = 152 },
		{ id = "atlas",   label = "Instanz-Atlas",     w = 136 },
		{ id = "guild",   label = "Gilden-Matrix",     w = 138 },
	}
	f.tabBtns = {}
	local tx = 14
	for _, td in ipairs(tabs) do
		local b = UI:CreateButton(f.content, td.label, td.w, 24, function()
			PluribusCodex.activeTab = td.id
			PluribusCodex:RefreshWindow()
		end)
		b:SetPoint("TOPLEFT", f.content, "TOPLEFT", tx, -6)
		f.tabBtns[td.id] = b
		tx = tx + td.w + 6
	end

	local syncBtn = UI:CreateButton(f.content, "Gilde Sync", 92, 24, function()
		PluribusCodex:BroadcastMyAttunements()
		if _G.PluribusUIFramework then _G.PluribusUIFramework:ShowNotification("Einstimmungs-Fortschritt an Gilde gesendet!", 2.2) end
		PluribusCodex:RefreshWindow()
	end, true)
	syncBtn:SetPoint("TOPRIGHT", f.content, "TOPRIGHT", -14, -6)

	local body = CreateFrame("Frame", nil, f.content)
	body:SetPoint("TOPLEFT", f.content, "TOPLEFT", 12, -36)
	body:SetPoint("BOTTOMRIGHT", f.content, "BOTTOMRIGHT", -12, 10)
	f.body = body

	if UI.MakeResizable then
		UI:MakeResizable(f, {
			storageKey = "PluribusCodexWindow",
			minWidth = 660,
			minHeight = 400,
			maxWidth = 1360,
			maxHeight = 900,
			defaultWidth = 760,
			defaultHeight = 520,
			onResize = function(_, _, isFinal)
				if isFinal and f:IsVisible() then
					PluribusCodex:RefreshWindow()
				end
			end,
		})
	end

	f:Hide()
	self.window = f
	return f
end

function PluribusCodex:Open(tabId)
	if tabId then self.activeTab = tabId end
	local f = self:CreateWindow()
	if not f then return end
	f:Show()
	self:RefreshWindow()
end

function PluribusCodex:Toggle(tabId)
	local f = self:CreateWindow()
	if not f then return end
	if f:IsVisible() and (not tabId or tabId == self.activeTab) then
		f:Hide()
	else
		self:Open(tabId)
	end
end

function PluribusCodex:RefreshWindow()
	local f = self.window
	if not f or not f:IsVisible() then return end
	local UI = _G.PluribusUIFramework
	if not UI then return end

	for id, b in pairs(f.tabBtns or {}) do
		if b.SetActiveState then b:SetActiveState(id == self.activeTab) end
	end

	local p = f.body
	UI:ClearContainer(p)
	local w = math.max(600, math.floor((f:GetWidth() or 760) - 40))
	local tab = self.activeTab

	if tab == "attune" then
		-- Left chain list + right step checklist
		local leftCard = UI:CreateSection(p, "Raid-Einstimmungen & Schlüssel", 224, 444)
		leftCard:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2)

		local activeChain = self.ATTUNEMENTS[1]
		local ly = -28
		for idx, ch in ipairs(self.ATTUNEMENTS) do
			if ch.id == self.selectedChain then activeChain = ch end
			local d, t, pct = self:GetChainProgress(ch)
			local col = pct >= 100 and "|cff4ade80" or (pct > 0 and "|cfffbbf24" or "|cff94a3b8")
			local btn = UI:CreateButton(leftCard, string.format("%s (%s%d%%|r)", ch.name:sub(1, 20), col, pct), 206, 26, function()
				PluribusCodex.selectedChain = ch.id
				PluribusCodex:RefreshWindow()
			end)
			btn:SetPoint("TOPLEFT", leftCard, "TOPLEFT", 9, ly)
			if btn.SetActiveState then btn:SetActiveState(ch.id == self.selectedChain) end
			ly = ly - 30
		end

		local d, t, pct = self:GetChainProgress(activeChain)
		local rightCard = UI:CreateSection(p, string.format("%s — %d/%d (%d%%)", activeChain.name, d, t, pct), 488, 444)
		rightCard:SetPoint("TOPLEFT", leftCard, "TOPRIGHT", 8, 0)
		if rightCard.title then
			rightCard.title:SetWidth(346)
			if rightCard.title.SetWordWrap then rightCard.title:SetWordWrap(false) end
		end

		local routeBtn = UI:CreateButton(rightCard, "Route zum Start", 118, 20, function()
			if _G.PluribusHiveForever and _G.PluribusHiveForever.PlanJourneyTo then
				_G.PluribusHiveForever:PlanJourneyTo(activeChain.zone, activeChain.x, activeChain.y, activeChain.name)
			end
		end, true)
		routeBtn:SetPoint("TOPRIGHT", rightCard, "TOPRIGHT", -8, -4)

		local scroll = UI:CreateScrollFrame(rightCard, "PluribusCodexAttuneScroll", 472, 404)
		scroll:SetPoint("TOPLEFT", rightCard, "TOPLEFT", 8, -30)
		local sc = scroll.content
		local sy = -4
		for idx, st in ipairs(activeChain.steps or {}) do
			local done = self:IsStepComplete(st)
			local row = UI:CreateListRow(sc, 446, 38, idx)
			row:SetPoint("TOPLEFT", sc, "TOPLEFT", 2, sy)
			local icon = done and "|cff4ade80[[OK]]|r " or string.format("|cfffbbf24[%d]|r ", idx)
			local idTag = st.questID and (" |cff64748bQ#" .. st.questID .. "|r") or (st.itemID and (" |cff64748bItem#" .. st.itemID .. "|r") or "")
			local l1 = UI:CreateLabel(row, icon .. "|cffffffff" .. st.title .. "|r" .. idTag, 1, 1, 1, "GameFontHighlightSmall")
			l1:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
			local l2 = UI:CreateLabel(row, st.note or "", 0.72, 0.80, 0.90, "GameFontHighlightSmall")
			l2:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 4)
			sy = sy - 42
		end
		sc:SetHeight(math.max(390, math.abs(sy) + 12))

	elseif tab == "journal" or tab == "atlas" then
		local leftScroll = UI:CreateScrollFrame(p, "PluribusCodexInstListScroll", 214, 444)
		leftScroll:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2)
		local lsc = leftScroll.content
		local activeInst = self.INSTANCES[1]
		local ly = -4
		for _, inst in ipairs(self.INSTANCES) do
			if inst.id == self.selectedInstance then activeInst = inst end
			local tag = inst.kind:find("Raid") and "|cffa855f7[R]|r " or "|cff38bdf8[D]|r "
			local b = UI:CreateButton(lsc, tag .. inst.name:sub(1, 20), 188, 24, function()
				PluribusCodex.selectedInstance = inst.id
				PluribusCodex:RefreshWindow()
			end)
			b:SetPoint("TOPLEFT", lsc, "TOPLEFT", 4, ly)
			if b.SetActiveState then b:SetActiveState(inst.id == self.selectedInstance) end
			ly = ly - 28
		end
		lsc:SetHeight(math.max(420, math.abs(ly) + 12))

		local rightCard = UI:CreateSection(p, string.format("%s (Lv %s · %dP)", activeInst.name, activeInst.level, activeInst.players), 498, 444)
		rightCard:SetPoint("TOPLEFT", leftScroll, "TOPRIGHT", 8, 0)
		if rightCard.title then
			rightCard.title:SetWidth(306)
			if rightCard.title.SetWordWrap then rightCard.title:SetWordWrap(false) end
		end

		local lootBtn = UI:CreateButton(rightCard, "Loot-Tabelle", 98, 20, function()
			if _G.PluribusHiveAtlasLoot and _G.PluribusHiveAtlasLoot.Toggle then
				_G.PluribusHiveAtlasLoot:Toggle()
			end
		end, true)
		lootBtn:SetPoint("TOPRIGHT", rightCard, "TOPRIGHT", -8, -4)

		local routeBtn = UI:CreateButton(rightCard, "Route", 64, 20, function()
			if _G.PluribusHiveForever and _G.PluribusHiveForever.PlanJourneyTo then
				_G.PluribusHiveForever:PlanJourneyTo(activeInst.zone, activeInst.x, activeInst.y, activeInst.name)
			end
		end)
		routeBtn:SetPoint("RIGHT", lootBtn, "LEFT", -6, 0)

		local rScroll = UI:CreateScrollFrame(rightCard, "PluribusCodexDetailScroll", 482, 404)
		rScroll:SetPoint("TOPLEFT", rightCard, "TOPLEFT", 8, -30)
		local rsc = rScroll.content
		local ry = -4

		-- Instance Atlas Wing & Boss Order Card
		local atlasCard = UI:CreateCard(rsc, 456, 84)
		atlasCard:SetPoint("TOPLEFT", rsc, "TOPLEFT", 2, ry)
		local aHdr = UI:CreateLabel(atlasCard, string.format("|cff38bdf8Instanz-Atlas:|r Eingang in |cfffbbf24%s (%.1f, %.1f)|r", activeInst.zone, activeInst.x, activeInst.y), 1, 1, 1, "GameFontHighlightSmall")
		aHdr:SetPoint("TOPLEFT", atlasCard, "TOPLEFT", 8, -6)
		aHdr:SetWidth(440); aHdr:SetJustifyH("LEFT")
		local aBody = UI:CreateLabel(atlasCard, activeInst.layout or "", 0.84, 0.90, 0.96, "GameFontHighlightSmall")
		aBody:SetPoint("TOPLEFT", atlasCard, "TOPLEFT", 8, -24)
		aBody:SetWidth(440)
		aBody:SetJustifyH("LEFT")
		ry = ry - 92

		-- Boss Tactics by Role (Tank / Healer / DPS), honoring showRoleTips setting
		local roleFilter = (self.config and self.config.showRoleTips) or "ALL"
		for _, boss in ipairs(activeInst.bosses or {}) do
			local lines = {}
			if roleFilter == "ALL" or roleFilter == "TANK" then
				table.insert(lines, "|cfffbbf24[Tank]|r " .. tostring(boss.tank))
			end
			if roleFilter == "ALL" or roleFilter == "HEALER" then
				table.insert(lines, "|cff4ade80[Heiler]|r " .. tostring(boss.heal))
			end
			if roleFilter == "ALL" or roleFilter == "DPS" then
				table.insert(lines, "|cfff87171[DPS]|r " .. tostring(boss.dps))
			end
			local cardH = 30 + (#lines * 28)
			local bCard = UI:CreateSection(rsc, boss.name, 456, cardH)
			bCard:SetPoint("TOPLEFT", rsc, "TOPLEFT", 2, ry)
			for idxL, lineTxt in ipairs(lines) do
				local lbl = UI:CreateLabel(bCard, lineTxt, 0.92, 0.94, 0.98, "GameFontHighlightSmall")
				lbl:SetPoint("TOPLEFT", bCard, "TOPLEFT", 10, -26 - (idxL - 1) * 28)
				lbl:SetWidth(436); lbl:SetJustifyH("LEFT")
			end
			ry = ry - (cardH + 8)
		end
		rsc:SetHeight(math.max(390, math.abs(ry) + 12))

	elseif tab == "guild" then
		local hdr = UI:CreateLabel(p, "|cff38bdf8Gilden-Einstimmungs-Matrix|r — Live über HiveMind synchronisiert (MC · BWL · Onyxia · Naxxramas)", 1, 1, 1, "GameFontHighlightSmall")
		hdr:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -4)
		local scroll = UI:CreateScrollFrame(p, "PluribusCodexGuildScroll", w, 416)
		scroll:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -26)
		local sc = scroll.content
		local sy = -4
		local names = {}
		for nm in pairs(self.guildAttunements) do table.insert(names, nm) end
		table.sort(names)
		if #names == 0 then
			self:BroadcastMyAttunements()
			for nm in pairs(self.guildAttunements) do table.insert(names, nm) end
		end
		for idx, nm in ipairs(names) do
			local e = self.guildAttunements[nm] or {}
			local row = UI:CreateListRow(sc, w - 26, 26, idx)
			row:SetPoint("TOPLEFT", sc, "TOPLEFT", 2, sy)
			local function fmt(v)
				v = tonumber(v) or 0
				return (v >= 100 and "|cff4ade80100%|r") or (v > 0 and ("|cfffbbf24" .. v .. "%|r")) or "|cff64748b0%|r"
			end
			local ony = math.max(e.onyxia_a or 0, e.onyxia_h or 0)
			local txt = string.format("|cffffffff%-16s|r  MC: %s  ·  Onyxia: %s  ·  BWL: %s  ·  Naxx: %s  ·  Schlüssel: %s",
				nm:sub(1, 16), fmt(e.mc), fmt(ony), fmt(e.bwl), fmt(e.naxx), fmt(e.keys))
			local l = UI:CreateLabel(row, txt, 1, 1, 1, "GameFontHighlightSmall")
			l:SetPoint("LEFT", row, "LEFT", 8, 0)
			sy = sy - 28
		end
		sc:SetHeight(math.max(400, math.abs(sy) + 12))
	end
end

function PluribusCodex:Initialize()
	if self.initialized then return end
	self.initialized = true
	self:LoadConfig()

	if _G.PluribusHive and _G.PluribusHive.RegisterHandler then
		_G.PluribusHive:RegisterHandler("ATTUNE", function(sender, body)
			PluribusCodex:HandleHiveAttuneMessage(sender, body)
		end)
	end

	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_TURNED_IN" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" then
			if C_Timer and C_Timer.After then
				C_Timer.After(4, function() PluribusCodex:BroadcastMyAttunements() end)
			end
		elseif event == "QUEST_TURNED_IN" then
			PluribusCodex:BroadcastMyAttunements()
		end
	end)
end

return PluribusCodex
