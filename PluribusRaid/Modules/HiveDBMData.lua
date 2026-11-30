-- PluribusHive DBM Classic Encounter Database (WoW Classic 1.12–1.15 & Warcraft Forever 1.60.1)
-- Covers ALL Classic Raids (MC, Onyxia, BWL, ZG, AQ20, AQ40, Naxxramas), World Bosses, Key Dungeons & PvP Battlegrounds
-- Includes EN + DE boss names, spell/yell/emote triggers, cooldown timers, phase HP markers, special warnings & range yards.

PluribusHiveDBMData = PluribusHiveDBMData or {
	RAIDS = {},
	RAID_ORDER = { "mc", "onyxia", "bwl", "zg", "aq20", "aq40", "naxx", "worldbosses", "dungeons", "pvp" },
	BOSS_BY_NAME = {},
	indexed = false,
}
_G.PluribusHiveDBMData = PluribusHiveDBMData

local R = PluribusHiveDBMData.RAIDS

local function AddGroup(key, name, subtitle, bosses)
	R[key] = {
		key = key,
		name = name,
		subtitle = subtitle or "",
		bosses = bosses or {},
	}
end

-- Helper schema for boss entry:
-- id, name, aliases (EN/DE), range (yards or nil), enrage (sec or nil), phases = { { hp = 65, msg = "..." } },
-- timers = { { key, label, cd, first, cat ("tank"|"aoe"|"interrupt"|"phase"|"special"|"curse"), icon, triggers = { ... }, warn = "..." } },
-- selfDebuffs = { { match = "living bomb", warn = "LEBENDE BOMBE AUF DIR — RAUSLAUFEN!", say = "LEBENDE BOMBE AUF MIR!", icon = 8 } }

