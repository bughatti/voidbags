----------------------------------------------------------------------
-- VoidBags: Categories — item classification engine
----------------------------------------------------------------------
local _, VB = ...

----------------------------------------------------------------------
-- Category definitions
----------------------------------------------------------------------
VB.CATEGORIES = {
    -- Swap Gear: items YOU put here (riding gloves and boots, stealth gear...), pinned at the top and kept.
    -- Per character (VoidBagsCharDB.swap). The user, 2026-11-23: they "get muddled up with drops".
    Swap               = { order = 0.5, label = "Swap Gear",         color = { 0.40, 0.90, 0.75 } },
    -- Gear Sets: pieces of a set in the tabs (GearTabs.lua; the user, 2026-12-06: PvP, Dungeon, Farming, a heal
    -- set...). Folded in the bag view: each set shows in its own tab. Kept, never sold.
    GearSets           = { order = 0.6, label = "Gear Sets",         color = { 0.55, 0.75, 1.00 } },
    Equipment          = { order = 1,  label = "Equipment",          color = VB.palette.accent },
    -- WoW Forever: tools and class items this character needs (ForeverTools.lua); never sold by VoidBags or VoidAH
    Tools              = { order = 1.5, label = "Tools & Class Items", color = { 0.85, 0.75, 0.55 } },
    Warband            = { order = 2,  label = "Warband",            color = { 1.00, 0.78, 0.20 } },  -- gold (matches Blizzard warband tint)
    Cosmetic           = { order = 3,  label = "Cosmetic",           color = { 1.00, 0.50, 0.95 } },
    Flasks             = { order = 4,  label = "Flasks",             color = { 0.20, 0.85, 1.00 } },
    Potions            = { order = 5,  label = "Potions",            color = { 1.00, 0.40, 0.20 } },
    Food               = { order = 6,  label = "Food & Drink",       color = { 0.40, 0.90, 0.30 } },
    -- WoW Forever: camp items (ForeverCamp.lua, from Blizzard's Camping recipes): kept, never sold as junk
    Camping            = { order = 6.2, label = "Camping",           color = { 0.95, 0.60, 0.30 } },
    -- Knowledge: profession knowledge you still have to USE (right-click) to get the points.
    Knowledge          = { order = 6.5, label = "Knowledge",         color = { 1.00, 0.85, 0.35 } },
    Consumables        = { order = 7,  label = "Consumables",        color = VB.palette.green },
    QuestItems         = { order = 8,  label = "Quest Items",        color = VB.palette.yellow },
    Keys               = { order = 9,  label = "Keys",               color = VB.palette.orange },
    Delves             = { order = 9.5, label = "Delves",            color = { 0.55, 0.45, 1.00 } },
    AlchemyMats        = { order = 10, label = "Alchemy Mats",       color = { 0.70, 0.40, 1.00 } },
    CookingMats        = { order = 11, label = "Cooking Mats",       color = { 0.95, 0.55, 0.20 } },
    JewelcraftingMats  = { order = 12, label = "Jewelcrafting Mats", color = { 0.50, 0.85, 1.00 } },
    MyProfMats         = { order = 13, label = "Other Prof Mats",    color = VB.palette.purple },
    Craftable          = { order = 14, label = "Craftable",          color = { 0.50, 0.30, 0.80 } },
    SellableReagents   = { order = 15, label = "Sell / Other Mats",  color = VB.palette.textDim },
    Junk               = { order = 16, label = "Junk",               color = { 0.62, 0.62, 0.62 } },
    Misc               = { order = 17, label = "Miscellaneous",      color = VB.palette.textDark },
}

----------------------------------------------------------------------
-- Built-in item overrides for known Midnight items that don't carry a
-- helpful subclass tag. Players can extend via `/vb override <id> <cat>`.
----------------------------------------------------------------------
VB.BUILTIN_OVERRIDES = {
    -- Alchemy reagents tagged generically
    [240991] = "AlchemyMats",   -- Sunglass Vial
    -- Cooking ingredients that lack a Cooking/Meat/Fish subclass
    [253403] = "CookingMats",   -- Thalassian Fillet (processed from raw fish)
}

-- Swap Gear membership (per character): itemID -> true
function VB.IsSwap(itemID)
    local s = itemID and VoidBagsCharDB and VoidBagsCharDB.swap
    return (s and not VoidLib.Secrets.IsSecret(itemID) and s[itemID]) and true or false
end

-- Returns user-override category for an item (highest priority)
local function GetItemOverride(itemID)
    if VoidBagsDB and VoidBagsDB.itemOverrides and VoidBagsDB.itemOverrides[itemID] then
        return VoidBagsDB.itemOverrides[itemID]
    end
    return VB.BUILTIN_OVERRIDES[itemID]
end

----------------------------------------------------------------------
-- Profession → reagent subclass mappings
----------------------------------------------------------------------
local PROF_REAGENT_MAP = {
    ["Blacksmithing"]   = { "Metal & Stone", "Ore", "Reagent", "Parts", "Optional Reagents", "Finishing Reagents" },
    ["Enchanting"]      = { "Enchanting", "Optional Reagents", "Finishing Reagents" },
    ["Alchemy"]         = { "Herb", "Elemental", "Optional Reagents", "Finishing Reagents" },
    ["Herbalism"]       = { "Herb" },
    ["Mining"]          = { "Metal & Stone", "Ore" },
    ["Skinning"]        = { "Leather", "Cloth" },
    ["Leatherworking"]  = { "Leather", "Cloth", "Optional Reagents", "Finishing Reagents" },
    ["Tailoring"]       = { "Cloth", "Optional Reagents", "Finishing Reagents" },
    ["Jewelcrafting"]   = { "Gem", "Metal & Stone", "Jewelcrafting", "Optional Reagents", "Finishing Reagents" },
    ["Inscription"]     = { "Herb", "Inscription", "Optional Reagents", "Finishing Reagents" },
    ["Engineering"]     = { "Parts", "Metal & Stone", "Engineering", "Optional Reagents", "Finishing Reagents" },
    ["Cooking"]         = { "Cooking", "Meat", "Fish" },
    ["Fishing"]         = { "Fish" },
    ["First Aid"]       = { "Cloth" },   -- WoW Forever: bandages are cloth
}

local REAGENT_TO_PROF = {}
for prof, subs in pairs(PROF_REAGENT_MAP) do
    for _, sub in ipairs(subs) do
        if not REAGENT_TO_PROF[sub] then
            REAGENT_TO_PROF[sub] = {}
        end
        REAGENT_TO_PROF[sub][prof] = true
    end
end

----------------------------------------------------------------------
-- Key item detection
----------------------------------------------------------------------
local KEY_ITEM_IDS = {
    [224172] = true, -- Coffer Key
    [224173] = true, -- Restored Coffer Key
}

local function IsKeyItem(itemID, itemName)
    if KEY_ITEM_IDS[itemID] then return true end
    if itemName and (itemName:lower():find("coffer key") or itemName:lower():find("keystone")) then
        return true
    end
    return false
end

----------------------------------------------------------------------
-- Knowledge / Delves detection (2026-11-01). Read from the item's own tooltip,
-- so it covers every profession and every new delve item without an ID list:
--   Knowledge: "Use: Study to increase your Midnight Herbalism Knowledge by 3."
--   Delves:    any line about Delves (bounty maps, coffer keys/shards, Nemesis lures).
-- English clients (the same rule VoidGear's consumables use). One tooltip read per
-- item ID; nothing is cached until the tooltip has actually loaded.
----------------------------------------------------------------------
-- Known Midnight knowledge items (treasures, weekly drops, treatises, books) for
-- Herbalism and Mining, in case a tooltip doesn't load in time.
local KNOWLEDGE_IDS = {}
for _, id in ipairs({
    238465, 238466, 238467, 245761, 258410, 250443, 274513,                  -- Herbalism
    238468, 238469, 238470, 238471, 238472, 238473, 238474, 238475,
    237496, 237506, 237507, 245762, 250924, 250444, 274509,                  -- Mining
    238596, 238597, 238598, 238599, 238600, 238601, 238602, 238603,
}) do KNOWLEDGE_IDS[id] = true end

-- The weekly delve map: Trovehunter's Bounty (Midnight S2; was Delver's Bounty), used on
-- a run for a Hidden Trove chest at the end.
local DELVE_IDS = { [252415] = true }

-- Item classes the tooltip check runs on: consumables, reagents, trade goods, quest,
-- keys, misc. Gear and recipes never (gear tooltips name Delves as a source).
local SPECIAL_CLASSES = { [0] = true, [5] = true, [7] = true, [12] = true, [13] = true, [15] = true }

-- A "no" is only cached once the item's data is loaded and every line was readable;
-- otherwise the item is re-checked on the next layout (VoidBags.lua re-lays-out on
-- that item's GET_ITEM_INFO_RECEIVED, see VB:WaitForItem). Within one layout (same
-- frame) an item ID is read once, so stacks of it don't each re-read the tooltip.
local specialCache, retryAt = {}, {}

-- Items the bags are waiting on: VoidBags.lua re-lays-out only when one of THESE
-- arrives. Any GET_ITEM_INFO_RECEIVED used to do it, so during an Auction House
-- scan (thousands of items loading) the bags redrew every 0.1 s and flickered.
VB._waitingFor = VB._waitingFor or {}
function VB:WaitForItem(itemID)
    if not itemID then return end
    self._waitingFor[itemID] = true
    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
end

local function SpecialCategory(bag, slot, itemID, classID, itemName)
    if KNOWLEDGE_IDS[itemID] then return "Knowledge" end
    if DELVE_IDS[itemID] then return "Delves" end
    if itemName and itemName:lower():find("coffer key") then return "Delves" end
    if not SPECIAL_CLASSES[classID] then return nil end
    local cached = specialCache[itemID]
    if cached ~= nil then return cached or nil end
    local now = GetTime()
    if retryAt[itemID] == now then return nil end
    retryAt[itemID] = now
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not ok or not data or not data.lines then data = { lines = {} } end   -- inconclusive: retried below
    local result, conclusive = false, C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(itemID)
    if #data.lines == 0 then conclusive = false end
    for _, line in ipairs(data.lines) do
        local t = line.leftText
        if t and issecretvalue and issecretvalue(t) then
            conclusive = false
        elseif t then
            if t:find("Knowledge by %d") then result = "Knowledge" break end
            if not result and (t:find("Delve") or t:find("Delver")) then result = "Delves" end
        end
    end
    if result or conclusive then
        specialCache[itemID] = result
        retryAt[itemID] = nil
    else
        VB:WaitForItem(itemID)
    end
    return result or nil
end

----------------------------------------------------------------------
-- Learnable detection
----------------------------------------------------------------------
function VB:IsLearnable(bag, slot, itemID, itemLink)
    if not itemLink then return false end

    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemLink)

    -- Recipes (classID 9)
    if classID == 9 then return true end

    -- Toys
    if C_ToyBox and C_ToyBox.GetToyInfo then
        local toyID = C_ToyBox.GetToyInfo(itemID)
        if toyID and not PlayerHasToy(itemID) then return true end
    end

    -- Mounts
    local mountID = C_MountJournal and C_MountJournal.GetMountFromItem and C_MountJournal.GetMountFromItem(itemID)
    if mountID then
        local _, _, _, _, _, _, _, _, _, _, isCollected = C_MountJournal.GetMountInfoByID(mountID)
        if not isCollected then return true end
    end

    -- Pets
    local petID = C_PetJournal and C_PetJournal.GetPetInfoByItemID and C_PetJournal.GetPetInfoByItemID(itemID)
    if petID then return true end

    -- Transmog (appearances)
    if C_TransmogCollection and C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance then
        local itemLoc = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if itemLoc and itemLoc:IsValid() and C_Item.DoesItemExist(itemLoc) then
            -- GetItemInfo returns (appearanceID, modifiedAppearanceID); the Has-check takes the 2nd.
            local ok, _, modAppearanceID = pcall(C_TransmogCollection.GetItemInfo, itemLink)
            if ok and modAppearanceID then
                local hasAppearance = C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance(modAppearanceID)
                if not hasAppearance then return true end
            end
        end
    end

    return false
