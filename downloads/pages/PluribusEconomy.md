<!-- CurseForge Upload Sheet: Pluribus Economy — AH Market, Guild Professions & Guild Treasury -->

## CurseForge Summary (Short Description — 166 chars)

```text
Guild-synced Auction House pricing, Pluribus Market selling & shopping lists, Professions & To-Do crafting planner (/todo), and Guild Treasury taxes (/finanzamt).
```

## CurseForge Listing Metadata

- **Project Title:** Pluribus Economy — AH Market, Guild Professions & Guild Treasury
- **Logo File:** `logos/PluribusEconomy.png` (512×512 PNG, transparent background)
- **Suggested Category:** Auctions & Economy / Professions
- **Game Version:** Warcraft Forever 1.60.1 (`Interface: 16001`)
- **Dependencies:** Requires: PluribusCore · Optional: PluribusDB

---

## Project Page Text (Copy & Paste into CurseForge Description)

# Pluribus Economy & Professions

**Pluribus Economy** is an original, from-scratch Lua 5.1 economy addon for **Warcraft Forever 1.60.1** (GPLv3 licensed, zero third-party code). It combines fast guild-synced Auction House pricing, selling, and shopping lists (**Pluribus Market**) with a shared Profession & Crafting To-Do Planner and a German-style **Finanzamt** Guild Tax Office.

---

## Key Features

### Pluribus Market — Auction House Tools & Shopping Lists
- **Guild-Synced AH Price Database**: Scan the Auction House once and share min-buyout & market trend prices automatically with your entire guild via HiveMind P2P (with optional read-only interoperability if another AH addon is installed).
- **Fast Selling, Undercut Checking & Shopping Lists**: Quickly post bag items via Alt+Click, manage custom shopping lists synced with your crafting To-Do list, scan disenchant deals, and inspect multi-day price history directly inside the Economy hub or item tooltips.

### Guild Professions & To-Do Crafting Planner (`/todo`)
- **Shared Guild Recipe Book**: Search who in your guild can craft any Enchant, Flask, Armor, or Engineering gadget — even when they are offline or on an alt.
- **Crafting & Shopping To-Do List**: Queue target items, break them down into raw materials, and cross-reference prices and alt bank stock.

### Finanzamt — Guild Treasury & Tax Ledger (`/finanzamt`, `/tax`)
- **Detailed *Steuerbescheid* (Tax Assessment)**: View your Steuernummer, Steuerklasse, Status-Stempel (`QUITT`, `OFFEN`, `ÜBERFÄLLIG`, `FAHNDUNG`, `BEFREIT`, `KLEINBETRAG`), Brutto-Einnahmen, absetzbare Werbungskosten, Grundfreibetrag, and itemized tax breakdown.
- **Progressive or Flat Tariffs + Sondersteuern**: Configure 4-bracket progressive or flat income tax (ESt), separate Auction House Gewerbe-/Umsatzsteuer, Solidaritätszuschlag (Soli), **Grundfreibetrag**, **Stufen-Freibetrag** (Twink protection), **Kleinbetragsgrenze**, **Haustiersteuer** (Hunter/Warlock pets & companions), **Reittier-/Luxussteuer**, and **Säumniszuschlag** (late fees) — all synced across the guild.
- **Automatic Werbungskosten Deductions**: Repairs, flight paths, and merchant consumables/reagents are automatically deducted at your guild's configured quota (50% / 75% / 100%).
- **1-Click Guild Bank Payment & Steuerfahndung**: Pay your exact balance directly into the Guild Bank via the attached treasury bar, monitor guild compliance in **Gilden-Kasse**, and review your **Einnahmen & Bilanz** (EÜR & Gold/hr).

---

## Slash Commands

- `/finanzamt [bescheid|kasse|bilanz|journal|reset]` — Open Guild Treasury views or reset session cashflow
- `/tax` — Open your personal Steuerbescheid
- `/todo` — Open the Guild Professions & Crafting To-Do Planner
