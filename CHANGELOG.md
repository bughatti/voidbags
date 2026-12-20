# Changelog

## 1.10.1 — 2026-12-20

- **Fixed: the tabs on the right (Bags, Swap Gear, PvP, Dungeon, Raid, Farming) were half off the screen** for anyone who had never moved the bag window. It now opens with room for them. If you already moved your bags, they stay where you put them.

## 1.10.0 — 2026-12-20

- **The gold-per-hour box shows the reputation you're farming.** Kill a few mobs that give rep and it appears next to the gold by itself, like "F 3713/6000" (UN unfriendly, N neutral, F friendly, H honored, R revered, E exalted). It switches when you move on to another faction and goes away when you stop. Hover for the faction, your rep per hour and the time to the next standing.
- **Search by what an item is, not only its name:** "18 slot bag", "16+ slot", "leather boots", "trinket" or anything on the tooltip ("agility", "mana") now works in your bags, bank, guild bank and the search over your other characters.

- **New for WoW Forever mages: a Comprehend Scroll button** next to the VoidBags title, beside Pick Lock and Disenchant. Click it, then click an untranslated scroll in your bags to read it. Only mages who know Comprehend Scroll see it.

## [1.9.3] — 2026-12-11

- **Fixed: a second copy of something in Swap Gear or a gear set vanished from your bags.** Every copy of that item went to its tab, so a new drop of the same item could not be found or sold. Now a tab keeps only the copies it uses (Swap Gear one, a set as many as it holds; what you wear counts), and any extra copy shows in the Bags view and sells with a right-click at a vendor. The kept copy is the set's own one (same enchant and random suffix), else an enchanted one; when it's unsure, it keeps the copy rather than offer it for sale. A piece you enchanted after saving the set stays in the set, and the plain copy you loot is the one that sells.
- **WoW Forever: a Blacksmith Hammer counts as an Engineering tool too.** Engineering recipes need one, so an engineer's hammer now sits in Tools & Class Items and is never sold, like it already was for blacksmiths (the Mithril and Arcanite hammers too).

## [1.9.2] — 2026-12-08

- **New: drag the bottom row of the bag window to move it** (the row with your bag slots, currencies and gold), no key needed.
- **New: Shift+drag anywhere on the bag or bank window to move it**, over the items too (from a bug report on Discord). When the game window covers two monitors of different shapes, part of it is on no monitor at all; the window could sit inside the game but with its title bar in that unseen corner, and no addon can see where your monitors are. Hold Shift and drag from any part of the bags you can see. A plain drag still picks up items as before, and Shift+drag never picks an item up. Not in combat (the bags hold secure buttons); a move a fight interrupts finishes when it ends.

## [1.9.1] — 2026-12-07

- **Fixed: the bag window's title bar could end up off the screen.** With two monitors of different shapes (one portrait, one landscape), a window sized on the tall one was taller than the other, so its top sat above the edge and it couldn't be dragged. The bag and bank windows now shrink to fit the screen they're on and move back inside, when they open and when the screen or UI scale changes. The size you set comes back on the bigger screen.
- **New setting: "Open with the character window".** Your bags open when you open the character window (C) and close with it; bags you already had open stay open. Off by default (Settings, the gear icon in the bag window).

## [1.9.0] — 2026-12-06

- **New: gear set tabs.** Boxes on the right edge of the bags: Bags, PvP, Dungeon, Farming, and **+** for more sets (a heal set, a tank set...). A set's tab shows one slot per gear piece, with the item and where it is: worn, in your bags, in the bank, or not found. **Save worn** makes the set what you're wearing, or drop items on it; **Equip** puts the whole set on (out of combat), and a click on one piece puts just that one on. A piece that isn't soulbound yet asks to bind first, one per click. If you wear another version of a piece ("of the Monkey" instead of "of the Eagle") and the set's own is in your bags, Equip swaps it in. At the bank, **Take from bank** moves the set's pieces from your bank into your bags (as many as fit), and **Put in bank** moves them out of your bags to free up space. Right-click a box to rename or delete the set. Set pieces in your bags show in their set's tab instead of the Bags view, and are never sold.
- **WoW Forever: extra stacks of your class items can be sold.** Of Blinding Powder, Flash Powder, poisons and other class reagents, one full stack stays kept in Tools (whole stacks, the fullest first). The stacks past that are normal items again: a vendor right-click sells them. Twenty stacks of Blinding Powder from lockboxes no longer all count as protected.
- **Swap Gear has its own tab now.** Its items moved from the line at the top of your bags to a **Swap Gear** box on the right, under Bags. The Bags view no longer shows Swap Gear or gear set pieces (a search still finds them). Adding items works as before: click **Swap**, click the items, then **Done**. An item you also put in a gear set (riding pieces in a Riding set, say) shows in that set, not in Swap Gear.
- **The reagent bag has its own section at the bottom:** only what's in it, then its free slots. The Empty section and the slot count are your other bags now.