end

----------------------------------------------------------------------
-- Upgrade detection (simple ilvl comparison, VoidGearScore if available)
----------------------------------------------------------------------
-- Armor type the player's class can actually wear
-- (Cloth=1, Leather=2, Mail=3, Plate=4). Misc armor (subclass 0 -- cloaks,
-- rings, necks, trinkets) and anything not one of the 4 real types is wearable
-- by everyone, so it passes.
local CLASS_ARMOR_SUBCLASS = {
    PRIEST = 1, MAGE = 1, WARLOCK = 1,
    ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2,
    HUNTER = 3, SHAMAN = 3, EVOKER = 3,
    WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4,
}
function VB:CanWearArmorSubclass(subclassID)
    if subclassID ~= 1 and subclassID ~= 2 and subclassID ~= 3 and subclassID ~= 4 then
        return true  -- not a class-gated armor type (jewelry, cloak, etc.)
    end
    local _, class = UnitClass("player")
    local wear = CLASS_ARMOR_SUBCLASS[class]
    return (wear == nil) or (subclassID == wear)
end

-- Only these classes can equip shields (armor subclass 6).
local SHIELD_CLASSES = { WARRIOR = true, PALADIN = true, SHAMAN = true }

-- Can the player's CURRENT spec use this item? GetItemSpecInfo returns the
-- spec IDs allowed to use it -- covers armor type, weapon proficiency AND
-- primary stat in one call (a sword lists only sword specs, a healer-only
-- off-hand omits Shadow). nil or an empty table = no restriction (jewelry).
-- WoW Forever: its spec data is a placeholder (a rogue reports spec 1 with intellect as main
-- stat, 2026-11-07), and players there wear whatever is an upgrade, off-class stats or not
-- (the user wears druid / shaman blues from Wailing Caverns). So no spec check there: armor
-- and weapon types, shields and VoidGear's score decide.
local IS_FOREVER = (select(4, GetBuildInfo()) or 0) < 100000
local function SpecCanUse(itemLink)
    if IS_FOREVER then return true end
    if not (C_Item.GetItemSpecInfo and GetSpecialization and GetSpecializationInfo) then return true end
    local ok, specs = pcall(C_Item.GetItemSpecInfo, itemLink)
    if not ok or type(specs) ~= "table" or #specs == 0 then return true end
    local idx = GetSpecialization()
    local mySpec = idx and GetSpecializationInfo(idx)
    if not mySpec then return true end
    for _, id in ipairs(specs) do
        if id == mySpec then return true end
    end
    return false