-- ============================================================================
-- 1. MOLTEN CORE (Geschmolzener Kern)
-- ============================================================================
AddGroup("mc", "Molten Core (Geschmolzener Kern)", "40-Spieler Raid · 10 Bosse", {
	{
		id = "mc_lucifron", name = "Lucifron", aliases = { "lucifron" },
		timers = {
			{ key = "doom", label = "Drohende Verdammnis (Impending Doom)", cd = 20, first = 10, cat = "aoe", triggers = { "impending doom", "drohende verdammnis" }, warn = "Verdammnis! Sofort entfluchen/bannen!" },
			{ key = "curse", label = "Lucifrons Fluch (Curse)", cd = 15, first = 12, cat = "curse", triggers = { "lucifron's curse", "lucifrons fluch" }, warn = "Fluch entfernen (Magier/Druiden)!" },
		},
	},
	{
		id = "mc_magmadar", name = "Magmadar", aliases = { "magmadar" },
		timers = {
			{ key = "panic", label = "Panik (AoE Furcht)", cd = 30, first = 18, cat = "aoe", triggers = { "panic", "panik" }, warn = "Furcht kommt — Furchtschutz / Berserkerwut!" },
			{ key = "frenzy", label = "Raserei (Frenzy)", cd = 15, first = 15, cat = "special", triggers = { "frenzy", "raserei", "geht in raserei" }, warn = "RASEREI — Jäger Einlullender Schuss!" },
		},
	},
	{
		id = "mc_gehennas", name = "Gehennas", aliases = { "gehennas" },
		timers = {
			{ key = "curse", label = "Gehennas' Fluch (-75% Heilung)", cd = 28, first = 12, cat = "curse", triggers = { "gehennas' curse", "gehennas' fluch" }, warn = "Fluch sofort entfluchen!" },
			{ key = "rain", label = "Feuerregen (Rain of Fire)", cd = 12, first = 8, cat = "aoe", triggers = { "rain of fire", "feuerregen" }, warn = "RAUS AUS DEM FEUERREGEN!" },
		},
	},
	{
		id = "mc_garr", name = "Garr", aliases = { "garr" },
		timers = {
			{ key = "shackles", label = "Magmafesseln (Magma Shackles)", cd = 15, first = 10, cat = "aoe", triggers = { "magma shackles", "magmafesseln" } },
			{ key = "pulse", label = "Antimagiepuls (Dispel)", cd = 18, first = 14, cat = "special", triggers = { "antimagic pulse", "antimagiepuls" } },
		},
	},
	{
		id = "mc_geddon", name = "Baron Geddon", aliases = { "baron geddon" }, range = 12,
		timers = {
			{ key = "inferno", label = "Inferno (AoE Feuer)", cd = 21, first = 18, cat = "aoe", triggers = { "inferno" }, warn = "INFERNO — Nahkämpfer SOFORT RAUS!" },
			{ key = "bomb", label = "Lebende Bombe (Living Bomb)", cd = 14, first = 12, cat = "special", triggers = { "living bomb", "lebende bombe" }, warn = "Lebende Bombe verteilt!" },
			{ key = "mana", label = "Mana entzünden (Ignite Mana)", cd = 28, first = 20, cat = "curse", triggers = { "ignite mana", "mana entzünden" }, warn = "Mana-Debuff bannen!" },
		},
		selfDebuffs = {
			{ match = "living bomb", warn = "LEBENDE BOMBE AUF DIR — WEG VON DER GRUPPE!", say = "LEBENDE BOMBE AUF MIR!", icon = 8 },
			{ match = "lebende bombe", warn = "LEBENDE BOMBE AUF DIR — WEG VON DER GRUPPE!", say = "LEBENDE BOMBE AUF MIR!", icon = 8 },
		},
	},
	{
		id = "mc_shazzrah", name = "Shazzrah", aliases = { "shazzrah" },
		timers = {
			{ key = "blink", label = "Tor von Shazzrah (Blink)", cd = 45, first = 30, cat = "special", triggers = { "gate of shazzrah", "tor von shazzrah" }, warn = "BLINK — Tank spotten, Fernkämpfer raus!" },
			{ key = "cs", label = "Gegenzauber (Counterspell)", cd = 18, first = 14, cat = "interrupt", triggers = { "counterspell", "gegenzauber" } },
			{ key = "curse", label = "Shazzrahs Fluch", cd = 20, first = 10, cat = "curse", triggers = { "shazzrah's curse", "shazzrahs fluch" } },
		},
	},
	{
		id = "mc_sulfuron", name = "Sulfuron Harbinger", aliases = { "sulfuron harbinger", "sulfuronherold" },
		timers = {
			{ key = "heal", label = "Dunkle Besserung (Heal — Unterbrechen!)", cd = 12, first = 10, cat = "interrupt", triggers = { "dark mending", "dunkle besserung" }, warn = "UNTERBRECHEN: Dunkle Besserung!" },
			{ key = "spear", label = "Inspirieren", cd = 18, first = 14, cat = "special", triggers = { "inspire", "inspirieren" } },
		},
	},
	{
		id = "mc_golemagg", name = "Golemagg the Incinerator", aliases = { "golemagg the incinerator", "golemagg der verbrenner" },
		phases = { { hp = 10, msg = "Phase 2 (<10%) — Erdbeben! Alles zünden!" } },
		timers = {
			{ key = "quake", label = "Erdbeben (Earthquake)", cd = 10, first = 8, cat = "aoe", triggers = { "earthquake", "erdbeben" } },
		},
	},
	{
		id = "mc_majordomo", name = "Majordomo Executus", aliases = { "majordomo executus", "majordomus executus" },
		timers = {
			{ key = "shield", label = "Magie-/Schadensreflexion (10s)", cd = 30, first = 28, cat = "special", triggers = { "magic reflection", "magiereflexion", "damage shield", "schadensschild" }, warn = "REFLEXION AKTIV — Schaden/Zauber STOPPEN!" },
			{ key = "tp", label = "Teleport zu den Kohlen", cd = 25, first = 20, cat = "tank", triggers = { "teleport" } },
		},
	},
	{
		id = "mc_ragnaros", name = "Ragnaros", aliases = { "ragnaros" }, range = 10,
		timers = {
			{ key = "wrath", label = "Zorn von Ragnaros (Knockback)", cd = 28, first = 25, cat = "tank", triggers = { "wrath of ragnaros", "zorn von ragnaros", "taste the flames", "kostet die flammen" }, warn = "KNOCKBACK — Nahkämpfer kurz zurück!" },
			{ key = "submerge", label = "Abtauchen (Söhne der Flamme)", cd = 180, first = 180, cat = "phase", triggers = { "come forth, my servants", "kommt hervor, meine diener" }, warn = "ABTAUCHEN — Söhne der Flamme bannen/töten!" },
			{ key = "emerge", label = "Auftauchen (Ragnaros)", cd = 90, first = 0, cat = "phase", triggers = { "by fire be purged", "durch feuer gereinigt" } },
		},
	},
})

-- ============================================================================
-- 2. ONYXIA'S LAIR (Onyxias Hort)
-- ============================================================================
AddGroup("onyxia", "Onyxia's Lair (Onyxias Hort)", "40-Spieler Raid · 1 Boss", {
	{
		id = "onyxia", name = "Onyxia", aliases = { "onyxia" }, range = 10,
		phases = {
			{ hp = 65, msg = "Phase 2 (65%) — Onyxia hebt ab! Welpen & Tiefes Einatmen!" },
			{ hp = 40, msg = "Phase 3 (40%) — Landung! Furcht-Schutz bereithalten!" },
		},
		timers = {
			{ key = "breath", label = "Tiefes Einatmen (Deep Breath!)", cd = 35, first = 0, cat = "special", triggers = { "takes in a deep breath", "atmet tief ein", "deep breath", "tiefer atemzug" }, warn = "TIEFES EINATMEN — SOFORT ZUR SEITE LAUFEN!!" },
			{ key = "fear", label = "Dröhnendes Gebrüll (Fear)", cd = 25, first = 0, cat = "aoe", triggers = { "bellowing roar", "dröhnendes gebrüll" }, warn = "FURCHT — Furchtschutz / Berserkerwut!" },
			{ key = "wing", label = "Flügelstoß (Wing Buffet)", cd = 18, first = 15, cat = "tank", triggers = { "wing buffet", "flügelstoß" } },
		},
	},
})