## [1.8.9] — 2026-12-05

- **VoidHub window, calendar pages (with VoidCalendar):** with "My time" on, events sit on their date in your time (a 12 AM raid showed a day late). The month view's "+N more" no longer hides under the third event. The Start page's next event shows its time, skips events that already started, and says "Running now" for holidays under way.

## [1.8.8] — 2026-12-03

- **VoidHub window:** VoidDungeon is listed as part of VoidMap now (it moved into VoidMap 0.4.0).

## [1.8.7] — 2026-12-02

- **Fixed: the game could freeze in Exile's Reach** (retail, new characters). Blizzard's new-player tutorial points at the game's own bag slots ("drag this gear to your character", "sell your grey item") and watches those bags open and close, while VoidBags kept them hidden; opening your bags or the tutorial's vendor could lock the game up. While that tutorial runs, VoidBags now steps aside and you use the game's bags, so every tutorial step works. Once the tutorial is over (you level past it or leave Exile's Reach), VoidBags takes your bags back by itself and says so in chat. If you chose "Use Blizzard's bags", that still wins.

## [1.8.6] — 2026-11-30

- **VoidHub window (WoW Forever): no more redrawing over and over.** Its pages redraw only when something they're waiting for arrives. The Quest Book page used to redraw whenever any item loaded anywhere in the game (tooltips, the Auction House), and the gear upgrade pages could redraw every second with a short pause.

## [1.8.5] — 2026-11-29

- **VoidHub window, Start page:** the weather where you are, next to your zone, with an animated sky behind your name: rain, snow, a sandstorm, the sun by day, or the moon and stars on a clear night.
- **VoidHub window:** new pictures for VoidHonor (the battleground box with its capture timers) and VoidChat (the Trade board) on the pages of Void addons you don't have yet.

## [1.8.4] — 2026-11-29

- **Fixed: no more flicker when you sell or use an item.** While you hovered gear, selling or using an item made both "Equipped" comparison boxes flash over the bag window for an instant before they jumped back under the tooltip. They now stay in place.

## [1.8.3] — 2026-11-28

- **Fixed: right-click now equips gear that binds when you wear it.** The game asked "bind it to you?" and VoidBags closed the question at once, so nothing happened unless you dragged the item onto your character. Now you get the question and the item goes on when you say OK.
- **Fixed: at the bank, right-click puts the item in the bank** (the bank or Warband tab you have open), like the default bags. It used to equip gear instead.
- **Safer while the game asks to bind an item.** The item sits on your cursor until you answer. A stray click on the ground, or on another bag or bank slot, now puts it back in its bag slot (and says so in chat) instead of asking to destroy it or swapping it. Right-click it again to equip it.
- An item you can still refund isn't put in the Warband bank by a right-click, because that ends its refund. Drag it in if you're sure.

## [1.8.2] — 2026-11-27

- **Fixed: the "Equipped" comparison tooltips no longer pile up on each other.** Hovering gear in your bags, your bank or the guild bank, with the window near the edge of the screen, put both comparison boxes on the same spot, unreadable. The item tooltip now opens beside the window, on the side with room, and the comparisons stack neatly under it.

## [1.8.1] — 2026-11-25

- **VoidHub window (WoW Forever):** right-click the VoidHub minimap button (or type /vhub) for every Void addon in one window: quests, layers, gear, gold, professions, combat, dungeons and more, each drawn from its own addon, with a Start page for what to do right now. Addons you don't have show a screenshot and how to get them. Shift + right-click opens Copy settings from another character. It comes inside every Void addon: nothing extra to install.

## [1.8.0] — 2026-11-25

From your comments on CurseForge, thank you:
- **Right-click an item into the auction house.** With the AH open, a right-click puts the item up for sale (VoidAH's Sell tab, or Blizzard's AH) instead of using it. Before, it used the item: food got eaten.
- **"Use Blizzard's bags instead"** in VoidBags' settings: the game's own bags, kept after a reload (it used to last one session). The bank, Swap Gear, gold per hour and the tooltip markers keep working. To go back: the Void hub's quick box (left-click the hub button) → Bags, then /reload.
- **Order the sections your way:** right-click a section's header to move it up, down or to the top, or put them all back in the default order. Your order no longer resets when an update adds a new category.
- **Warband gold (retail):** the bank's Warband tab shows the gold in the Warband bank, with Deposit and Withdraw buttons.

## [1.7.0] — 2026-11-23

