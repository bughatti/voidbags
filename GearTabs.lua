----------------------------------------------------------------------
-- VoidBags: gear set tabs (the user, 2026-12-06: "on the top right side of voidbags i want a tab like box, this will
-- be for pvp gear, dungeon gear, farming gear and so on ... it will just be however many slots available for a full
-- set ... a heal set, a tnk set and so forth").
--
-- Tabs hang on the bag window's top right edge: Bags | one per set | +. A set is one item per gear slot (no shirt or
-- tabard), per character: VoidBagsCharDB.gearSets = { { name = "PvP", gear = { [invSlot] = itemLink } }, ... }.
-- A set's tab covers the item view with its slots: the piece in each and where it is (worn, in your bags, in the
-- bank, not found). Save worn fills the set from what you wear; an item dropped on a slot (or anywhere on the set)
-- goes in; right-click a slot empties it; Equip puts the whole set on, a click on one piece puts that one on (out of
-- combat). At the bank, Take from bank / Put in bank move the set's pieces between bank and bags (12-07).
-- Set pieces leave the bag view (the folded Gear Sets bar, Categories.lua) and are never sold.
-- Nothing here is secure: the panel covers the secure item buttons instead of hiding them (hiding a frame with
-- secure children is blocked in combat).
----------------------------------------------------------------------
local _, VB = ...
local T = {}
VB.GearTabs = T

local RETAIL = (select(4, GetBuildInfo()) or 0) >= 100000
local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local EquipByName = (C_Item and C_Item.EquipItemByName) or EquipItemByName
local MAX_SETS = 8

-- the slots, two columns in paper-doll order: { invSlot, label, slot name for the empty-slot art }
local SLOTS = {
    { 1, "Head", "HeadSlot" }, { 2, "Neck", "NeckSlot" }, { 3, "Shoulder", "ShoulderSlot" },
    { 15, "Back", "BackSlot" }, { 5, "Chest", "ChestSlot" }, { 9, "Wrist", "WristSlot" },
    { 16, "Main Hand", "MainHandSlot" }, { 17, "Off Hand", "SecondaryHandSlot" },
    { 18, "Ranged", "RangedSlot" },
    { 10, "Hands", "HandsSlot" }, { 6, "Waist", "WaistSlot" }, { 7, "Legs", "LegsSlot" }, { 8, "Feet", "FeetSlot" },
    { 11, "Ring", "Finger0Slot" }, { 12, "Ring", "Finger1Slot" },
    { 13, "Trinket", "Trinket0Slot" }, { 14, "Trinket", "Trinket1Slot" },
}
if RETAIL then table.remove(SLOTS, 9) end   -- retail has no ranged slot (ranged weapons are main hand)
local LEFT_ROWS = RETAIL and 8 or 9

local FITS = {
    [1] = { INVTYPE_HEAD = true }, [2] = { INVTYPE_NECK = true }, [3] = { INVTYPE_SHOULDER = true },
    [15] = { INVTYPE_CLOAK = true }, [5] = { INVTYPE_CHEST = true, INVTYPE_ROBE = true },
    [9] = { INVTYPE_WRIST = true }, [10] = { INVTYPE_HAND = true }, [6] = { INVTYPE_WAIST = true },
    [7] = { INVTYPE_LEGS = true }, [8] = { INVTYPE_FEET = true },
    [11] = { INVTYPE_FINGER = true }, [12] = { INVTYPE_FINGER = true },
    [13] = { INVTYPE_TRINKET = true }, [14] = { INVTYPE_TRINKET = true },
    [16] = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true },
    [17] = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true },
    [18] = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true, INVTYPE_RELIC = true },
}
if RETAIL then FITS[16].INVTYPE_RANGED, FITS[16].INVTYPE_RANGEDRIGHT = true, true end

local function say(msg) print(VB.C_CYAN .. "[VoidBags]|r " .. msg) end

-- one screen pixel in this frame's UI units (the bag window can have its own scale)
local function VoidPX(f)
    local sc = (f or UIParent) and (f or UIParent):GetEffectiveScale()
    if sc and sc > 0 and PixelUtil and PixelUtil.GetPixelToUIUnitFactor then return PixelUtil.GetPixelToUIUnitFactor() / sc end
    return 1
end
-- v rounded to whole pixels
local function Snap(v, px) return math.floor(v / px + 0.5) * px end

-- A box with a 1-pixel border from four anchored textures (Income.lua's PixelBox: a backdrop's 1 px edge vanished
-- on some sides, the user 2026-12-06). Returns the box's paint: paint(r, g, b, a [, bgR, bgG, bgB, bgA]).
local function PixelEdges(f)
    local px = VoidPX(f) * 1.01
    local function tex(layer, sub)
        local t = f:CreateTexture(nil, layer, nil, sub)
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
        return t
    end
    local bg = tex("BACKGROUND", -8)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", px, -px)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -px, px)
    local top, bottom, left, right = tex("OVERLAY", 7), tex("OVERLAY", 7), tex("OVERLAY", 7), tex("OVERLAY", 7)
    top:SetPoint("TOPLEFT", f, "TOPLEFT"); top:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, -px)
    bottom:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, px); bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
    left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -px); left:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", px, px)
    right:SetPoint("TOPLEFT", f, "TOPRIGHT", -px, -px); right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, px)
    return function(r, g, b, a, br, bgg, bb, ba)
        for _, t in ipairs({ top, bottom, left, right }) do t:SetVertexColor(r, g, b, a) end
        bg:SetVertexColor(br or 0.05, bgg or 0.05, bb or 0.07, ba or 0.9)
    end