-- ============================================================================
-- 3. BLACKWING LAIR (Pechschwingenhort)
-- ============================================================================
AddGroup("bwl", "Blackwing Lair (Pechschwingenhort)", "40-Spieler Raid · 8 Bosse", {
	{
		id = "bwl_razorgore", name = "Razorgore the Untamed", aliases = { "razorgore the untamed", "feuernova", "razorgore der ungezähmte" },
		timers = {
			{ key = "conflag", label = "Feuersbrunst (Conflagration)", cd = 20, first = 15, cat = "aoe", triggers = { "conflagration", "feuersbrunst" } },
		},
	},
	{
		id = "bwl_vael", name = "Vaelastrasz the Corrupt", aliases = { "vaelastrasz the corrupt", "vaelastrasz der verdorbene" }, range = 10,
		timers = {
			{ key = "adrenaline", label = "Brennendes Adrenalin", cd = 15, first = 15, cat = "special", triggers = { "burning adrenaline", "brennendes adrenalin" }, warn = "Brennendes Adrenalin!" },
			{ key = "breath", label = "Flammenatem (Flame Breath)", cd = 10, first = 8, cat = "tank", triggers = { "flame breath", "flammenatem" } },
		},
		selfDebuffs = {
			{ match = "burning adrenaline", warn = "BRENNENDES ADRENALIN AUF DIR — BOMBENPLATZ!", say = "BRENNENDES ADRENALIN AUF MIR!", icon = 8 },
			{ match = "brennendes adrenalin", warn = "BRENNENDES ADRENALIN AUF DIR — BOMBENPLATZ!", say = "BRENNENDES ADRENALIN AUF MIR!", icon = 8 },
		},
	},
	{
		id = "bwl_broodlord", name = "Broodlord Lashlayer", aliases = { "broodlord lashlayer", "brutwächter dreschbringer" },
		timers = {
			{ key = "ms", label = "Tödlicher Stoß (Mortal Strike)", cd = 25, first = 18, cat = "tank", triggers = { "mortal strike", "tödlicher stoß" }, warn = "Tödlicher Stoß auf Tank!" },
			{ key = "blast", label = "Druckwelle (Blast Wave)", cd = 22, first = 14, cat = "aoe", triggers = { "blast wave", "druckwelle" } },
			{ key = "knock", label = "Wegschlagen (Aggro-Drop)", cd = 20, first = 12, cat = "tank", triggers = { "knock away", "wegschlagen" } },
		},
	},
	{
		id = "bwl_firemaw", name = "Firemaw / Ebonroc / Flamegor", aliases = { "firemaw", "feuerschwinge", "ebonroc", "schattenschwinge", "flamegor", "flammenmaul" },
		timers = {
			{ key = "wing", label = "Flügelstoß (Wing Buffet — Off-Tank Spot!)", cd = 30, first = 28, cat = "tank", triggers = { "wing buffet", "flügelstoß" }, warn = "FLÜGELSTOSS — Off-Tank spotten!" },
			{ key = "sflame", label = "Schattenflamme (Shadow Flame)", cd = 18, first = 15, cat = "special", triggers = { "shadow flame", "schattenflamme" }, warn = "SCHATTENFLAMME — Onyxia-Umhang!" },
			{ key = "frenzy", label = "Raserei (Flamegor — Einlullen!)", cd = 10, first = 10, cat = "special", triggers = { "frenzy", "raserei" }, warn = "RASEREI — Einlullender Schuss!" },
		},
	},
	{
		id = "bwl_chromaggus", name = "Chromaggus", aliases = { "chromaggus" },
		phases = { { hp = 20, msg = "Enrage (<20%) — Alles zünden!" } },
		timers = {
			{ key = "breath1", label = "Atem #1 (Verstecken!)", cd = 60, first = 30, cat = "special", triggers = { "incinerate", "time lapse", "corrosive acid", "ignite flesh", "frost burn", "zeitraffer", "einäschern", "ätzende säure", "fleisch entzünden", "frostbeulen" }, warn = "ATEM — SOFORT IN DECKUNG (LoS)!" },
			{ key = "frenzy", label = "Raserei (Einlullender Schuss!)", cd = 15, first = 15, cat = "special", triggers = { "frenzy", "raserei" }, warn = "RASEREI — Jäger Einlullen!" },
		},
	},
	{
		id = "bwl_nefarian", name = "Nefarian", aliases = { "nefarian", "lord victor nefarius" },
		phases = {
			{ hp = 20, msg = "Phase 3 (<20%) — Knochenkonstrukte erwachen! AoE!" },
		},
		timers = {
			{ key = "classcall", label = "Klassenruf (Class Call)", cd = 30, first = 25, cat = "phase", triggers = { "paladins", "warriors", "mages", "priests", "rogues", "hunters", "warlocks", "druids", "shamans", "paladine", "krieger", "magier", "priester", "schurken", "jäger", "hexenmeister", "druiden", "schamanen" }, warn = "KLASSENRUF AKTIV — Klassen-Mechanik beachten!" },
			{ key = "fear", label = "Dröhnendes Gebrüll (Fear)", cd = 30, first = 25, cat = "aoe", triggers = { "bellowing roar", "dröhnendes gebrüll" }, warn = "FURCHT — Furchtschutz!" },
			{ key = "sflame", label = "Schattenflamme", cd = 18, first = 12, cat = "special", triggers = { "shadow flame", "schattenflamme" } },
		},
	},
})