- **Swap Gear (new).** Keep the items you swap in and out (riding gloves and boots, PvP gear, stealth gear, your other spec's set...) together at the top of your bags, apart from what you loot. Click **Swap** in the title bar, click the items you want (click one again to take it out), then click **Done**. They stay where they are in your bags: the section is only how they're shown. After Done, Swap Gear folds into one line at the top so it doesn't clutter your bags; click it to show or hide the items (a search shows them too). Swap Gear items are never sold, by Sell Junk or by a right-click at a vendor. Per character.
- **Gold per hour (new).** Hover the gold in the bag window for what this session earned; click it for a box on screen with the total and your gold per hour (drag it anywhere; right-click for a new session, your best zones and recent sessions). Everything you earn counts: loot from mobs, gathering, fishing, chests and opened bags, rolls you win, looted coin and your share of a group's, quest gold and quest rewards. A sack or lockbox counts when you open it, by what's inside. Purchases, crafting, mail and trades don't.
- **Priced by what really sells.** With VoidAH, a drop is worth what the item has actually sold for in your scans (never above today's cheapest listing), after the 5% cut, or the vendor price when that's more. An item that sits for days without selling counts at the vendor price. Hover for "worth if you sell it all" and "cash" (coin plus vendor), both per hour, by source and by item.
- Time counts while you play: breaks over 5 minutes aren't counted. Per character.
- **Splitting a stack (Ctrl+Right-click):** the "how many?" box now always opens in front of the bag window.

## [1.6.4] — 2026-11-21

- **Fixed on WoW Forever: per-character settings.** The game stopped telling addons your realm's name, so your character's own settings were no longer loaded or saved. They are again, from where they were saved before.

## [1.6.3] — 2026-11-20

- **Fixed: the $ "sell on the Auction House" mark and AH values never showed.** VoidBags asked VoidAH for prices the wrong way and always got nothing back. Items worth selling on the Auction House are marked again (with VoidAH installed).

## [1.6.2] — 2026-11-16

- **Fixed: your bags could open behind other Void windows.** They now open in front, and come forward when you click them.

## [1.6.1] — 2026-11-15

- **Fixed: an item with nothing on it for your class got the green upgrade arrow** when its item level was higher. A Purified Ring (+12 Intellect, spell damage) showed as an upgrade for a Rogue over Seal of Sylvanas. With VoidGear installed, an item worth nothing to you is never an upgrade now, and one you wear that's worth nothing to you is replaced by anything useful.

## [1.6.0] — 2026-11-13

- **WoW Forever: a Camping category.** Camp items now sit together under Food & Drink, so you can tell what to keep: campfire kits, camp features (Rock Garden, Greenhouse, Lodestone, Incense Candle, Cookie's Feast and the rest) and the Cozy Sleeping Bag. They are kept like protected items and Sell Junk never sells them. The list comes from Blizzard's own Camping recipes for every profession (40 items).

## [1.5.3] — 2026-11-12

- **Fixed: a side of a box could be missing**, e.g. the right line of the recipes box and its buttons when the game window is an odd number of pixels wide. Every Void box now always shows all four border lines.

## [1.5.2] — 2026-11-12

- **The bank window keeps its size and spot** after a restart, and the bags keep their spot after you resize them. Resetting the layout puts the bank and guild bank back too.
- The Void hub's info window now stays where you put it.

## [1.5.1] — 2026-11-11

### Changed
- **The Void hub button on the minimap opens one panel now:** every Void addon you have, by name, grouped by what it helps with, with its on/off switches right under it. It replaces the ring of unnamed icons and the separate Quick switches box. A **Background** slider at the bottom makes the panel see-through (names and switches stay solid). On WoW Forever, Void addons that do nothing there are left out. The hub button has a cyan ring so it's easy to tell apart from other addons' buttons.

## [1.5.0] — 2026-11-10

### Added (WoW Forever)
- **Tools & Class Items: what you need can't be sold by accident.** Your profession tools (Mining Pick, Skinning Knife, Blacksmith Hammer, enchanting rods, Arclight Spanner...), your fishing pole, Flint and Tinder, Simple Wood and campfire kits, and your class's items (rogue Thieves' Tools, Flash Powder, Blinding Powder and poisons; mage, priest, druid, paladin, shaman and warlock reagents) get their own category, marked **P**. A right-click at a vendor won't sell them (chat says why) and Sell Junk skips them.
- **One copy of each tool is kept:** the one you hold, else the best one in your bags, so a spare pole or pick from an upgrade can still be sold. Stacks (powder, poisons, wood) are always kept whole.
- **To sell a kept item on purpose,** drag it onto the vendor window.

## [1.4.0] — 2026-11-10

### Changed
- **Your money shows gold, silver and copper,** like Blizzard's bags (and in the junk-sold line and your characters' gold).

### Fixed (WoW Forever)
- **Your materials are never trash:** a material a Forever recipe of one of your professions (or an alt's) uses stays in your profession materials, even Classic gems the old rules called Jewelcrafting-only. First Aid counts as a profession.

## [1.3.1] — 2026-11-09

- **Items that start a quest show the "!":** an item you can right-click to start a quest gets the same yellow "!" as in the default bags. It goes away once you take the quest.

## [1.3.0] — 2026-11-09

- **Your bank, anywhere.** The new **Bank** button on the bag window shows your bank and the warband bank as they were the last time you opened them, wherever you are: grouped by type (Recipes first), stacks added up, search, item tooltips, shift-click to link. **Other characters** shows your alts' banks too. Read-only; at a banker the real bank is up anyway.
- **AH button** (with VoidAH installed): opens VoidAH's Auction House from your last visit, from anywhere.

## [1.2.32] — 2026-11-09

- **Fixed: box borders missing a side.** Depending on where a window sat on screen, its left, right or bottom line could vanish. Borders are now exactly one screen pixel and can't round away.

## [1.2.31] — 2026-11-08

- **Fixed: filling a Waylaid Crate (WoW Forever) from VoidBags.** Right-click the crate, then left-click the goods: VoidBags now puts them in, like the default bags, instead of picking the item up. The same goes for anything else that asks you to pick an item from your bags (enchants, Disenchant, lockpicking). Shift and Ctrl clicks still link and preview.

## [1.2.30] — 2026-11-07

### Added
- **Quick switches for auto-sell junk and auto-repair:** left-click the Void hub button by your minimap and a Quick switches box opens next to the addon icons (also `/vquick`).

## [1.2.29] — 2026-11-07

### Fixed
- **WoW Forever: upgrade arrows could go missing.** The "can your spec use this" check asked Forever's spec data, which is a placeholder there, so real upgrades could lose their green arrow. On Forever that check is skipped: armor type, weapon type and the item's score decide. Gear with stats meant for another class still counts by the stats you can use.

## [1.2.28] — 2026-11-06

### Added
- **Leftover quest items marked.** With VoidQuest installed, quest items you no longer need get a mark in the corner: a red X when every quest the item was for is turned in (safe to destroy), a yellow ? when no quest in your log needs it but VoidQuest can't be sure what it was for. Hover the item for the reason. Marks only: nothing is destroyed for you.

## [1.2.27] — 2026-11-06

### Fixed
- **Splitting a stack for a trade or mail gives the right amount.** On WoW Forever (and Classic), a split stack still on your cursor went into the trade or mail slot as the whole stack: split 2 of 9, all 9 went in. With a trade or mail window open, Ctrl+right-click split now drops the part you chose into an empty bag slot and picks it back up, so exactly that many goes over. Needs one free bag slot (VoidBags tells you if there isn't one).

## [1.2.26] — 2026-11-04

### Changed
- **Materials for your crafters** (Warband tab, with VoidGather): the section and its **Deposit for crafters** button now take every material another of your characters crafts with, not just crafting-goal materials. Long lists show the first 12 and "...and N more"; the button deposits them all. What the character you're on crafts with stays in its bags, except disenchanting materials.

### Added
- **Take my materials** (Warband tab, with VoidGather): what in the warband bank the character you're on crafts with, back into its bags in one click. Disenchanting materials stay for your enchanter (an enchanter takes them), and anything another character's crafting goal needs stays put. Only crafting materials move, never potions or food.

## [1.2.25] — 2026-11-03

### Added
- **Your character banks are remembered.** Like the warband bank, each character's bank is saved when you open it, so your other characters (and VoidGear's Spares tab) can see what's in it.

## [1.2.24] — 2026-11-02

### Changed
- **Settings are per character.** Each character keeps its own VoidBags settings, and a new character starts with the settings of the one you played last, so nothing resets when you update. Right-click the Void hub icon by your minimap and pick **Copy settings from...** to take another character's settings for one Void addon or all of them. Protected items are per character too. Window positions and sizes, your alts' inventories and your manual category choices stay shared.

## [1.2.23] — 2026-11-02

### Added
- **Gathering for your crafters (with VoidGather).** Set a crafting goal in VoidGather and the Warband tab of your bank lists the goal materials you're carrying that your crafter still needs, with a **Deposit for crafters** button that puts them in the warband bank. Only recipes with a goal count, and the list clears itself once they're in.

### Fixed
- **No more flickering while the Auction House scans.** Your bags redrew every time any item finished loading, and an AH scan loads thousands. They now redraw only when an item in your bags finishes loading.

## [1.2.22] — 2026-11-02

### Changed
- **Void hub icon:** your Void addons now pop out in rings around the hub icon, fanning away from the minimap, instead of one long column. The pop-up also works while another addon moves or fades the minimap.

## [1.2.21] — 2026-11-01

### Changed
- **Void hub icon:** the list of Void addons is up to date (adds VoidGather and VoidSweep, refreshed descriptions).

## [1.2.20] — 2026-11-01

### Added
- **Knowledge section.** Profession knowledge items you still have to use (right-click) to get the points, such as treasures, weekly drops, treatises and books, now get their own section near the top so they don't get forgotten. Works for every profession.
- **Delves section.** Delve items, such as the weekly bounty map (Trovehunter's Bounty) and coffer keys, are grouped together. Delve gear stays under Equipment.

## [1.2.19] — 2026-11-01

### Fixed
- **Items under Junk after a loading screen.** Opening your bags right after zoning could list potions, flasks, food and mats under Junk until you closed and reopened them. Items still loading are no longer treated as junk, and the bags re-sort on their own a moment later once everything has loaded. Selling junk was never affected.

## [1.2.18] — 2026-11-01

### Fixed
- **Warband section.** Soulbound gear no longer shows under Warband. Gear that drops as Bind on Equip (delve gear, for example) could be listed there even though its tooltip says Soulbound; it now goes back to Equipment. Real warbound items and heirlooms still show under Warband.

## [1.2.17] — 2026-10-25

### Fixed
- **Combat.** Opening the bags or bank in combat no longer throws errors. Layout changes wait until combat ends, and in the meantime icons, counts and cooldowns still update in place.
- **Items that change during combat** no longer keep the old item's markers (trash, protected, upgrade), and an item looted into an empty slot in combat can be right-clicked straight away.
- **Search box.** The grey "Search" text no longer sits on top of what you type, and the clear (X) button shows (bags and bank).
- **Search and bag filter** are mutually exclusive: clicking a bag clears the search, and typing a search drops the bag filter. Re-sorting keeps the current search or filter.
- **Bag bar.** The bottom row of items is no longer partly covered by the bag buttons.
- **Other characters panel.** It reopens after you close it, follows the search as you type, and long item names stay on one line.
- **Bank.** It always opens on your character's bank. The Warband tab and its cached items stay current.
- **Upgrades.** Dual-wielders are compared against their weaker hand, and the transmog check uses the right appearance.
- **Guild bank.** Withdrawing re-checks the slot first, and the offline view waits for its data.
- **Commands.** `/vb override` accepts any capitalisation of the category, and `/vb default` really hands the bags back to Blizzard.
- New Crest currencies show without a /reload.

## [1.2.16] — 2026-10-22

### Added
- **Drop anywhere.** Drag an item onto any empty part of the bags, bank or Warband bank window and it goes into the first free slot, so you no longer scroll to find one. If a bag won't take the item (the reagent bag, or a bank tab set to certain items), the next one is tried.

### Fixed
- **Deposit Warband** only moves warbound **gear** now. It used Blizzard's "deposit everything warbound", which also filled the Warband bank with warbound potions, flasks and food. Consumables stay in your bags.

## [1.2.15] — 2026-10-21

### Fixed
- **Bags snapping shut on a new character.** Blizzard's new-player tutorial ("Press SHIFT-B to open your bag") kept closing VoidBags right after you opened it, over and over. VoidBags now ignores the tutorial's close requests, and treats its toggle as "open".
- **Opening or closing your bags in combat** no longer triggers "action blocked" errors (first seen in WoW Forever). The game locks the bag window in combat, so VoidBags now only fades it in or out, then finishes the job when combat ends. If your bags were fully closed when combat started, they open as soon as combat ends.

## [1.2.14] — 2026-10-19

### Added
- **Currencies next to your gold.**
  - Restored Coffer Keys and Coffer Key Shards are always shown, with this week's shard progress.
  - This season's upgrade **crests** are shown too. They're detected automatically each season, so old-season crests don't appear.
  - Anything you've set to "Show on Backpack" in the Currency tab is included.
  - Hover for the full list, including how much of each crest's season cap you've earned.

## [1.2.13] — 2026-10-17

### Added
- **Disenchant / Milling / Prospecting / Pick Lock buttons** next to the VoidBags title — shown only for the ones your character knows. Click the button, then click the item.
- **Alt+Right-click an item in your bags to protect it** (the green **P**) — protected items are never marked as junk or sold. Alt+Right-click again to unprotect. (Previously bags needed the `/vb protect` command; the bank already uses middle-click.)

## [1.2.12] — 2026-10-16

### Fixed
- **Upgrade arrows on gear you can't really use.** The green arrow no longer shows on:
  - off-hands and shields while you're holding a two-handed weapon,
  - shields for classes that can't use them,
  - weapons and gear meant for a different spec (wrong weapon type or main stat),
  - pieces that would break your active 2- or 4-piece tier set bonus.
- **Arrows ignored your secondary stats.** If you also run VoidGear, gear is now compared by your spec's stat priority (e.g. Haste over Versatility for Shadow), not just item level.
- **Trinket arrows judged trinkets by item level alone.** A trinket now only shows an arrow if it out-levels both of the ones you're wearing — and if you also run VoidGear, trinkets are ranked by how good they are for your spec instead.

## [1.2.11] — 2026-10-15

### Fixed
- **ESC closed the bags but also opened the Game Menu.** ESC now just closes the bags, like any other window.

## [1.2.10] — 2026-10-14

### Changed
- Updated for WoW 12.1.5 — no longer shows as out of date.

### Fixed
- **Guild bank gold showed as a raw number** (copper) instead of gold/silver/copper after 12.1.5 removed an old game function.

## [1.2.9] — 2026-10-06

### Fixed
- **Right-click to equip or use items did nothing** for players with WoW's "Cast action keybinds on key down" option turned on. Bag and bank items now respond to right-click whatever that setting is.

### New
- **WoW Forever support:** VoidBags now loads in WoW Forever as well as retail.

## [1.2.8] — 2026-10-06

### Fixed
- **Protected items are never auto-sold.** Grey items you protected could still be sold by auto-sell.
- **Auto-sell now lists what it sold**, with a reminder that mistakes are in the vendor's Buyback tab.
- `/vb chars` and `/vb search` show your characters' names instead of internal IDs (e.g. "Player-67-…").
- `/vb protect` with nothing hovered lists your protected items, by name.
- The split-stack popup no longer errors.
- The Void addons info panel (`/vhub info`) now lists only the addons you can actually get, with up-to-date descriptions.

## [1.2.7] — 2026-08-11

### Changed
- Compatibility with patch 12.1 "Curse of Ula'tek" (TOC interface bump to 12.1).

## [1.2.6] — 2026-07-20

### Added
- **Bag swapping from the bag bar.** Drag a bag onto a bag slot to equip it, drag
  it back out to remove it, or click a slot while holding a bag to slot it in —
  with tooltip hints on each slot.
- **"Buy Tab" button on the bank.** Shows the next tab's cost for both the Bank and
  Warband banks. Because addons can't purchase tabs directly (the API is
  restricted), clicking it opens Blizzard's own bank so you can complete the
  purchase there.

### Fixed
- **Bank tabs you purchase now actually appear.** The bank read a hardcoded list of
  tab container IDs, so a newly bought tab could stay invisible even after a
  `/reload`. It now reads the real IDs the game reports and refreshes the instant a
  tab is bought.
- **The bank no longer jumps to the bottom when you move an item.** Right-clicking
  an item to your bags kept snapping the list to the bottom; it now holds your
  scroll position exactly where it was.

## [1.2.5] — 2026-07-12

### Fixed
- **Off-armor-type items no longer show as upgrades.** A Shadow Priest was seeing
  plate boots flagged as an upgrade — the check only compared item level, never
  whether your class can actually wear that armor type. Now Cloth/Leather/Mail/
  Plate are gated to your class (jewelry, cloaks and weapons are unaffected), so
  a caster never sees plate/mail/leather flagged. Applies to bags, bank, and the
  Warband bank (shared logic).

### Changed
- **The upgrade indicator is now the recognizable green arrow.** The easy-to-miss
  "^" that marked an item as an upgrade is replaced with Blizzard's own bag
  upgrade-arrow (the `bags-greenarrow` atlas) in the **bottom-left** corner — the
  same green arrow players know from the default bags — in the main bags **and the
  bank / Warband bank** (previously it sat on top of the item level there). The
  upgrade call behind it is VoidGear's built-in gearscore, recently overhauled
  with current stat weights and trinket rankings.

## [1.2.4] — 2026-07-12

### Fixed
- **Item level is visible again.** 1.2.3 moved the ilvl to the bottom-left
  corner, where it didn't render as expected (and in the bank it collided with
  the AH-value marker). The ilvl is back in its original **top-left** spot;
  instead, the letter markers (L/C/T/$/A/P) now sit in the **top-right** corner,
  so a 3-digit ilvl and the markers no longer overlap.

## [1.2.3] — 2026-07-12

### Fixed
- **Item level no longer collides with the item markers.** The ilvl number moved
  from the top-left to the **bottom-left** corner of each slot (bags *and* bank),
  so a 3-digit ilvl no longer bleeds under the top-center **L/C/T/$/A/P** markers
  (the "L" learn mark was sitting right on top of the ilvl).
- **Settings are easier to find.** The tiny gold `*` in the bag title bar — which
  read as decoration — is now a recognizable **gear/cog icon** (brightens on
  hover). It opens the same Auto-sell / Auto-repair / Guild-repair panel, which
  has been there since 1.0.0 but was easy to miss.

## [1.2.2] — 2026-07-12

### Fixed
- **Warband items that soulbind in place no longer stay stuck in the Warband category.**
  A "Warbound until equipped" item keeps its Warbound bind-type flag even after you use or
  equip it and it becomes soulbound, so it was being kept in the Warband group forever.
  VoidBags now checks the item's *actual* bound state (the same instance check Blizzard's
  own Warband tint uses) instead of the static flag, so once an item soulbinds it drops
  into its correct category on the next bag refresh.

## [1.2.1] — 2026-07-04

### Fixed
- **Bag slots now toggle open *and* closed.** Clicking the backpack or a held bag
  only ever opened VoidBags (re-clicking wouldn't close it), and the reagent bag
  didn't open at all. Bag-slot clicks call `ToggleBag(id)`, which wasn't hooked —
  VoidBags now hooks it and toggles off the frame's actual visible state, so every
  slot (including the reagent bag) opens and closes.
- **Settings now stick.** Unchecking a toggle (e.g. "don't use the guild bank for
  repairs") no longer flips back on after a reload — a saved value of `false` was
  being overwritten by the option's default.

## [1.2.0] — 2026-06-20

### New: Guild Bank
- **Full guild bank panel** built into VoidBags, opened from the bag window's
  **Guild** button or automatically at a guild banker. Replaces Blizzard's
  default window (its frame is suppressed so you don't get two).
- **Browse + search** every tab; **browse-anywhere** shows a cached snapshot of
  your guild bank even when you're away from a banker.
- **Mode tabs:** Guild Bank · Log · Money Log · Repairs · Info.
- **Money box** with deposit/withdraw (uses Blizzard's own confirm dialogs;
  respects your rank's withdraw limit).
- **Item deposit/withdraw** via click or drag — only ever moved by your own
  click/drag, never automated.
- **Repair-spend tracker** — per-player repair gold pulled from the money log
  (last 7 days), visible to everyone.
- **Repair budget target** (officers + GM) — set a Raid-week / Off-week gold
  target to measure spend against. Note: this is a local target tracker; the
  actual rank withdraw limit is still set in Blizzard's Guild Control (that
  write is protected and can't be done from an addon).

## [1.1.3] — 2026-06-20

### Compatibility
- Updated for WoW **12.0.7** (Sporefall). No code changes required — all bag,
  bank, and item APIs VoidBags uses are unchanged this patch; this release just
  bumps the supported interface version so it no longer shows as out of date.

## [1.1.2] — 2026-06-02

### Bug fixes
- **Embedded VoidLib.** Previously VoidBags declared `## Dependencies: VoidLib`
  but VoidLib was never published to CurseForge, so downloads from CurseForge
  failed to load with "Dependency: VoidLib is missing." Now ships with VoidLib
  bundled under `Libs/VoidLib/` — no separate addon required.

## [1.1.1] — 2026-05-31

### Bug fixes
- **Ghost bag fixed.** Closing the bag now actually hides the frame when out of
  combat instead of just going transparent. The previous design left a
  click-swallowing overlay in the bag's footprint, so any UI element under
  that space (cooldowns, mouseover frames, world clicks) couldn't be
  interacted with. In combat the alpha+blocker pattern is preserved
  because `:Hide()` on SecureActionButton-containing frames triggers taint.

## [1.0.4] — 2026-05-17

### Bug fixes
- **Right-click to USE items now works for equipment, consumables, gold bags, etc.**
  Right-click is now wired through a secure `/use bag slot` macro (required —
  protected actions like equipping gear can't be done from Lua and were
  triggering AddOnActionBlocked popups). The macro updates dynamically when
  LayoutBags reassigns slots, so it never goes stale.
- **Ctrl+Right-Click on a stack now opens a split-stack prompt.**
  Three compatibility paths: `OpenStackSplitFrame()` global → `StackSplitFrame:OpenStackSplitFrame()`
  method (the surviving path in 12.0.5) → custom StaticPopup fallback with a
  numeric input. Works even if Blizzard removes the helper entirely in the future.
- **Other windows on the right side are now clickable when the bag is closed.**
  Previously the bag's invisible click-blocker sat at frame strata HIGH (above
  Character / Talents / Spec / Settings windows), eating clicks anywhere in
  the bag's right-side footprint. The blocker now drops to BACKGROUND when
  the bag is hidden — secure children below it are still protected, but other
  UI sits on top and gets clicks first.
- **Shift+Right-Click now opens dress-up preview** as expected.

### Click cheat sheet
| Click | Action |
|-------|--------|
| Left | Pick up / place |
| Right | USE item (consume / equip / open) |
| Ctrl+Right | Split stack |
| Shift+Right | Dress-up preview |
| Ctrl+Left | Item compare |
| Drag | Pick up |

## [1.0.3] — 2026-05-17

### Bug fixes
- **Fixed click-through on hidden bag.** Previously when the bag was "closed"
  (alpha=0) the SecureActionButton item children could still receive mouse
  clicks because `EnableMouse(false)` on a parent doesn't propagate to
  children. Added a non-secure mouse-blocking overlay that silently swallows
  clicks + scroll wheel events while the bag is hidden. The overlay is itself
  combat-safe (it's a plain Frame with no protected children, so Show/Hide
  on it works in combat).

## [1.0.2] — 2026-05-17

### New features
- **Categorization expanded from 9 → 17 lanes.** Now includes dedicated
  lanes for Warband (bindType 7/8), Cosmetic (armor subClass 5 / IsCosmeticItem),
  Flasks (consumable subclass 3), Potions (subclasses 1/2), Food & Drink
  (subclass 5), and per-profession material routing for Alchemy/Cooking/JC.
- **Auto-migration of existing user `sortOrder` configs.** Players upgrading
  from 1.0.x will automatically receive the new categories — no manual reset
  required. Any custom user-only categories you'd added are preserved.
- **Item override system.** Built-in overrides for Midnight items that don't
  carry a proper class/subclass tag (e.g. Sunglass Vial → AlchemyMats,
  Thalassian Fillet → CookingMats). Extensible via Categories.lua.
- **Improved Warband detection** with multiple `IsBattlePayItem`/bind-type
  checks for items in WoW 12.0.5's expanded warband system.
- **Item upgrade markers.** Items show small ilvl / "upgrade" indicators
  when they're at-or-above your equipped item in that slot.

### Internal
- `GetProfessions` handling updated for 12.0's 5-position sparse return
  (profession ID 5 = Fishing slot reuse handled properly).

## [1.0.1] — 2026-05-17

### Bug fixes
- **B key now works in combat.** Added hooks for `ToggleBackpack`, `OpenBackpack`, `CloseBackpack` — previously only `ToggleAllBags` family was hooked, so the B keybind (which calls `ToggleBackpack`) bypassed VoidBags entirely.
- **Bag now closes instantly mid-combat** instead of staying open until combat ends. Switched to alpha-only visibility (no `Show()`/`Hide()` on the bag frame after creation) so combat-protected operations are never triggered on its SecureActionButton children.
- **Fixed "Cannot change equipment status while in combat" error** when hovering Blizzard's bag UI. The `HideBlizzBag` Show-hook was calling `ClearAllPoints` + `SetPoint` + `Hide` on ContainerFrames in combat — those are protected. Now combat-deferred to `PLAYER_REGEN_ENABLED`.
- **Cascade-collapsed hook firings.** Pressing B can trigger multiple Blizzard bag functions in one keystroke (`OpenAllBags` then `ToggleBackpack`, etc.). Added a 10ms intent-collapse so the addon doesn't flip the bag state twice in a single keypress.
- **Removed stale `f:Hide()` in `CreateBagFrame`** that prevented the bag from being visible after the alpha-only refactor.

### Internal
- Hoisted `pendingRefresh` declaration so all combat-handlers see the same upvalue.

## [1.0.0] — 2026-05-16

Initial CurseForge release.

### Features
- Single-window bag UI replacing Blizzard's stock backpack + bags 1-4 + reagent bag
- 17-lane auto-categorization with detection for Warband (bindType 7/8), Cosmetic (subClass 5 + IsCosmeticItem), and per-profession material routing (Alchemy/Cooking/JC)
- Companion bank panel with same categorization, full Warband bank support
- Merchant integration: `/vb sell`, `/vb repair`, auto-repair, guild-funds preference, auto-sell on merchant
- AH value awareness with configurable threshold (`/vb threshold <gold>`) — reagents below threshold count as "AH trash" for junk-sell
- Cross-character inventory: `/vb search <name>` finds items across all your characters' bags
- Protected items list to prevent accidental junk-sell of rare/sentimental items
- Fallback toggle to Blizzard stock bags (`/vb default`) for addon-conflict troubleshooting

### WoW 12.0.5 (Midnight) compatibility
- Reagent bag (slot 5) and Warband bank fully supported
- bindType 7/8 detection for Warband-bound items
- No taint in normal usage; cleanly falls back to Blizzard bags if needed