end
local function idOf(link)
    return type(link) == "string" and tonumber((link:match("item:(%d+)"))) or nil
end
local function secret(v) return VoidLib and VoidLib.Secrets and VoidLib.Secrets.IsSecret(v) end

----------------------------------------------------------------------
-- Data
----------------------------------------------------------------------
function T.Sets()
    VoidBagsCharDB = VoidBagsCharDB or {}
    local s = VoidBagsCharDB.gearSets
    if type(s) ~= "table" then
        -- the three the user asked for, and Raid (12-14); + adds more (a heal set, a tank set...)
        s = { { name = "PvP", gear = {} }, { name = "Dungeon", gear = {} }, { name = "Raid", gear = {} },
              { name = "Farming", gear = {} } }
        VoidBagsCharDB.gearSets = s
        VoidBagsCharDB.raidTab = true
    elseif not VoidBagsCharDB.raidTab then
        -- 2026-12-14 (the user: Raid on VoidSequencer's activity switch "and have a gear tab also"): characters made
        -- before get a Raid tab once, after Dungeon (or at the end); one deleted later stays deleted
        VoidBagsCharDB.raidTab = true
        local has, after = false, nil
        for i, set in ipairs(s) do
            if type(set) == "table" and type(set.name) == "string" then
                if set.name:lower() == "raid" then has = true end
                if set.name == "Dungeon" then after = i end
            end
        end
        if not has and #s < MAX_SETS then
            table.insert(s, (after or #s) + 1, { name = "Raid", gear = {} })
        end
    end
    return s
end

-- itemID -> the first set holding it (rebuilt whenever a set changes)
local index
local function reindex()
    index = {}
    for _, s in ipairs(T.Sets()) do
        for _, link in pairs(s.gear or {}) do
            local id = idOf(link)
            if id and not index[id] then index[id] = s.name end
        end
    end
end
function VB.InGearSet(itemID)
    if not itemID or secret(itemID) then return nil end
    if not index then reindex() end
    return index[itemID]
end

-- How many copies of this item the sets keep (the most any one set uses: two of a ring or a dagger = 2), and the
-- exact links they hold (an enchanted copy is the set's own). A copy beyond that is an ordinary item you can sell
-- (the user, 2026-12-08: a second drop of something already in a set vanished from the Bags view).
-- -> copies (the most one set uses), { { link, link }, ... } = each set's links of this item (the caller compares
-- versions per set)
function VB.GearSetCopies(itemID)
    if not itemID or secret(itemID) then return 0, {} end
    local most, perSet = 0, {}
    for _, s in ipairs(T.Sets()) do
        local here = {}
        for _, link in pairs(s.gear or {}) do
            if idOf(link) == itemID then here[#here + 1] = link end
        end
        if #here > most then most = #here end
        if #here > 0 then perSet[#perSet + 1] = here end
    end
    return most, perSet
end

local function count(set)
    local n = 0
    for _, s in ipairs(SLOTS) do if set.gear[s[1]] then n = n + 1 end end
    return n
end

-- a bag slot holding this item: the exact link first, else any copy (enchanted since, say). used = bag spots this
-- Equip already took (the bags only change when the server answers)
local function bagSpot(id, link, used)
    local any
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local l = C_Container.GetContainerItemLink(bag, slot)
            if l and not secret(l) and not (used and used[bag .. ":" .. slot]) then
                if l == link then return bag, slot end
                if not any and idOf(l) == id then any = { bag, slot } end
            end
        end
    end
    if any then return any[1], any[2] end
end

local function wornAnywhere(id)
    for _, s in ipairs(SLOTS) do
        if GetInventoryItemID("player", s[1]) == id then return s[1] end
    end
end

-- where a set piece is now: "worn", "bags", "bank" or "missing"
local function where(link)
    local id = idOf(link)
    if not id then return nil end
    if wornAnywhere(id) then return "worn" end
    if bagSpot(id, link) then return "bags" end
    local all, carried = GetItemCount(id, true) or 0, GetItemCount(id) or 0
    if all > carried then return "bank" end
    return "missing"
end

local STATUS = {
    worn = { "Worn", 0.35, 0.90, 0.35 },
    bags = { "In your bags", 0.40, 0.80, 1.00 },
    bank = { "In the bank", 0.95, 0.80, 0.40 },
    missing = { "Not found", 1.00, 0.35, 0.35 },
}

----------------------------------------------------------------------
-- Putting gear on
----------------------------------------------------------------------
-- one slot of the set; returns "on" (moved), "ok" (already on) or the piece's status when it can't be put on.
-- pass = { done = {[invSlot]}, used = {["bag:slot"]} }: what this Equip already moved. Worn slots and bags only
-- change when the server answers, so crossed rings would otherwise be swapped there and straight back.
local function equipSlot(set, slot, pass)
    pass = pass or { done = {}, used = {} }
    local link = set.gear[slot]
    local id = idOf(link)
    if not id or pass.done[slot] then return "ok" end
    -- the same item on: done, unless it's another version of it ("of the Monkey" vs "of the Eagle") and the set's
    -- own copy is in your bags (Sol 12-07). An enchant or gem changes the link too, so with no exact copy in the bags
    -- what you wear counts.
    if GetInventoryItemID("player", slot) == id then
        local b, s = bagSpot(id, link, pass.used)
        if GetInventoryItemLink("player", slot) == link or not (b and C_Container.GetContainerItemLink(b, s) == link) then
            return "ok"
        end
    end
    -- worn in another slot (rings, trinkets or weapons the other way round): swap the two, like dragging it on the
    -- character sheet; not when the set wants it where it is
    for _, s in ipairs(SLOTS) do
        local o = s[1]
        if o ~= slot and not pass.done[o] and GetInventoryItemID("player", o) == id and idOf(set.gear[o]) ~= id then
            ClearCursor()
            PickupInventoryItem(o)
            PickupInventoryItem(slot)
            ClearCursor()
            pass.done[slot] = true
            -- the piece that was here went to o: that slot is done too when the set wants it there
            if idOf(set.gear[o]) == GetInventoryItemID("player", slot) then pass.done[o] = true end
            return "on"
        end
    end
    local bag, bslot = bagSpot(id, link, pass.used)
    if not bag then return where(link) end
    pass.used[bag .. ":" .. bslot] = true
    pass.done[slot] = true
    local info = C_Container.GetContainerItemInfo(bag, bslot)
    if info and not info.isBound then
        -- not soulbound yet: the game's own equip asks "this will bind it to you" first. Done after the other pieces,
        -- one per click: moving more gear while that question is up drops it (Sol 12-07)
        pass.bind = pass.bind or {}
        table.insert(pass.bind, { C_Container.GetContainerItemLink(bag, bslot) or link, slot })
        return "on"
    end
    ClearCursor()
    C_Container.PickupContainerItem(bag, bslot)
    PickupInventoryItem(slot)
    ClearCursor()
    return "on"
end

function T:Equip(set)
    if InCombatLockdown() then say("gear can't be changed in combat.") return end
    if count(set) == 0 then say(set.name .. " is empty: wear the set and click Save worn.") return end
    local on, away, pass = 0, {}, { done = {}, used = {} }
    -- main hand before off hand (a new two-hander can push the off hand off): SLOTS is in that order
    for _, s in ipairs(SLOTS) do
        local r = equipSlot(set, s[1], pass)
        if r == "on" then on = on + 1
        elseif r ~= "ok" then away[#away + 1] = set.gear[s[1]] .. " (" .. STATUS[r][1]:lower() .. ")" end
    end
    local bind = pass.bind or {}
    if bind[1] then EquipByName(bind[1][1], bind[1][2]) end
    if #bind > 1 then
        on = on - (#bind - 1)
        local rest = {}
        for i = 2, #bind do rest[#rest + 1] = bind[i][1] end
        say("Not soulbound yet (each asks to bind first): " .. table.concat(rest, ", ") .. ". Click again for the next.")
    end
    if on == 0 and #away == 0 then say("you're already wearing " .. set.name .. ".")
    else say(("%s: %d piece%s put on."):format(set.name, on, on == 1 and "" or "s")) end
    if #away > 0 then say("Not in your bags: " .. table.concat(away, ", ")) end
end

----------------------------------------------------------------------
-- Bank (the user, 2026-12-07: "I don't have all my gear in my bags, I was farming last night and needed space").
-- At the bank, Take from bank moves the set's pieces that are in the bank into your bags; Put in bank moves the
-- set's pieces in your bags into the bank. Whole pieces into empty slots (C_Container.PickupContainerItem, the same
-- as dragging them; no protected call). Gear only goes in plain bags: not a profession, soul, quiver or reagent bag.
----------------------------------------------------------------------
local function atBank() return VB.BankIsOpen and VB.BankIsOpen() and true or false end

local function bankBags()
    local ok, list = pcall(function() return VB.CharacterBankBags and VB.CharacterBankBags() end)
    return ok and type(list) == "table" and list or {}
end
local function myBags()
    local t = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do t[#t + 1] = bag end
    return t
end

-- empty slots that take gear, in order: { {bag, slot}, ... }
local function emptySlots(bags)
    local out = {}
    for _, bag in ipairs(bags) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if n > 0 and (family == nil or family == 0) then
            for slot = 1, n do
                if not C_Container.GetContainerItemID(bag, slot) then out[#out + 1] = { bag, slot } end
            end
        end
    end
    return out
end

-- the set's pieces sitting in these containers (not worn, not locked): { {bag, slot}, ... }, one spot per piece.
-- Each slot is read once (a bank can be 9 tabs of 98), then the pieces are matched: the exact link first, else
-- any copy of the item (enchanted since, say).
local function piecesIn(set, bags)
    local want, ids = {}, {}
    for _, s in ipairs(SLOTS) do
        local link = set.gear[s[1]]
        local id = idOf(link)
        -- a piece you wear is where it belongs; two set slots with the same item (two of one ring) count twice
        if id and GetInventoryItemID("player", s[1]) ~= id then want[#want + 1] = { id = id, link = link }; ids[id] = true end
    end
    if #want == 0 then return {} end
    local spots = {}   -- every slot holding one of those items: { bag, slot, link, id }
    for _, bag in ipairs(bags) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local l = C_Container.GetContainerItemLink(bag, slot)
            local id = l and not secret(l) and idOf(l)
            if id and ids[id] then spots[#spots + 1] = { bag, slot, l, id } end
        end
    end
    local found, taken = {}, {}
    local function pick(w, exact)
        for i, sp in ipairs(spots) do
            if not taken[i] and sp[4] == w.id and (not exact or sp[3] == w.link) then taken[i] = true return sp end
        end
    end
    for _, w in ipairs(want) do
        local sp = pick(w, true) or pick(w, false)
        if sp then
            local info = C_Container.GetContainerItemInfo(sp[1], sp[2])
            if not (info and info.isLocked) then found[#found + 1] = { sp[1], sp[2] } end
        end
    end
    return found
end

-- how many of the set's pieces could move each way right now (for the buttons)
function T:BankCounts(set)
    if not (set and atBank()) then return 0, 0 end
    return #piecesIn(set, bankBags()), #piecesIn(set, myBags())
end

local function move(spots, free)
    local moved = 0
    for i, spot in ipairs(spots) do
        local to = free[i]
        if not to then break end
        ClearCursor()
        C_Container.PickupContainerItem(spot[1], spot[2])
        C_Container.PickupContainerItem(to[1], to[2])
        ClearCursor()
        moved = moved + 1
    end
    return moved
end

function T:TakeFromBank(set)
    if not atBank() then say("open your bank first.") return end
    local spots = piecesIn(set, bankBags())
    if #spots == 0 then say(set.name .. ": nothing of it is in the bank.") return end
    local moved = move(spots, emptySlots(myBags()))
    local left = #spots - moved
    say(("%s: %d piece%s taken from the bank%s."):format(set.name, moved, moved == 1 and "" or "s",
        left > 0 and (", " .. left .. " left there: your bags are full") or ""))
end

function T:PutInBank(set)
    if not atBank() then say("open your bank first.") return end
    local spots = piecesIn(set, myBags())
    if #spots == 0 then say(set.name .. ": none of it is in your bags (pieces you wear stay on).") return end
    local moved = move(spots, emptySlots(bankBags()))
    local left = #spots - moved
    say(("%s: %d piece%s put in the bank%s."):format(set.name, moved, moved == 1 and "" or "s",
        left > 0 and (", " .. left .. " still in your bags: the bank is full") or ""))
end

----------------------------------------------------------------------
-- Changing sets
----------------------------------------------------------------------
local function changed()
    reindex()
    if VB.RelayoutBags then VB:RelayoutBags() end
    T:RefreshTabs()
    T:Draw()
end

local function equipLoc(link)
    return select(4, GetItemInfoInstant(link))
end

-- put an item in a set: the slot given when it fits there, else the first empty slot it fits, else the first it fits
function T:Put(set, slot, link)
    local loc = equipLoc(link)
    if not (slot and FITS[slot] and FITS[slot][loc]) then
        slot = nil
        for _, s in ipairs(SLOTS) do
            if FITS[s[1]][loc] and not set.gear[s[1]] then slot = s[1] break end
        end
        if not slot then
            for _, s in ipairs(SLOTS) do if FITS[s[1]][loc] then slot = s[1] break end end
        end
    end
    if not slot then say(link .. " isn't gear for a set slot.") return end
    set.gear[slot] = link
    -- a two-hander leaves no off hand (unless Titan's Grip: two of them, Sol 12-07)
    if loc == "INVTYPE_2HWEAPON" and slot == 16 and not (IsPlayerSpell and IsPlayerSpell(46917)) then set.gear[17] = nil end
    changed()
end

-- the item on the cursor (picked up from the bags or the character sheet) goes in; it goes back where it was
function T:DropCursor(set, slot)
    local kind, _, link = GetCursorInfo()
    if kind ~= "item" or not link or secret(link) then return false end
    ClearCursor()
    T:Put(set, slot, link)
    return true
end

function T:SaveWorn(set)
    local g = {}
    for _, s in ipairs(SLOTS) do g[s[1]] = GetInventoryItemLink("player", s[1]) end
    set.gear = g
    say(("%s saved: %d pieces."):format(set.name, count(set)))
    changed()
end

local function uniqueName(name, skip)
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    local base, n = name, 1
    local function taken(x)
        for _, s in ipairs(T.Sets()) do if s ~= skip and s.name:lower() == x:lower() then return true end end
    end
    while taken(name) do n = n + 1; name = base .. " " .. n end
    return name
end

-- the name popup's answer: data.set = rename that set, else a new set
function T:Named(data, text)
    local name = uniqueName(text, data and data.set)
    if not name then return end
    local sets = T.Sets()
    if data and data.set then
        data.set.name = name
        changed()
    elseif #sets < MAX_SETS then
        sets[#sets + 1] = { name = name, gear = {} }
        changed()
        T:Select(#sets)
    end
end

function T:Delete(set)
    local sets = T.Sets()
    for i, s in ipairs(sets) do
        if s == set then
            table.remove(sets, i)
            if T.cur and T.cur >= i then T.cur = nil end
            break
        end
    end
    say(set.name .. " deleted (its items are where they were).")
    T:Select(T.cur)
    changed()
end

local function editBox(p) return p and ((p.GetEditBox and p:GetEditBox()) or p.EditBox or p.editBox) end
StaticPopupDialogs["VOIDBAGS_SET_NAME"] = {
    text = "%s", button1 = OKAY, button2 = CANCEL, hasEditBox = true, maxLetters = 20,
    OnShow = function(self, data)
        local eb = editBox(self)
        if eb then eb:SetText(data and data.set and data.set.name or ""); eb:HighlightText(); eb:SetFocus() end
    end,
    OnAccept = function(self, data) local eb = editBox(self); T:Named(data, eb and eb:GetText()) end,
    EditBoxOnEnterPressed = function(self, data)
        local p = self:GetParent()
        T:Named(data or (p and p.data), self:GetText())
        if p then p:Hide() end
    end,
    EditBoxOnEscapePressed = function(self) local p = self:GetParent(); if p then p:Hide() end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["VOIDBAGS_SET_DELETE"] = {
    text = "Delete the %s gear set? Its items stay where they are.", button1 = YES, button2 = NO,
    OnAccept = function(_, data) if data and data.set then T:Delete(data.set) end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["VOIDBAGS_SET_SAVE"] = {
    text = "Replace the %s set with the gear you're wearing now?", button1 = YES, button2 = NO,
    OnAccept = function(_, data) if data and data.set then T:SaveWorn(data.set) end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

----------------------------------------------------------------------
-- UI: the tab strip
----------------------------------------------------------------------
local frame, strip, panel
local tabs = {}

local function tabTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.kind == "bags" then
        GameTooltip:AddLine("Bags", 0, 0.78, 1)
        GameTooltip:AddLine("Your bags. Swap Gear and gear set pieces are in their own tabs.", 0.85, 0.85, 0.85, true)
    elseif self.kind == "swap" then
        GameTooltip:AddLine("Swap Gear", 0.40, 0.90, 0.75)
        GameTooltip:AddLine("Items you keep apart (riding gear, stealth gear...); never sold. To add or remove items, click Swap at the top, then the items.", 0.85, 0.85, 0.85, true)
    elseif self.kind == "add" then
        GameTooltip:AddLine("New gear set", 0, 0.78, 1)
        GameTooltip:AddLine("A tab for another set: a heal set, a tank set...", 0.85, 0.85, 0.85, true)
    else
        local set = T.Sets()[self.i]
        if not set then return end
        GameTooltip:AddLine(set.name .. " set", 0, 0.78, 1)
        GameTooltip:AddLine(("%d of %d slots filled."):format(count(set), #SLOTS), 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Click: show it. Right-click: rename or delete.", 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

local function tabMenu(self)
    local set = T.Sets()[self.i]
    if not set then return end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        StaticPopup_Show("VOIDBAGS_SET_NAME", "New name for the " .. set.name .. " set:", nil, { set = set })
        return
    end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateTitle(set.name)
        root:CreateButton("Rename", function()
            StaticPopup_Show("VOIDBAGS_SET_NAME", "New name for the " .. set.name .. " set:", nil, { set = set })
        end)
        root:CreateButton("Delete", function()
            StaticPopup_Show("VOIDBAGS_SET_DELETE", set.name, nil, { set = set })
        end)
    end)
end

-- a set's box icon: by its name (PvP, Dungeon, Farming, Heal, Tank), else its chest or weapon, else a chest piece
local function setIcon(set)
    local n = (set.name or ""):lower()
    if n:find("pvp") then
        return UnitFactionGroup("player") == "Alliance" and "Interface\\Icons\\INV_BannerPVP_02"
            or "Interface\\Icons\\INV_BannerPVP_01"
    end
    if n:find("dung") or n:find("raid") then return "Interface\\Icons\\INV_Misc_Key_03" end
    if n:find("farm") or n:find("gather") then return "Interface\\Icons\\INV_Misc_Herb_07" end
    if n:find("heal") then return "Interface\\Icons\\Spell_Holy_FlashHeal" end
    if n:find("tank") then return "Interface\\Icons\\INV_Shield_06" end
    local id = idOf(set.gear[5]) or idOf(set.gear[16])
    return id and GetItemIcon(id) or "Interface\\Icons\\INV_Chest_Chain"
end

local TAB, TAB_H, ICON = 46, 44, 26   -- box width / height, icon size (icon on top, the name under it)
local function makeTab()
    local b = CreateFrame("Button", nil, strip)
    b:SetSize(TAB, TAB_H)
    b.paint = PixelEdges(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("TOP", 0, -4)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.text = b:CreateFontString(nil, "OVERLAY")
    VB:SetFont(b.text, 8, "")
    b.text:SetPoint("BOTTOMLEFT", 2, 3)
    b.text:SetPoint("BOTTOMRIGHT", -2, 3)
    b.text:SetWordWrap(false)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(VB.palette.accent[1], VB.palette.accent[2], VB.palette.accent[3], 0.12)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if self.kind == "add" then
            if #T.Sets() >= MAX_SETS then say("up to " .. MAX_SETS .. " gear sets.") return end
            StaticPopup_Show("VOIDBAGS_SET_NAME", "Name of the new gear set (Heal, Tank...):", nil, {})
        elseif self.kind == "bags" then
            T:Select(nil)
        elseif self.kind == "swap" then
            T:Select("swap")
        elseif button == "RightButton" then
            tabMenu(self)
        else
            T:Select(self.i)
        end
    end)
    -- drop an item on a set's tab: it goes in that set
    b:SetScript("OnReceiveDrag", function(self)
        local set = self.kind == "set" and T.Sets()[self.i]
        if set then T:DropCursor(set) end
    end)
    b:SetScript("OnEnter", tabTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

function T:RefreshTabs()
    if not strip then return end
    local list = { { kind = "bags", text = "Bags", icon = "Interface\\Icons\\INV_Misc_Bag_07" },
        { kind = "swap", text = "Swap Gear", icon = "Interface\\Icons\\INV_Boots_05" } }
    for i, s in ipairs(T.Sets()) do list[#list + 1] = { kind = "set", i = i, text = s.name, icon = setIcon(s) } end
    if #T.Sets() < MAX_SETS then list[#list + 1] = { kind = "add", text = "", icon = "Interface\\Buttons\\UI-PlusButton-Up" } end
    local px = VoidPX(strip)
    local y = 0
    for n, d in ipairs(list) do
        local b = tabs[n] or makeTab()
        tabs[n] = b
        b.kind, b.i = d.kind, d.i
        local active = (d.kind == "bags" and T.cur == nil and VB.bagView ~= "swap")
            or (d.kind == "swap" and VB.bagView == "swap") or (d.kind == "set" and T.cur == d.i)
        local add = d.kind == "add"
        local h = Snap(add and 26 or TAB_H, px)   -- the + box is a short one; whole pixels (see T:Layout)
        b:SetSize(Snap(TAB, px), h)
        b.icon:SetTexture(d.icon)
        b.icon:ClearAllPoints()   -- boxes are reused: set the icon's place every time
        if add then
            b.icon:SetPoint("CENTER")
            b.icon:SetSize(18, 18)
            b.icon:SetTexCoord(0, 1, 0, 1)
        else
            b.icon:SetPoint("TOP", 0, -4)
            b.icon:SetSize(ICON, ICON)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        b.icon:SetDesaturated(not active and not add)
        b.icon:SetAlpha(active and 1 or 0.8)
        b.text:SetText(active and ("|cffffffff" .. d.text .. "|r") or ("|cffaaaaaa" .. d.text .. "|r"))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, -y)
        -- every box has the bag window's blue outline; the open one a bright one
        local a = VB.palette.accent
        if active then b.paint(a[1], a[2], a[3], 1, 0.03, 0.10, 0.14, 0.95)
        else b.paint(a[1], a[2], a[3], 0.45, 0.05, 0.05, 0.07, 0.9) end
        b:Show()
        y = y + h + Snap(3, px)
    end
    for n = #list + 1, #tabs do tabs[n]:Hide() end
    strip:SetSize(Snap(TAB, px), math.max(1, y))
    T:Layout()
end


----------------------------------------------------------------------
-- UI: a set's panel (covers the item view)
----------------------------------------------------------------------
local rows = {}
local ROW_H = 34

local function rowTip(self)
    local set = T.Sets()[T.cur or 0]
    if not set then return end
    local link = set.gear[self.slot]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if link then
        GameTooltip:SetHyperlink(link)
        local st = STATUS[where(link)]
        if st then GameTooltip:AddLine(st[1], st[2], st[3], st[4]) end
        GameTooltip:AddLine("Click: put this piece on. Right-click: take it out of the set.", 0.7, 0.7, 0.7, true)
    else
        GameTooltip:AddLine(self.label, 1, 1, 1)
        GameTooltip:AddLine("Empty: drop an item here to put it in the set.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

local function makeRow(i, s)
    local r = CreateFrame("Button", nil, panel)   -- placed by T:Layout (on whole pixels)
    r.slot, r.label = s[1], s[2]
    r.left = i <= LEFT_ROWS
    r.k = (r.left and i or i - LEFT_ROWS) - 1
    local bg = r:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.03)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(VB.palette.accent[1], VB.palette.accent[2], VB.palette.accent[3], 0.12)
    r.border = CreateFrame("Frame", nil, r)   -- the icon's box (a pixel border in the piece's status colour)
    r.border:SetSize(30, 30)                  -- size and place: T:Layout
    r.border:SetPoint("TOPLEFT", 1, -1)
    r.paint = PixelEdges(r.border)
    r.icon = r.border:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("TOPLEFT", 2, -2)
    r.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local ok, _, tex = pcall(GetInventorySlotInfo, s[3])
    r.emptyTex = ok and tex or 136528
    r.top = r:CreateFontString(nil, "OVERLAY")
    VB:SetFont(r.top, 9, "")
    r.top:SetPoint("TOPLEFT", r.border, "TOPRIGHT", 6, -1)
    r.top:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    r.top:SetJustifyH("LEFT")
    r.name = r:CreateFontString(nil, "OVERLAY")
    VB:SetFont(r.name, 11, "")
    r.name:SetPoint("BOTTOMLEFT", r.border, "BOTTOMRIGHT", 6, 1)
    r.name:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, button)
        local set = T.Sets()[T.cur or 0]
        if not set then return end
        if T:DropCursor(set, self.slot) then return end
        local link = set.gear[self.slot]
        if button == "RightButton" then
            if link then set.gear[self.slot] = nil; changed() end
        elseif link and IsModifiedClick("CHATLINK") then
            ChatEdit_InsertLink(link)
        elseif link then
            if InCombatLockdown() then say("gear can't be changed in combat.") return end
            local res = equipSlot(set, self.slot)
            if STATUS[res] then say(link .. ": " .. STATUS[res][1]:lower() .. ".") end
        end
    end)
    r:SetScript("OnReceiveDrag", function(self)
        local set = T.Sets()[T.cur or 0]
        if set then T:DropCursor(set, self.slot) end
    end)
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function makeButton(text, w, onClick, tip)
    local b = CreateFrame("Button", nil, panel)
    b:SetSize(w, 20)
    local a = VB.palette.accent
    PixelEdges(b)(a[1], a[2], a[3], 0.45, 0.06, 0.06, 0.08, 0.9)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(a[1], a[2], a[3], 0.12)
    local t = b:CreateFontString(nil, "OVERLAY")
    VB:SetFont(t, 10, "")
    t:SetPoint("CENTER")
    t:SetText(text)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- Put the set panel, its slots and the tab column on whole screen pixels. The bag window sits wherever it was
-- dragged, on a fraction of a pixel; a 1 px border edge on a half-pixel tie isn't drawn at all (measured 12-06:
-- the Head slot's top line missing, the Neck slot's there). Offsets from the window are corrected by its fraction,
-- and every size and step inside is a whole number of pixels.
function T:Layout()
    if not (frame and panel and strip) then return end
    local l, t, rgt = frame:GetLeft(), frame:GetTop(), frame:GetRight()
    if not (l and t and rgt) then return end
    local px = VoidPX(frame)
    local function frac(v) return ((v / px) % 1) * px end
    local top = -Snap(28, px) - frac(t)
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", frame, "TOPRIGHT", Snap(2, px) - frac(rgt), top)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", Snap(4, px) - frac(l), top)
    panel:SetPoint("BOTTOMRIGHT", frame.scroll, "BOTTOMRIGHT", 24, -2)
    -- inside the panel: two columns of slots, everything in whole pixels from its top left
    local pw = Snap(panel:GetWidth() or 400, px)
    local m, gap = Snap(6, px), Snap(6, px)
    local colW = Snap((pw - 2 * m - gap) / 2, px)
    local rowH, step, y0 = Snap(ROW_H - 2, px), Snap(ROW_H, px), Snap(52, px)
    local box, one = Snap(30, px), Snap(1, px)
    for _, r in ipairs(rows) do
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", panel, "TOPLEFT", r.left and m or (m + colW + gap), -(y0 + r.k * step))
        r:SetSize(colW, rowH)
        r.border:SetSize(box, box)
        r.border:ClearAllPoints()
        r.border:SetPoint("TOPLEFT", r, "TOPLEFT", one, -one)
    end
    local bw, bh = Snap(56, px), Snap(20, px)
    panel.equip:SetSize(bw, bh)
    panel.equip:ClearAllPoints()
    panel.equip:SetPoint("TOPLEFT", panel, "TOPLEFT", pw - Snap(8, px) - bw, -Snap(6, px))
    panel.save:SetSize(Snap(72, px), bh)
    panel.save:ClearAllPoints()
    panel.save:SetPoint("TOPRIGHT", panel.equip, "TOPLEFT", -Snap(4, px), 0)
    T:LayoutBankButtons()
end
-- Take from bank / Put in bank, right to left before Save worn, whichever are shown
function T:LayoutBankButtons()
    if not (frame and panel and panel.take) then return end
    local px = VoidPX(frame)
    local bh, gap = Snap(20, px), Snap(4, px)
    local anchor = panel.save
    for _, b in ipairs({ panel.take, panel.put }) do
        b:SetSize(Snap(b == panel.take and 96 or 80, px), bh)
        b:ClearAllPoints()
        if b:IsShown() then
            b:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -gap, 0)
            anchor = b
        end
    end
end
local function buildPanel()
    panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -28)
    panel:SetPoint("BOTTOMRIGHT", frame.scroll, "BOTTOMRIGHT", 24, -2)
    panel:SetFrameLevel(frame:GetFrameLevel() + 200)   -- over the item buttons, under the closed-bags mouse blocker
    panel:SetClipsChildren(true)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.07, 1)
    panel:EnableMouse(true)          -- the secure item buttons under it get no clicks
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function() end)
    -- an item dropped anywhere on the set goes in its slot
    local function drop()
        local set = T.Sets()[T.cur or 0]
        if set then T:DropCursor(set) end
    end
    panel:SetScript("OnReceiveDrag", drop)
    panel:SetScript("OnMouseUp", drop)

    panel.title = panel:CreateFontString(nil, "OVERLAY")
    VB:SetFont(panel.title, 13, "OUTLINE")
    panel.title:SetPoint("TOPLEFT", 8, -8)
    panel.info = panel:CreateFontString(nil, "OVERLAY")
    VB:SetFont(panel.info, 10, "")
    panel.info:SetPoint("LEFT", panel.title, "RIGHT", 8, 0)
    panel.hint = panel:CreateFontString(nil, "OVERLAY")
    VB:SetFont(panel.hint, 9, "")
    panel.hint:SetPoint("TOPLEFT", 8, -30)
    panel.hint:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
    panel.hint:SetJustifyH("LEFT")
    panel.hint:SetTextColor(0.6, 0.6, 0.6)
    panel.hint:SetText("Drop an item on the set to put it in. Right-click a slot to take it out.")

    panel.equip = makeButton("|cff66e6bfEquip|r", 56, function()
        local set = T.Sets()[T.cur or 0]
        if set then T:Equip(set) end
    end, "Put this whole set on (out of combat). Pieces in the bank or not found are listed in chat.")
    panel.equip:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -6)
    panel.save = makeButton(VB.C_DIM .. "Save worn|r", 72, function()
        local set = T.Sets()[T.cur or 0]
        if not set then return end
        if count(set) > 0 then StaticPopup_Show("VOIDBAGS_SET_SAVE", set.name, nil, { set = set })
        else T:SaveWorn(set) end
    end, "Make this set what you're wearing now (all gear slots but shirt and tabard).")
    panel.save:SetPoint("RIGHT", panel.equip, "LEFT", -4, 0)
    -- at the bank only, and only when there's something to move
    panel.take = makeButton("|cffffcc66Take from bank|r", 96, function()
        local set = T.Sets()[T.cur or 0]
        if set then T:TakeFromBank(set) end
    end, "Move this set's pieces from your bank into your bags (as many as fit).")
    panel.put = makeButton(VB.C_DIM .. "Put in bank|r", 80, function()
        local set = T.Sets()[T.cur or 0]
        if set then T:PutInBank(set) end
    end, "Move this set's pieces from your bags into your bank, to free up space. Pieces you wear stay on.")
    panel.take:Hide(); panel.put:Hide()

    for i, s in ipairs(SLOTS) do rows[i] = makeRow(i, s) end

    -- keep the slots' places current while the set shows (one redraw per burst of bag / gear events)
    local ev = CreateFrame("Frame", nil, panel)
    local queued = false
    ev:SetScript("OnEvent", function(_, event)
        -- the bank's contents come in a moment after it opens (Bank.lua reads its tabs 0.3 s later)
        if event == "BANKFRAME_OPENED" then C_Timer.After(0.8, function() T:Draw() end) end
        if queued then return end
        queued = true
        C_Timer.After(0.2, function() queued = false; T:Draw() end)
    end)
    panel:SetScript("OnShow", function()
        ev:RegisterEvent("BAG_UPDATE_DELAYED")
        ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        ev:RegisterEvent("BANKFRAME_OPENED")   -- the bank buttons come and go
        ev:RegisterEvent("BANKFRAME_CLOSED")
        pcall(ev.RegisterEvent, ev, "PLAYERBANKSLOTS_CHANGED")
    end)
    panel:SetScript("OnHide", function() ev:UnregisterAllEvents() end)
    panel:Hide()
end

function T:Draw()
    if not (panel and panel:IsShown()) then return end
    local set = T.Sets()[T.cur or 0]
    if not set then return end
    panel.title:SetText(VB.C_CYAN .. set.name .. "|r")
    local filled, away = 0, 0
    for i, s in ipairs(SLOTS) do
        local r = rows[i]
        local link = set.gear[s[1]]
        local id = idOf(link)
        if id then
            filled = filled + 1
            local w = where(link)
            local st = STATUS[w]
            if w == "bank" or w == "missing" then away = away + 1 end
            r.icon:SetTexture(GetItemIcon(id) or 134400)
            r.icon:SetDesaturated(w == "missing")
            r.icon:SetAlpha(w == "missing" and 0.5 or 1)
            r.name:SetText(link)
            r.top:SetText(("%s  |cff%02x%02x%02x%s|r"):format(s[2], st[2] * 255, st[3] * 255, st[4] * 255, st[1]))
            r.paint(st[2], st[3], st[4], 0.9)
        else
            r.icon:SetTexture(r.emptyTex)
            r.icon:SetDesaturated(true)
            r.icon:SetAlpha(0.35)
            r.name:SetText("|cff666666empty|r")
            r.top:SetText(s[2])
            r.paint(VB.palette.accent[1], VB.palette.accent[2], VB.palette.accent[3], 0.3)
        end
        r.top:SetTextColor(0.75, 0.75, 0.75)
    end
    panel.info:SetText(VB.C_DIM .. ("%d/%d slots"):format(filled, #SLOTS)
        .. (away > 0 and ("  |cffff7070" .. away .. " not in your bags|r") or "") .. "|r")
    local inBank, inBags = T:BankCounts(set)
    panel.take:SetShown(inBank > 0)
    panel.put:SetShown(inBags > 0)
    T:LayoutBankButtons()
    if filled == 0 then
        panel.hint:SetText("Empty set: wear the gear and click Save worn, or drop items on it.")
    else
        panel.hint:SetText("Drop an item on the set to put it in. Right-click a slot to take it out.")
    end
end

-- nil = the Bags tab, "swap" = the Swap Gear tab (the bag view showing only Swap Gear), a number = that set
function T:Select(i)
    local view = (i == "swap") and "swap" or nil
    if view or (i and not T.Sets()[i]) then i = nil end
    T.cur = i
    if panel then
        panel:SetShown(i ~= nil)
        T:Draw()
    end
    if VB.bagView ~= view then
        VB.bagView = view
        if VB.RelayoutBags then VB:RelayoutBags() end
    end
    T:RefreshTabs()
end

function T:Attach(f)
    frame = f
    -- a column of boxes just outside the window's right edge, from the top (the user, 2026-12-06: "right box tabs
    -- on the top right"; a row along the top edge was the first try)
    strip = CreateFrame("Frame", nil, f)
    strip:SetSize(TAB, 1)
    strip:SetPoint("TOPLEFT", f, "TOPRIGHT", 1, -28)
    f:SetClampRectInsets(0, TAB + 2, 0, 0)   -- the tabs stay on screen too
    -- the bag window is only faded when closed (secure children); the tabs sit outside its mouse blocker, so they
    -- hide with it instead
    strip:SetShown(f:GetAlpha() > 0)
    hooksecurefunc(f, "SetAlpha", function(_, a) strip:SetShown(a > 0) end)
    buildPanel()
    T:RefreshTabs()   -- lays them out too
    -- back on whole pixels after a move, a resize or a UI scale change
    f:HookScript("OnSizeChanged", function() T:Layout() end)
    hooksecurefunc(f, "StopMovingOrSizing", function() T:Layout() end)
    local sc = CreateFrame("Frame")
    sc:RegisterEvent("UI_SCALE_CHANGED")
    sc:RegisterEvent("DISPLAY_SIZE_CHANGED")
    sc:SetScript("OnEvent", function() C_Timer.After(0, function() T:Layout() end) end)
end

-- the sets are per character: drop the index when this character's saved values come in
local ef = CreateFrame("Frame")
ef:RegisterEvent("PLAYER_LOGIN")
ef:SetScript("OnEvent", function() index = nil; T:RefreshTabs() end)