-- ============================================================================
-- 4. ZUL'GURUB (20-Spieler)
-- ============================================================================
AddGroup("zg", "Zul'Gurub", "20-Spieler Raid · 8 Bosse", {
	{
		id = "zg_jeklik", name = "High Priestess Jeklik", aliases = { "high priestess jeklik", "hohepriesterin jeklik" },
		phases = { { hp = 50, msg = "Phase 2 (50%) — Großes Heilen UNTERBRECHEN!" } },
		timers = {
			{ key = "heal", label = "Große Heilung (UNTERBRECHEN!)", cd = 20, first = 12, cat = "interrupt", triggers = { "great heal", "große heilung" }, warn = "UNTERBRECHEN: Große Heilung!" },
			{ key = "bomb", label = "Feuerbomben (Bewegen!)", cd = 15, first = 10, cat = "aoe", triggers = { "throw liquid fire", "flüssiges feuer" } },
		},
	},
	{
		id = "zg_mandokir", name = "Bloodlord Mandokir", aliases = { "bloodlord mandokir", "blutfürst mandokir" },
		timers = {
			{ key = "gaze", label = "Bedrohlicher Blick (STOP ATTACK!)", cd = 30, first = 25, cat = "special", triggers = { "i'm keeping my eye on you", "ich behalte euch im auge", "threatening gaze", "bedrohlicher blick" }, warn = "BLICK — NICHT BEWEGEN & NICHT ANGREIFEN!" },
			{ key = "ww", label = "Wirbelwind (Whirlwind)", cd = 18, first = 15, cat = "aoe", triggers = { "whirlwind", "wirbelwind" } },
		},
	},
	{
		id = "zg_thekal", name = "High Priest Thekal", aliases = { "high priest thekal", "hohepriester thekal" },
		timers = {
			{ key = "heal", label = "Große Heilung (Zelot Lor'Khan — Unterbrechen!)", cd = 16, first = 12, cat = "interrupt", triggers = { "great heal", "große heilung" }, warn = "UNTERBRECHEN: Große Heilung!" },
			{ key = "frenzy", label = "Raserei (Tiger-Phase)", cd = 15, first = 15, cat = "special", triggers = { "frenzy", "raserei" } },
		},
	},
	{
		id = "zg_hakkar", name = "Hakkar the Soulflayer", aliases = { "hakkar", "hakkar der seelenschinder" }, enrage = 600,
		timers = {
			{ key = "siphon", label = "Bluttrinker (Blood Siphon — Sohn töten!)", cd = 90, first = 90, cat = "phase", triggers = { "blood siphon", "bluttrinker" }, warn = "BLUTTRINKER — Giftwolke holen!" },
			{ key = "mc", label = "Wahnsinn verursachen (MC)", cd = 22, first = 18, cat = "special", triggers = { "cause insanity", "wahnsinn verursachen" }, warn = "Gedankenkontrolle — Off-Tank/Sheep!" },
		},
	},
})

-- ============================================================================
-- 5. RUINS OF AHN'QIRAJ (AQ20)
-- ============================================================================
AddGroup("aq20", "Ruins of Ahn'Qiraj (AQ20)", "20-Spieler Raid · 6 Bosse", {
	{
		id = "aq20_kurinnaxx", name = "Kurinnaxx", aliases = { "kurinnaxx" },
		phases = { { hp = 30, msg = "Enrage (<30%) — Tank-Cooldowns!" } },
		timers = {
			{ key = "trap", label = "Sandfalle (Sand Trap — Ausweichen!)", cd = 10, first = 8, cat = "aoe", triggers = { "sand trap", "sandfalle" }, warn = "SANDFALLE — Rauslaufen!" },
			{ key = "wound", label = "Tödliche Wunde (Tank-Wechsel)", cd = 12, first = 10, cat = "tank", triggers = { "mortal wound", "tödliche wunde" } },
		},
	},
	{
		id = "aq20_moam", name = "Moam", aliases = { "moam" },
		timers = {
			{ key = "stone", label = "Steinform & Manascheusale", cd = 90, first = 90, cat = "phase", triggers = { "energize", "bristles with energy", "vor energie" }, warn = "STEINFORM — Manascheusale bannen/töten!" },
		},
	},
	{
		id = "aq20_ossirian", name = "Ossirian the Unscarred", aliases = { "ossirian the unscarred", "ossirian der narbenlose" },
		timers = {
			{ key = "supreme", label = "Stärke von Ossirian (Kristall klicken!)", cd = 45, first = 45, cat = "special", triggers = { "strength of ossirian", "stärke von ossirian", "weakness", "schwäche" }, warn = "KRISTALL KLICKEN — Schwäche erneuern!" },
			{ key = "winds", label = "Einhüllende Winde (Tank-Wechsel)", cd = 20, first = 18, cat = "tank", triggers = { "enveloping winds", "einhüllende winde" } },
		},
	},
})