end

-- Would swapping out the item in equipment slot invSlot drop an active set bonus?
-- True when that item belongs to a set the bag item isn't part of and the
-- equipped count sits exactly on a bonus threshold (2 or 4 pieces).
local function BreaksSetBonus(invSlot, bagSetID)
    local link = GetInventoryItemLink("player", invSlot)
    if not link then return false end
    local setID = select(16, C_Item.GetItemInfo(link))
    if not setID or setID == 0 or setID == bagSetID then return false end
    local count = 0
    for i = 1, 17 do
        local l = GetInventoryItemLink("player", i)
        if l and select(16, C_Item.GetItemInfo(l)) == setID then count = count + 1 end
    end
    return count == 2 or count == 4
end

-- VoidGear stat-weight score for a link (your spec's secondary priority +
-- sockets/effects). nil when VoidGear isn't loaded -> callers fall back to ilvl.
local function GearScore(link)
    local vg = VoidGear
    if not (link and vg and vg.Scorer and vg.Scorer.ScoreLink and vg.StatWeights and vg.StatWeights.GetCurrent) then
        return nil
    end
    local okW, preset = pcall(vg.StatWeights.GetCurrent, vg.StatWeights)
    if not okW or not preset or not preset.weights then return nil end
    local ok, score, breakdown = pcall(vg.Scorer.ScoreLink, vg.Scorer, link, preset.weights, preset.primary)
    if not ok or type(score) ~= "number" then return nil end
    -- Drop VoidGear's "Effects" term for gear comparisons: it values an EMPTY gem
    -- socket at a flat placeholder (200) while a FILLED socket scores 0, so every
    -- socketed bag drop "beat" your gemmed piece. Gems are small and you'd move
    -- yours over anyway; set bonuses are handled separately (BreaksSetBonus).
    if type(breakdown) == "table" and breakdown.Effects then
        score = score - breakdown.Effects
    end
    -- 0 is an answer: nothing on it your class / spec uses. It used to come back as nil ("can't
    -- score"), and the caller then fell back to item level: a Purified Ring (+12 Intellect, spell
    -- damage) got the green arrow over a rogue's Seal of Sylvanas for its higher item level (the
    -- user, 2026-11-15).
    return math.max(0, score)
end