-- ============================================================================
-- 6. TEMPLE OF AHN'QIRAJ (AQ40)
-- ============================================================================
AddGroup("aq40", "Temple of Ahn'Qiraj (AQ40)", "40-Spieler Raid · 9 Bosse", {
	{
		id = "aq40_skeram", name = "The Prophet Skeram", aliases = { "the prophet skeram", "der prophet skeram" },
		phases = {
			{ hp = 75, msg = "Split (75%) — Klone sofort unterbrechen & töten!" },
			{ hp = 50, msg = "Split (50%) — Klone sofort unterbrechen & töten!" },
			{ hp = 25, msg = "Split (25%) — Klone sofort unterbrechen & töten!" },
		},
		timers = {
			{ key = "ae", label = "Arkane Explosion (UNTERBRECHEN!)", cd = 12, first = 10, cat = "interrupt", triggers = { "arcane explosion", "arkane explosion" }, warn = "UNTERBRECHEN: Arkane Explosion!" },
			{ key = "mc", label = "Wahre Erfüllung (MC — Sheep!)", cd = 22, first = 18, cat = "special", triggers = { "true fulfillment", "wahre erfüllung" }, warn = "MC — Sofort verwandeln/fearen!" },
		},
	},
	{
		id = "aq40_sartura", name = "Battleguard Sartura", aliases = { "battleguard sartura", "schlachtwache sartura" },
		phases = { { hp = 20, msg = "Enrage (<20%) — Stunnen & Finishen!" } },
		timers = {
			{ key = "ww", label = "Wirbelwind (Whirlwind!)", cd = 22, first = 15, cat = "aoe", triggers = { "whirlwind", "wirbelwind" }, warn = "WIRBELWIND — Abstand halten / Stun!" },
		},
	},
	{
		id = "aq40_huhuran", name = "Princess Huhuran", aliases = { "princess huhuran", "prinzessin huhuran" }, range = 10,
		phases = { { hp = 30, msg = "BERSERK (<30%) — NATURRESI-SOAKER VOR & ALLES ZÜNDEN!!" } },
		timers = {
			{ key = "frenzy", label = "Raserei (Einlullender Schuss!)", cd = 15, first = 12, cat = "special", triggers = { "frenzy", "raserei" }, warn = "RASEREI — Einlullender Schuss!" },
			{ key = "sting", label = "Stich des Flügeldrachen (Schlaf)", cd = 25, first = 20, cat = "curse", triggers = { "wyvern sting", "stich des flügeldrachen" } },
		},
	},
	{
		id = "aq40_twins", name = "Twin Emperors (Vek'lor & Vek'nilash)", aliases = { "emperor vek'lor", "emperor vek'nilash", "imperator vek'lor", "imperator vek'nilash" }, enrage = 900,
		timers = {
			{ key = "tp", label = "Zwillings-Teleport (Aggro-Reset!)", cd = 30, first = 30, cat = "phase", triggers = { "twin teleport", "zwillingsteleport" }, warn = "TELEPORT — Nahkämpfer raus, Tanks übernehmen!" },
			{ key = "strike", label = "Aus dem Gleichgewicht bringen", cd = 12, first = 10, cat = "tank", triggers = { "unbalancing strike", "aus dem gleichgewicht" } },
		},
	},
	{
		id = "aq40_ouro", name = "Ouro", aliases = { "ouro" },
		phases = { { hp = 20, msg = "Enrage (<20%) — Kein Abtauchen mehr, Vollgas!" } },
		timers = {
			{ key = "sweep", label = "Feger (Sweep — Nahkämpfer raus!)", cd = 21, first = 20, cat = "aoe", triggers = { "sweep", "feger" }, warn = "FEGER — Nahkämpfer sofort raus!" },
			{ key = "blast", label = "Sandstoß (Sand Blast)", cd = 23, first = 20, cat = "tank", triggers = { "sand blast", "sandstoß" } },
			{ key = "sub", label = "Abtauchen (Submerge)", cd = 90, first = 90, cat = "phase", triggers = { "submerge", "abtauchen" } },
		},
	},
	{
		id = "aq40_cthun", name = "C'Thun", aliases = { "c'thun", "eye of c'thun", "auge von c'thun" }, range = 10,
		timers = {
			{ key = "glare", label = "Dunkler Blick (Dark Glare — ROTIEREN!)", cd = 86, first = 45, cat = "special", triggers = { "dark glare", "dunkler blick" }, warn = "DUNKLER BLICK — IM KREIS ROTIEREN!!" },
			{ key = "claw", label = "Riesiges Klauententakel", cd = 60, first = 10, cat = "phase", triggers = { "giant claw", "riesiges klauententakel" } },
			{ key = "eye", label = "Riesiges Augententakel (Unterbrechen!)", cd = 60, first = 40, cat = "interrupt", triggers = { "giant eye", "riesiges augententakel" }, warn = "AUGENTENTAKEL — Sofort unterbrechen & töten!" },
			{ key = "weak", label = "C'Thun GESCHWÄCHT (45s Vollgas!)", cd = 45, first = 0, cat = "phase", triggers = { "is weakened", "ist geschwächt" }, warn = "C'THUN GESCHWÄCHT — ALLE COOLDOWNS ZÜNDEN!!" },
		},
	},
})

-- ============================================================================
-- 7. NAXXRAMAS (40-Spieler · Alle Viertel)
-- ============================================================================
AddGroup("naxx", "Naxxramas", "40-Spieler Raid · 15 Bosse", {
	{
		id = "naxx_anub", name = "Anub'Rekhan", aliases = { "anub'rekhan" },
		timers = {
			{ key = "locust", label = "Heuschreckenschwarm (Locust Swarm!)", cd = 90, first = 90, cat = "special", triggers = { "locust swarm", "heuschreckenschwarm" }, warn = "HEUSCHRECKENSCHWARM — Kiten & raus!" },
			{ key = "impale", label = "Aufspießen (Impale)", cd = 15, first = 12, cat = "aoe", triggers = { "impale", "aufspießen" } },
		},
	},
	{
		id = "naxx_faerlina", name = "Grand Widow Faerlina", aliases = { "grand widow faerlina", "großwitwe faerlina" },
		timers = {
			{ key = "frenzy", label = "Raserei (Anbeter-Opfer / MC!)", cd = 60, first = 60, cat = "special", triggers = { "frenzy", "raserei" }, warn = "RASEREI — Anbeter jetzt opfern!" },
			{ key = "rain", label = "Feuerregen", cd = 16, first = 10, cat = "aoe", triggers = { "rain of fire", "feuerregen" }, warn = "RAUS AUS DEM FEUERREGEN!" },
		},
	},
	{
		id = "naxx_maexxna", name = "Maexxna", aliases = { "maexxna" },
		phases = { { hp = 30, msg = "Enrage (<30%) — Tank-Shieldwall & Vollgas!" } },
		timers = {
			{ key = "spray", label = "Gespinstschauer (Web Spray — HoTs!)", cd = 40, first = 40, cat = "special", triggers = { "web spray", "gespinstschauer" }, warn = "GESPINSTSCHAUER — Tank vorheilen!" },
			{ key = "wrap", label = "Einspinnen (Web Wrap — Befreien!)", cd = 40, first = 20, cat = "aoe", triggers = { "web wrap", "einspinnen" }, warn = "Kokons an der Wand zerstören!" },
			{ key = "spiders", label = "Maexxna-Spinnlinge (AoE)", cd = 40, first = 30, cat = "phase", triggers = { "spiderling", "spinnling" } },
		},
	},
	{
		id = "naxx_heigan", name = "Heigan the Unclean", aliases = { "heigan the unclean", "heigan der unreine" },
		timers = {
			{ key = "dance", label = "Tanz-Phase (Balkon — 45s Safety Dance!)", cd = 135, first = 90, cat = "phase", triggers = { "the end is upon you", "euer ende ist nah", "teleport" }, warn = "SAFETY DANCE — Auf die Plattform / Tanzen!" },
			{ key = "curse", label = "Seuchenfluch (Sofort entfluchen!)", cd = 18, first = 12, cat = "curse", triggers = { "decrepit fever", "entkräftendes fieber" } },
		},
	},
	{
		id = "naxx_loatheb", name = "Loatheb", aliases = { "loatheb" }, range = 10,
		timers = {
			{ key = "doom", label = "Unausweichliches Schicksal (Doom)", cd = 30, first = 120, cat = "aoe", triggers = { "inevitable doom", "unausweichliches schicksal" }, warn = "DOOM — Schattenschutz / Gesundheitsstein!" },
			{ key = "spore", label = "Spore spawnt (+50% Crit)", cd = 13, first = 13, cat = "special", triggers = { "summon spore", "spore" } },
		},
	},
	{
		id = "naxx_razuvious", name = "Instructor Razuvious", aliases = { "instructor razuvious", "instrukteur razuvious" },
		timers = {
			{ key = "shout", label = "Unterbrechender Schrei (LoS / Mana!)", cd = 25, first = 25, cat = "aoe", triggers = { "disrupting shout", "unterbrechender schrei" }, warn = "SCHREI — Mana-Klassen aufpassen!" },
		},
	},
	{
		id = "naxx_4h", name = "The Four Horsemen", aliases = { "highlord mograine", "thane korth'azz", "lady blaumeux", "sir zeliek", "hochlord mograine" },
		timers = {
			{ key = "mark", label = "Mal der Reiter (ROTATION!)", cd = 12, first = 20, cat = "special", triggers = { "mark of", "mal von", "mal des" }, warn = "MAL — Stack-Rotation prüfen!" },
			{ key = "void", label = "Leerezone (Lady Blaumeux — Raus!)", cd = 15, first = 12, cat = "aoe", triggers = { "void zone", "leerezone" }, warn = "LEEREZONE — Sofort bewegen!" },
		},
	},
	{
		id = "naxx_patchwerk", name = "Patchwerk", aliases = { "patchwerk", "flickwerk" }, enrage = 420,
		phases = { { hp = 5, msg = "Raserei (<5%) — Alles zünden!" } },
		timers = {
			{ key = "enrage", label = "Berserker (7 Min)", cd = 420, first = 420, cat = "special", triggers = { "berserk", "berserker" } },
		},
	},
	{
		id = "naxx_grobbulus", name = "Grobbulus", aliases = { "grobbulus" }, enrage = 720,
		timers = {
			{ key = "inject", label = "Mutierende Injektion", cd = 20, first = 15, cat = "special", triggers = { "mutating injection", "mutierende injektion" } },
			{ key = "cloud", label = "Giftwolke (Boss ziehen!)", cd = 15, first = 15, cat = "aoe", triggers = { "poison cloud", "giftwolke" } },
		},
		selfDebuffs = {
			{ match = "mutating injection", warn = "INJEKTION AUF DIR — ZUR WAND LAUFEN!", say = "INJEKTION AUF MIR!", icon = 8 },
			{ match = "mutierende injektion", warn = "INJEKTION AUF DIR — ZUR WAND LAUFEN!", say = "INJEKTION AUF MIR!", icon = 8 },
		},
	},
	{
		id = "naxx_gluth", name = "Gluth", aliases = { "gluth" }, enrage = 480,
		timers = {
			{ key = "decimate", label = "Dezimieren (Decimate — Zombies AoE!)", cd = 105, first = 105, cat = "special", triggers = { "decimate", "dezimieren" }, warn = "DEZIMIEREN — Zombies sofort töten & Raid heilen!" },
			{ key = "enrage", label = "Raserei (Einlullender Schuss!)", cd = 12, first = 10, cat = "special", triggers = { "enrage", "wutanfall", "raserei" }, warn = "RASEREI — Einlullender Schuss!" },
		},
	},
	{
		id = "naxx_thaddius", name = "Thaddius", aliases = { "thaddius" }, enrage = 360, range = 10,
		timers = {
			{ key = "polarity", label = "Polaritätswechsel (+ / - PRÜFEN!)", cd = 30, first = 15, cat = "special", triggers = { "polarity shift", "polaritätswechsel", "now you feel pain", "jetzt spürt ihr schmerz" }, warn = "POLARITÄTSWECHSEL — DEBUFF PRÜFEN (+ / -)!!" },
		},
		selfDebuffs = {
			{ match = "positive charge", warn = "POSITIVE LADUNG (+) — ZUR PLUS-SEITE!", say = "PLUS (+)" },
			{ match = "positive ladung", warn = "POSITIVE LADUNG (+) — ZUR PLUS-SEITE!", say = "PLUS (+)" },
			{ match = "negative charge", warn = "NEGATIVE LADUNG (-) — ZUR MINUS-SEITE!", say = "MINUS (-)" },
			{ match = "negative ladung", warn = "NEGATIVE LADUNG (-) — ZUR MINUS-SEITE!", say = "MINUS (-)" },
		},
	},
	{
		id = "naxx_sapphiron", name = "Sapphiron", aliases = { "sapphiron" }, enrage = 900, range = 10,
		timers = {
			{ key = "air", label = "Flugphase (Eisblöcke — HINTER EIS VERSTECKEN!)", cd = 65, first = 45, cat = "phase", triggers = { "lifts off into the air", "hebt ab", "takes a deep breath", "atmet tief ein" }, warn = "EISBOMBE — HINTER EINEM EISBLOCK VERSTECKEN!!" },
			{ key = "drain", label = "Lebensentzug (Sofort entfluchen!)", cd = 24, first = 18, cat = "curse", triggers = { "life drain", "lebensentzug" }, warn = "LEBENSENTZUG — Entfluchen!" },
		},
	},
	{
		id = "naxx_kt", name = "Kel'Thuzad", aliases = { "kel'thuzad" }, range = 10,
		phases = { { hp = 45, msg = "Phase 3 (45%) — Wächter von Eiskrone kommen!" } },
		timers = {
			{ key = "fbolt", label = "Frostblitz (UNTERBRECHEN!)", cd = 15, first = 12, cat = "interrupt", triggers = { "frostbolt", "frostblitz" }, warn = "UNTERBRECHEN: Frostblitz!!" },
			{ key = "fblast", label = "Frostschlag (Ice Block — Heilen!)", cd = 35, first = 30, cat = "special", triggers = { "frost blast", "frostschlag" }, warn = "FROSTSCHLAG — Eingefrorene sofort heilen!" },
			{ key = "fissure", label = "Schattenspalt (SOFORT BEWEGEN!)", cd = 15, first = 14, cat = "aoe", triggers = { "shadow fissure", "schattenspalt" }, warn = "SCHATTENSPALT — RAUSLAUFEN!!" },
			{ key = "mc", label = "Ketten von Kel'Thuzad (MC)", cd = 60, first = 60, cat = "special", triggers = { "chains of kel'thuzad", "ketten von kel'thuzad", "your soul is bound", "eure seele ist jetzt mein" }, warn = "GEDANKENKONTROLLE — CC!" },
		},
	},
})