-- Trinket comparison. With VoidGear loaded, rank by its per-spec trinket tiers
-- (S > A > B > C > unranked) and only fall back to ilvl within the same tier --
-- a 276 B-tier trinket is NOT an upgrade over a 272 A-tier one. Without VoidGear,
-- only flag a trinket that out-levels BOTH equipped ones (ilvl alone can't tell
-- which of two trinkets is better, so don't guess).
local TIER_RANK = { S = 4, A = 3, B = 2, C = 1 }
local function TrinketTier(link)
    local ev = VoidGear and VoidGear.EffectValues and VoidGear.EffectValues.bySpec
    local idx = GetSpecialization and GetSpecialization()
    local spec = idx and GetSpecializationInfo(idx)
    local tiers = ev and spec and ev[spec] and ev[spec].trinketsByName
    if not tiers then return nil end
    local name = link and C_Item.GetItemInfo(link)
    return TIER_RANK[name and tiers[name]] or 0
end

local function TrinketUpgrade(itemLink, bagIlvl, equippedSlotIlvl)
    local i13, i14 = equippedSlotIlvl(13), equippedSlotIlvl(14)
    if i13 == 0 or i14 == 0 then return true, 100 end  -- empty trinket slot
    local bagTier = TrinketTier(itemLink)
    if bagTier == nil then
        local best = math.max(i13, i14)
        if bagIlvl > best then return true, ((bagIlvl - best) / best) * 100 end
        return false, 0
    end
    -- Replace the weaker equipped trinket: lowest tier, then lowest ilvl.
    local t13 = TrinketTier(GetInventoryItemLink("player", 13))
    local t14 = TrinketTier(GetInventoryItemLink("player", 14))
    local rTier, rIlvl = t13, i13
    if t14 < t13 or (t14 == t13 and i14 < i13) then rTier, rIlvl = t14, i14 end
    if bagTier > rTier then return true, 100 * (bagTier - rTier) end
    if bagTier == rTier and bagIlvl > rIlvl then return true, ((bagIlvl - rIlvl) / rIlvl) * 100 end
    return false, 0
end

function VB:IsUpgrade(bag, slot, itemLink)
    if not itemLink then return false, 0 end

    local _, _, _, equipLoc0, _, classID, subclassID = C_Item.GetItemInfoInstant(itemLink)
    if classID ~= Enum.ItemClass.Armor and classID ~= Enum.ItemClass.Weapon then
        return false, 0
    end
    -- A Priest can't wear plate, a Hunter can't wear cloth, etc. Without this a
    -- higher-ilvl off-type piece shows as an "upgrade" it could never equip.
    -- Cloaks are subclass "Cloth" but every class wears them, so exclude them.
    if classID == Enum.ItemClass.Armor and equipLoc0 ~= "INVTYPE_CLOAK"
       and not VB:CanWearArmorSubclass(subclassID) then
        return false, 0
    end
    if equipLoc0 == "INVTYPE_SHIELD" then
        local _, class = UnitClass("player")
        if not SHIELD_CLASSES[class] then return false, 0 end
    end
    -- Wrong weapon type / primary stat / role-only items for this spec.
    if not SpecCanUse(itemLink) then return false, 0 end

    local equipSlot = equipLoc0
    if not equipSlot or equipSlot == "" or equipSlot == "INVTYPE_NON_EQUIP" or equipSlot == "INVTYPE_BAG" or equipSlot == "INVTYPE_TABARD" or equipSlot == "INVTYPE_BODY" then
        return false, 0
    end

    -- (The old VoidUI "gear ceiling" shortcut was removed: it returned "upgrade"
    -- for ANY item it could score, without comparing to what's equipped.)

    -- Simple ilvl comparison
    local bagIlvl = C_Item.GetCurrentItemLevel(ItemLocation:CreateFromBagAndSlot(bag, slot))
    if not bagIlvl then return false, 0 end

    local SLOT_MAP = {
        INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3,
        INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
        INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9,
        INVTYPE_HAND = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13,
        INVTYPE_CLOAK = 15, INVTYPE_WEAPON = 16, INVTYPE_SHIELD = 17,
        INVTYPE_2HWEAPON = 16, INVTYPE_WEAPONMAINHAND = 16,
        INVTYPE_WEAPONOFFHAND = 17, INVTYPE_HOLDABLE = 17,
        INVTYPE_RANGED = 16, INVTYPE_RANGEDRIGHT = 16,
    }

    local slotID = SLOT_MAP[equipSlot]
    if not slotID then return false, 0 end

    -- C_Item.GetCurrentItemLevel(ItemLocation:CreateFromEquipmentSlot(N)) is the
    -- modern path; works for empty slots (returns 0) and is taint-stable in 12.0.5.
    local function equippedSlotIlvl(invSlot)
        local loc = ItemLocation:CreateFromEquipmentSlot(invSlot)
        if not loc or not loc:IsValid() then return 0 end
        return C_Item.GetCurrentItemLevel(loc) or 0
    end

    local bagSetID = select(16, C_Item.GetItemInfo(itemLink))
    local equippedIlvl = 0
    if equipSlot == "INVTYPE_TRINKET" then
        -- Trinkets are worth their effect, not their item level.
        return TrinketUpgrade(itemLink, bagIlvl, equippedSlotIlvl)
    end
    local replaceSlot = slotID
    -- A one-hander while dual-wielding can replace either weapon (off hand holds a weapon).
    local ohLink = (equipSlot == "INVTYPE_WEAPON") and GetInventoryItemLink("player", 17)
    local ohLoc = ohLink and select(4, C_Item.GetItemInfoInstant(ohLink))
    if equipSlot == "INVTYPE_FINGER" then
        -- Paired slots: compare against the weaker ring (that's what you'd replace) --
        -- weaker by stat score when VoidGear can score both, else by ilvl.
        local s11 = GearScore(GetInventoryItemLink("player", 11))
        local s12 = GearScore(GetInventoryItemLink("player", 12))
        if s11 and s12 then
            replaceSlot = (s11 <= s12) and 11 or 12
        else
            replaceSlot = (equippedSlotIlvl(11) <= equippedSlotIlvl(12)) and 11 or 12
        end
        if BreaksSetBonus(replaceSlot, bagSetID) then return false, 0 end
        equippedIlvl = equippedSlotIlvl(replaceSlot)
    elseif ohLoc == "INVTYPE_WEAPON" or ohLoc == "INVTYPE_WEAPONOFFHAND" then
        -- Dual-wielding: compare against the weaker weapon, same rule as rings.
        local s16 = GearScore(GetInventoryItemLink("player", 16))
        local s17 = GearScore(ohLink)
        if s16 and s17 then
            replaceSlot = (s16 <= s17) and 16 or 17
        else
            replaceSlot = (equippedSlotIlvl(16) <= equippedSlotIlvl(17)) and 16 or 17
        end
        if BreaksSetBonus(replaceSlot, bagSetID) then return false, 0 end
        equippedIlvl = equippedSlotIlvl(replaceSlot)
    else
        if slotID == 17 then
            -- Off-hand / shield while wielding a two-hander: slot 17 reads empty,
            -- which used to flag every off-hand as a +100% "upgrade". Compare
            -- against the two-hander instead (you'd have to drop it to use one).
            local mh = GetInventoryItemLink("player", 16)
            local mhLoc = mh and select(4, C_Item.GetItemInfoInstant(mh))
            if mhLoc == "INVTYPE_2HWEAPON" or mhLoc == "INVTYPE_RANGED" or mhLoc == "INVTYPE_RANGEDRIGHT" then
                return false, 0
            end
        end
        if BreaksSetBonus(slotID, bagSetID) then return false, 0 end
        equippedIlvl = equippedSlotIlvl(slotID)
    end

    if equippedIlvl == 0 then return true, 100 end

    -- With VoidGear: compare by your spec's stat-weighted score, so a higher-ilvl
    -- piece full of your worst secondary doesn't beat a lower one full of your best.
    local bagScore = GearScore(itemLink)
    local eqScore = GearScore(GetInventoryItemLink("player", replaceSlot))
    if bagScore and eqScore then
        if bagScore <= 0 then return false, 0 end              -- nothing on it you use
        if eqScore <= 0 then return true, 100 end              -- what you wear does nothing for you
        local pct = ((bagScore - eqScore) / eqScore) * 100
        return pct > 0, pct
    end

    local pctChange = ((bagIlvl - equippedIlvl) / equippedIlvl) * 100
    return pctChange > 0, pctChange
end

-- Does the item's tooltip say "Soulbound"? C_Item.IsBoundToAccountUntilEquip also
-- answers true for some Soulbound gear (Bind-on-Equip delve drops, seen 2026-11-01),
-- so the binding line the player actually sees has the last word.
local function TooltipSaysSoulbound(bag, slot)
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not ok or not data or not data.lines then return false end
    for _, line in ipairs(data.lines) do
        local t = line.leftText
        if t and not (issecretvalue and issecretvalue(t)) and t == ITEM_SOULBOUND then return true end
    end
    return false
end

----------------------------------------------------------------------
-- Main categorization function
----------------------------------------------------------------------
-- home (optional, from the bag layout): the bag spots that hold Swap Gear / gear set copies; a copy not in it is an
-- extra one and gets its ordinary category. Without it every copy goes to its tab (and is kept).
function VB:CategorizeItem(bag, slot, home)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then return nil end

    local itemID = info.itemID
    local itemLink = C_Container.GetContainerItemLink(bag, slot)
    if not itemLink then return nil end

    -- GetItemInfoInstant for numeric classID/subClassID
    local _, itemType, itemSubType, itemEquipLoc, _, classIDNum, subClassIDNum = C_Item.GetItemInfoInstant(itemLink)

    -- GetItemInfo for name, quality, vendor price, bind type, etc.
    -- Return 14 (bindType) — values: 0=none, 1=BoP, 2=BoE, 3=BoU, 4=Quest,
    -- 7=Warbound-until-equipped, 8=Account-bound (Warbound/Heirloom)
    local itemName, _, quality, _, _, _, _, _, equipSlot, _, vendorPrice, _, _, bindType, _, _, isCraftingReagent = C_Item.GetItemInfo(itemLink)
    if not itemName then
        itemName = info.iconFileID and "Loading..." or "Unknown"
        -- Not cached yet (bags opened right after a loading screen). Ask for it;
        -- VoidBags.lua re-lays-out when this item's GET_ITEM_INFO_RECEIVED comes in.
        VB:WaitForItem(itemID)
    end

    local classID = classIDNum or 0
    local subClassID = subClassIDNum or 0
    local subClassName = itemSubType or ""
    equipSlot = equipSlot or itemEquipLoc or ""
    -- No "or 0": an item whose data hasn't loaded has NO quality yet, and 0 (grey)
    -- dumped every uncached potion/flask/mat into Junk on the first open.
    quality = quality or info.quality

    -- Markers
    local markers = {}

    -- Protected items skip T/Junk marking
    local isProtected = VoidBagsDB and VoidBagsDB.protected and VoidBagsDB.protected[itemID]
    if isProtected then
        markers.protected = true
    end

    -- a piece of a gear set (GearTabs.lua): its tab shows it; kept like a protected item. Checked before Swap Gear:
    -- a set is the more specific home (the user, 2026-12-07, made a Riding set of the riding pieces in his Swap
    -- Gear), so the Swap Gear tab only holds what's in no set. Out of every set, it's back in Swap Gear.
    local homeCopy = not home or home[bag .. ":" .. slot]   -- an extra copy (2026-12-08): ordinary, sellable
    if homeCopy and VB.InGearSet and VB.InGearSet(itemID) then
        markers.protected = true
        return "GearSets", markers
    end
    -- Swap Gear (you put it there): its own tab, kept like a protected item
    if homeCopy and VB.IsSwap(itemID) then
        markers.protected = true
        return "Swap", markers
    end

    -- USER / BUILTIN OVERRIDE — highest priority, user-specified category wins
    local override = GetItemOverride(itemID)
    if override and VB.CATEGORIES[override] then
        return override, markers
    end

    -- WoW Forever camp items (campfire kits, Rock Garden, Lodestone, Cookie's Feast, the Cozy Sleeping
    -- Bag...): one Camping category, kept like a protected item. The user, 2026-11-13: "im getting comfused
    -- on items that i need to keep and can get rid of". The sleeping bag (an XP item from a quest chain) is
    -- blue in game; Blizzard's item data files it as Miscellaneous / Junk, so it never sorted with the rest.
    if VB.FOREVER_CAMP and VB.FOREVER_CAMP[itemID] then
        markers.protected = true
        return "Camping", markers
    end

    -- A tool / class item this character needs (Mining Pick, fishing pole, Flash Powder...): its own
    -- category, kept like a protected item (never junk, never sold)
    local toolFor = VB.ToolKept and VB.ToolKept(bag, slot)   -- this copy (one per kind is kept)
    if toolFor then
        markers.protected = true
        return "Tools", markers
    end

    -- Junk (grey quality) — unless protected
    if quality == 0 and not isProtected then
        return "Junk", markers
    end

    -- Knowledge to use / Delve items (tooltip-based, see SpecialCategory)
    local special = SpecialCategory(bag, slot, itemID, classID, itemName)
    if special then
        -- delve toys / mounts keep their "learnable" marker
        if VB:IsLearnable(bag, slot, itemID, itemLink) then markers.learnable = true end
        return special, markers
    end

    -- Quest items
    if classID == Enum.ItemClass.Questitem then
        return "QuestItems", markers
    end

    -- Keys
    if IsKeyItem(itemID, itemName) then
        return "Keys", markers
    end
    if classID == Enum.ItemClass.Key then
        return "Keys", markers
    end

    -- Warband detection — items that are warbound until equipped, or
    -- account-bound. Two detection paths:
    --   1. bindType from GetItemInfo (return 14): 7 = Warbound-until-equipped,
    --      8 = Account-bound (Warbound/Heirloom). Most reliable.
    --   2. C_Item APIs as fallback (names vary across patches).
    do
        -- IMPORTANT: bindType (GetItemInfo return 14) is a STATIC TEMPLATE property. A
        -- "Warbound until equipped" item keeps bindType == 7 forever -- even after it's
        -- used/equipped and soulbinds IN PLACE. Trusting bindType alone left those
        -- soulbound items stuck in the Warband category. Blizzard's own warband tint asks
        -- the INSTANCE (C_Item.IsBoundToAccountUntilEquip, ContainerFrame.lua), which flips
        -- to false once bound -- so we do the same. Only bindType 8 (always account-bound,
        -- e.g. heirlooms) is trusted as a template, since those never soulbind.
        local isWarband = false
        if bindType == 8 then
            isWarband = true
        else
            local itemLoc = ItemLocation:CreateFromBagAndSlot(bag, slot)
            -- NOT C_Item.IsItemBoundToAccountUntilEquip: that one takes an item ID/link and
            -- answers for the item TYPE (same as bindType 7), so as a fallback it put every
            -- soulbound copy straight back into Warband.
            if itemLoc and C_Item.DoesItemExist(itemLoc) and C_Item.IsBoundToAccountUntilEquip then
                local ok, r = pcall(C_Item.IsBoundToAccountUntilEquip, itemLoc)
                if ok and r then isWarband = not TooltipSaysSoulbound(bag, slot) end
            end
        end
        if isWarband then
            if classID == Enum.ItemClass.Armor or classID == Enum.ItemClass.Weapon then
                local itemLoc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                if itemLoc and C_Item.DoesItemExist(itemLoc) then
                    local ilvl = C_Item.GetCurrentItemLevel(itemLoc)
                    if ilvl and ilvl > 0 then markers.ilvl = ilvl end
                end
                local isUpgrade, pct = VB:IsUpgrade(bag, slot, itemLink)
                if isUpgrade then markers.upgrade = true; markers.upgradePct = pct end
            end
            return "Warband", markers
        end
    end

    -- Cosmetic detection — must come BEFORE the Equipment block so cosmetic
    -- armor doesn't get classified as gear. Three signals:
    --   1. Armor subclass = Cosmetic (Enum.ItemArmorSubclass.Cosmetic == 5)
    --   2. Tooltip contains "Cosmetic" line (catches non-armor cosmetics)
    --   3. IsCosmeticItem global API if available
    do
        local isCosmetic = false
        if classID == Enum.ItemClass.Armor and subClassID == 5 then
            isCosmetic = true
        end
        -- _G.IsCosmeticItem global was removed in 12.0; only C_Item.IsCosmeticItem remains.
        if not isCosmetic and C_Item and C_Item.IsCosmeticItem then
            local ok, r = pcall(C_Item.IsCosmeticItem, itemLink)
            if ok and r then isCosmetic = true end
        end
        if isCosmetic then
            -- Mark whether the appearance is already collected so the bag
            -- can show a "new!" indicator on uncollected drops.
            if C_TransmogCollection and C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance then
                local ok, _, modAppearanceID = pcall(C_TransmogCollection.GetItemInfo, itemLink)
                if ok and modAppearanceID then
                    local hasIt = C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance(modAppearanceID)
                    if not hasIt then markers.learnable = true end
                end
            end
            return "Cosmetic", markers
        end
    end

    -- Equipment (armor/weapons)
    if classID == Enum.ItemClass.Armor or classID == Enum.ItemClass.Weapon then
        if equipSlot and equipSlot ~= "" and equipSlot ~= "INVTYPE_NON_EQUIP" and equipSlot ~= "INVTYPE_BAG" then
            -- Learnable check (transmog)
            if VB:IsLearnable(bag, slot, itemID, itemLink) then
                markers.learnable = true
            end
            -- Upgrade check
            local isUpgrade, pct = VB:IsUpgrade(bag, slot, itemLink)
            if isUpgrade and pct > 0 then
                markers.upgrade = true
                markers.upgradePct = pct
            end
            -- Item level
            local ilvl = C_Item.GetCurrentItemLevel(ItemLocation:CreateFromBagAndSlot(bag, slot))
            if ilvl and ilvl > 0 then
                markers.ilvl = ilvl
            end
            return "Equipment", markers
        end
    end

    -- Consumables — break out into Flasks / Potions / Food / generic.
    -- Subclass IDs (Enum.ItemConsumableSubclass):
    --   1=Potion, 2=Elixir, 3=Flask, 5=Food&Drink, others=generic
    if classID == Enum.ItemClass.Consumable then
        if subClassID == 3 then
            return "Flasks", markers
        elseif subClassID == 1 or subClassID == 2 then
            return "Potions", markers
        elseif subClassID == 5 then
            return "Food", markers
        else
            return "Consumables", markers
        end
    end
    -- Item Enhancement (weapon oils, armor kits, enchant vellums)
    if classID == Enum.ItemClass.ItemEnhancement then
        return "Consumables", markers
    end

    -- WoW Forever: a material a Forever recipe uses (ForeverReagents.lua, generated from Forever's
    -- own recipes) is yours if one of your professions uses it, an alt's if one of theirs does.
    -- The retail subclass map below calls Classic gems Jewelcrafting-only, so a blacksmith's
    -- Tigerseye was vendor trash (audit, 2026-11-09).
    local foreverUsers = IS_FOREVER and VB.FOREVER_REAGENTS and VB.FOREVER_REAGENTS[itemID]
    if foreverUsers then
        for prof in pairs(foreverUsers) do
            if VB.playerProfs[prof] then
                markers.craftable = true
                if prof == "Cooking" then return "CookingMats", markers end
                if prof == "Alchemy" and subClassName == "Herb" then return "AlchemyMats", markers end
                return "MyProfMats", markers
            end
        end
        local altNeeds, altName = VB:AltHasProfessionFor(subClassName, foreverUsers)
        if altNeeds then
            markers.altNeeds = true
            markers.altName = altName
            return "SellableReagents", markers
        end
    end

    -- Gems
    if classID == Enum.ItemClass.Gem then
        if VB.playerProfs["Jewelcrafting"] then
            markers.craftable = true
            return "MyProfMats", markers
        else
            if not isProtected then markers.trash = true end
            return "SellableReagents", markers
        end
    end

    -- Recipes
    if classID == Enum.ItemClass.Recipe then
        markers.learnable = true
        return "Consumables", markers
    end

    -- Tradegoods / Reagents
    if classID == Enum.ItemClass.Tradegoods or isCraftingReagent then
        local isMyProf = false
        local isAnyProf = false
        local matchingProfs = {}

        if subClassName then
            local profsForSub = REAGENT_TO_PROF[subClassName]
            if profsForSub then
                isAnyProf = true
                for prof in pairs(profsForSub) do
                    if VB.playerProfs[prof] then
                        isMyProf = true
                        matchingProfs[prof] = true
                    end
                end
            end
        end

        if isMyProf then
            markers.craftable = true
            -- Route into per-profession lanes when applicable, in this priority:
            -- Alchemy > Cooking > Jewelcrafting > generic MyProfMats. Items
            -- shared between professions (e.g. Herbs used by Alchemy AND
            -- Inscription) prefer the more relevant active spec.
            if matchingProfs["Alchemy"]
               and (subClassName == "Herb" or subClassName == "Elemental"
                    or subClassName == "Optional Reagents" or subClassName == "Finishing Reagents") then
                return "AlchemyMats", markers
            elseif matchingProfs["Cooking"]
                   and (subClassName == "Cooking" or subClassName == "Meat" or subClassName == "Fish") then
                return "CookingMats", markers
            elseif matchingProfs["Jewelcrafting"]
                   and (subClassName == "Gem" or subClassName == "Jewelcrafting") then
                return "JewelcraftingMats", markers
            end
            return "MyProfMats", markers
        else
            -- Check if an alt needs this reagent
            local altNeeds, altName = VB:AltHasProfessionFor(subClassName)
            if altNeeds then
                markers.altNeeds = true
                markers.altName = altName
                return "SellableReagents", markers
            end

            -- Check AH value vs vendor price
            local ahPrice = VB:GetAHPrice(itemID)
            if ahPrice then
                local vp = vendorPrice or 0
                local ratio = vp > 0 and (ahPrice / vp) or 0
                local goldFloor = (VB:GetConfig("ahThresholdFloor") or 50) * 10000
                if ratio >= (VB:GetConfig("ahThresholdRatio") or 3) and ahPrice >= goldFloor then
                    markers.ahValue = ahPrice
                    markers.sellAH = true
                    return "SellableReagents", markers
                end
            end

            -- Truly vendor-worthy (unless protected)
            if not isProtected then
                markers.trash = true
                return "SellableReagents", markers
            else
                return "Misc", markers
            end
        end
    end

    -- Learnable misc (toys, mounts, pets)
    if VB:IsLearnable(bag, slot, itemID, itemLink) then
        markers.learnable = true
        return "Misc", markers
    end

    -- AH value check
    local ahPrice = VB:GetAHPrice(itemID)
    if ahPrice then
        local ratio = vendorPrice and vendorPrice > 0 and (ahPrice / vendorPrice) or 0
        local goldFloor = (VB:GetConfig("ahThresholdFloor") or 50) * 10000
        if ratio >= (VB:GetConfig("ahThresholdRatio") or 3) and ahPrice >= goldFloor then
            markers.ahValue = ahPrice
        end
    end

    return "Misc", markers
end

----------------------------------------------------------------------
-- Cross-character inventory snapshot
----------------------------------------------------------------------
-- Whether a piece of gear can go into the warband bank (to your other
-- characters): only readable now, as a BoE you once wore looks the same in
-- an item link. VoidGear's Spares tab uses it. nil = not gear / can't tell.
function VB.WarbandOK(bag, slot, itemID)
    local classID = itemID and select(6, C_Item.GetItemInfoInstant(itemID))
    if classID ~= 2 and classID ~= 4 then return nil end
    if not (C_Bank and C_Bank.IsItemAllowedInBankType and Enum.BankType and ItemLocation) then return nil end
    local ok, yes = pcall(C_Bank.IsItemAllowedInBankType, Enum.BankType.Account, ItemLocation:CreateFromBagAndSlot(bag, slot))
    if ok then return yes and true or false end
    return nil
end

function VB:SnapshotInventory()
    local key = VB:GetPlayerKey()
    local displayKey = self:GetPlayerDisplayKey()
    local guid = UnitGUID("player")

    -- One-shot migration: copy legacy Name-Realm entry to GUID key.
    -- (key == guid here once GUID is available; key == displayKey on
    -- pre-PLAYER_LOGIN edge cases. The migration runs once both keys
    -- exist and the GUID slot is empty.)
    VoidBagsDB.characters = VoidBagsDB.characters or {}
    if guid and VoidBagsDB.characters[displayKey] and not VoidBagsDB.characters[guid] then
        VoidBagsDB.characters[guid] = VoidBagsDB.characters[displayKey]
    end
    -- Drop the stale legacy Name-Realm copy once this character is keyed by GUID,
    -- otherwise it lists as a second, outdated entry for the same character.
    if guid and key == guid and displayKey ~= guid then
        VoidBagsDB.characters[displayKey] = nil
    end

    local data = {
        guid = guid,
        displayKey = displayKey,  -- "Name-Realm" for UI
        class = select(2, UnitClass("player")),
        level = UnitLevel("player"),
        money = GetMoney(),
        ilvl = select(2, GetAverageItemLevel()),
        bags = {},
        timestamp = time(),
        -- Keep the profession list UpdateProfessions stored on this record (alts read it).
        professions = VoidBagsDB.characters[key] and VoidBagsDB.characters[key].professions,
        -- and the character bank Bank.lua saved the last time it was open
        bank = VoidBagsDB.characters[key] and VoidBagsDB.characters[key].bank,
        bankTime = VoidBagsDB.characters[key] and VoidBagsDB.characters[key].bankTime,
    }

    -- Include reagent bag (slot 5). Iterating 0..4 silently dropped every
    -- profession reagent from cross-character snapshots.
    local REAGENT = Enum.BagIndex and Enum.BagIndex.ReagentBag or 5
    local snapshotBags = { 0, 1, 2, 3, 4, REAGENT }
    for _, bag in ipairs(snapshotBags) do
        local numSlots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, numSlots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not VoidLib.Secrets.IsSecret(info.itemID) then
                local link = C_Container.GetContainerItemLink(bag, slot)
                data.bags[#data.bags + 1] = {
                    id = info.itemID,
                    count = info.stackCount,
                    link = link,
                    name = C_Item.GetItemNameByID(info.itemID),
                    quality = info.quality,
                    wb = VB.WarbandOK(bag, slot, info.itemID),
                    bag = bag,
                    slot = slot,
                }
            end
        end
    end

    VoidBagsDB.characters[key] = data
end

----------------------------------------------------------------------
-- Get other characters' items
----------------------------------------------------------------------
-- Readable "Name-Realm" for a character record. Records are keyed by GUID
-- ("Player-67-0FEDCC20"), which must never be shown to the player.
function VB:CharacterLabel(key, data)
    if data and data.displayKey then return data.displayKey end
    if type(key) == "string" and key:find("^Player%-") and GetPlayerInfoByGUID then
        local ok, _, _, _, _, _, name, realm = pcall(GetPlayerInfoByGUID, key)
        if ok and name and name ~= "" then
            return name .. "-" .. ((realm and realm ~= "") and realm or (GetRealmName() or "?"))
        end
        return "Unknown character"
    end
    return key
end

function VB:GetCharacterList()
    local list = {}
    local myKey = VB:GetPlayerKey()
    for key, data in pairs(VoidBagsDB.characters or {}) do
        if key ~= myKey then
            list[#list + 1] = { key = key, label = VB:CharacterLabel(key, data), data = data }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

function VB:SearchAllCharacters(searchText)
    local results = {}
    searchText = searchText:lower()
    local IF = VB.ItemFind
    local terms = IF and IF.Terms(searchText)
    for key, data in pairs(VoidBagsDB.characters or {}) do
        for _, item in ipairs(data.bags or {}) do
            if item.name and (item.name:lower():find(searchText, 1, true)
                or (terms and IF.Match(terms, searchText, item.name, item.id, item.link, true))) then
                results[#results + 1] = {
                    character = VB:CharacterLabel(key, data),
                    class = data.class,
                    itemID = item.id,
                    name = item.name,
                    count = item.count,
                    link = item.link,
                    quality = item.quality,
                }
            end
        end
    end
    return results
end