-- ============================================================================
-- 8. WORLD BOSSES & KEY 5-MAN DUNGEON BOSSES
-- ============================================================================
AddGroup("worldbosses", "Weltbosse (World Bosses)", "Azuregos · Lord Kazzak · Alptraumdrachen", {
	{
		id = "wb_azuregos", name = "Azuregos", aliases = { "azuregos" },
		timers = {
			{ key = "reflect", label = "Reflexion (ZAUBER STOPPEN!)", cd = 30, first = 20, cat = "special", triggers = { "reflection", "reflexion" }, warn = "MAGIEREFLEXION — ZAUBER SOFORT STOPPEN!" },
			{ key = "tp", label = "Teleport (Kommt her!)", cd = 35, first = 30, cat = "aoe", triggers = { "come, little ones", "kommt, meine kleinen" }, warn = "TELEPORT — Raus aus Froststurm!" },
		},
	},
	{
		id = "wb_kazzak", name = "Lord Kazzak", aliases = { "lord kazzak" }, enrage = 180,
		timers = {
			{ key = "supreme", label = "Oberster Modus (3 Min Enrage!)", cd = 180, first = 180, cat = "special", triggers = { "supreme", "oberster" } },
			{ key = "mark", label = "Mal von Kazzak (Sofort bannen!)", cd = 25, first = 20, cat = "curse", triggers = { "mark of kazzak", "mal von kazzak" }, warn = "MAL VON KAZZAK — Sofort bannen!" },
		},
	},
	{
		id = "wb_dragons", name = "Dragons of Nightmare", aliases = { "emeriss", "lethon", "taerar", "ysondre" },
		phases = {
			{ hp = 75, msg = "75% Spezial-Phase!" },
			{ hp = 50, msg = "50% Spezial-Phase!" },
			{ hp = 25, msg = "25% Spezial-Phase!" },
		},
		timers = {
			{ key = "breath", label = "Übelkeitserregender Atem (Tank-Wechsel)", cd = 12, first = 10, cat = "tank", triggers = { "noxious breath", "übelkeitserregender atem" } },
		},
	},
})

AddGroup("dungeons", "5-Spieler Dungeons (Forever)", "Wichtige Dungeon-Endbosse", {
	{
		id = "dng_rivendare", name = "Baron Rivendare (Stratholme)", aliases = { "baron rivendare", "baron totenschwur" },
		timers = {
			{ key = "skels", label = "Skelette beschwören (AoE)", cd = 30, first = 20, cat = "phase", triggers = { "raise dead", "tote erwecken" }, warn = "Skelette schnell töten (sonst Boss-Heilung)!" },
		},
	},
	{
		id = "dng_drakkisath", name = "General Drakkisath (UBRS)", aliases = { "general drakkisath" },
		timers = {
			{ key = "conflag", label = "Feuersbrunst (Off-Tank!)", cd = 22, first = 15, cat = "tank", triggers = { "conflagration", "feuersbrunst" }, warn = "Feuersbrunst — Off-Tank übernimmt!" },
		},
	},
	{
		id = "dng_emperor", name = "Emperor Dagran Thaurissan (BRD)", aliases = { "emperor dagran thaurissan", "imperator dagran thaurissan" },
		timers = {
			{ key = "avatar", label = "Avatar der Flamme", cd = 30, first = 20, cat = "special", triggers = { "avatar of flame", "avatar der flamme" } },
		},
	},
})

AddGroup("pvp", "PvP & Schlachtfelder (DBM-PvP)", "Arathibecken · Alteractal · Kriegshymnenschlucht", {
	{
		id = "pvp_bg", name = "Schlachtfeld-Timer (AB / AV / WSG)", aliases = {},
		timers = {
			{ key = "ab_cap", label = "Arathi Basis-Eroberung (60s)", cd = 60, first = 0, cat = "pvp", triggers = { "claims the", "hat die", "hat den", "hat das", "erobert" } },
			{ key = "av_cap", label = "Alterac Turm/Friedhof (4m)", cd = 240, first = 0, cat = "pvp", triggers = { "is under attack", "wird angegriffen" } },
		},
	},
})

function PluribusHiveDBMData:BuildIndex()
	if self.indexed then return end
	self.indexed = true
	self.BOSS_BY_NAME = {}
	self.BOSS_BY_ID = {}
	for _, gKey in ipairs(self.RAID_ORDER) do
		local grp = self.RAIDS[gKey]
		if grp then
			for _, boss in ipairs(grp.bosses or {}) do
				boss.groupKey = gKey
				boss.groupName = grp.name
				self.BOSS_BY_ID[boss.id] = boss
				self.BOSS_BY_NAME[boss.name:lower()] = boss
				for _, al in ipairs(boss.aliases or {}) do
					self.BOSS_BY_NAME[al:lower()] = boss
				end
			end
		end
	end
end

function PluribusHiveDBMData:FindBossByName(name)
	if not self.indexed then self:BuildIndex() end
	if type(name) ~= "string" or name == "" then return nil end
	local low = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
	if self.BOSS_BY_NAME[low] then return self.BOSS_BY_NAME[low] end
	for key, boss in pairs(self.BOSS_BY_NAME) do
		if #key >= 4 and low:find(key, 1, true) then
			return boss
		end
	end
	return nil
end

return PluribusHiveDBMData
