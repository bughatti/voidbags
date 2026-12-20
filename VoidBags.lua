----------------------------------------------------------------------
-- VoidBags: Main — bag frame, buttons, layout, markers
----------------------------------------------------------------------
-- VoidSpy hook: enable with /vspy enable VoidBags  (no-op if VoidSpy missing/disabled)
local function dbg(fmt, ...) if VoidSpy and VoidSpy.Log then VoidSpy:Log("VoidBags", fmt, ...) end end

local _, VB = ...

-- StaticPopup edit box: 12.x dialogs expose GetEditBox()/.EditBox; the old
-- lowercase .editBox field is gone (nil).
local function PopupEditBox(p)
    return p and ((p.GetEditBox and p:GetEditBox()) or p.EditBox or p.editBox)
end

-- Split a stack onto the cursor. Classic / WoW Forever: a split that is still on the cursor
-- goes into a trade or mail slot as the WHOLE stack (traced 2026-11-06: split 2 of 9,
-- ClickTradeButton put all 9 in). The fix Classic players do by hand: put the split part
-- in an empty bag slot first, then hand over that stack. While a trade or mail window is
-- open, this does it for you: the part lands in an empty slot and is picked straight back
-- up, so the cursor holds a real stack of exactly that many.
local function HandoffOpen()
    return (TradeFrame and TradeFrame:IsShown()) or (SendMailFrame and SendMailFrame:IsShown()) or false
end

local function FreeSlotBesides(bag, slot)
    for b = 0, (NUM_BAG_SLOTS or 4) do
        local free, family = C_Container.GetContainerNumFreeSlots(b)
        if free and free > 0 and (family == 0 or family == nil) then
            for _, s in ipairs(C_Container.GetContainerFreeSlots(b) or {}) do
                if not (b == bag and s == slot) then return b, s end
            end
        end
    end
end

-- Split log (last 30 steps, VoidBagsDB.splitLog): what happened on a split, read from the
-- SavedVariables after a /reload. Added 2026-11-23 when splitting "stopped working".
local function SplitLog(fmt, ...)
    if not VoidBagsDB then return end
    local log = VoidBagsDB.splitLog or {}
    VoidBagsDB.splitLog = log
    local ok, line = pcall(string.format, fmt, ...)
    log[#log + 1] = date("%H:%M:%S") .. " " .. (ok and line or fmt)
    while #log > 30 do table.remove(log, 1) end
end
VB.SplitLog = SplitLog

local function SplitStackTo(bag, slot, amount)
    local before = C_Container.GetContainerItemInfo(bag, slot)
    C_Container.SplitContainerItem(bag, slot, amount)
    SplitLog("split %s of %s from %d/%d, cursor=%s, handoff=%s", tostring(amount),
        tostring(before and before.stackCount), bag, slot, tostring(CursorHasItem()), tostring(HandoffOpen()))
    if not HandoffOpen() then return end
    local fb, fs = FreeSlotBesides(bag, slot)
    if not fb then
        SplitLog("no free slot")
        print("|cff00c7ffVoidBags|r: no empty bag slot, so the trade or mail may take the whole stack. Free a slot and split again.")
        return
    end
    C_Container.PickupContainerItem(fb, fs)            -- drop the split part in the empty slot
    SplitLog("dropped in %d/%d, cursor=%s", fb, fs, tostring(CursorHasItem()))
    local tries = 0
    local function pickBack()
        tries = tries + 1
        local info = C_Container.GetContainerItemInfo(fb, fs)
        if info and not info.isLocked and not CursorHasItem() then
            C_Container.PickupContainerItem(fb, fs)    -- a real stack of `amount` on the cursor
            SplitLog("picked back %s after %d tries, cursor=%s", tostring(info.stackCount), tries, tostring(CursorHasItem()))
        elseif tries < 30 then
            C_Timer.After(0.1, pickBack)
        else
            SplitLog("pick back gave up: info=%s locked=%s cursor=%s", tostring(info ~= nil),
                tostring(info and info.isLocked), tostring(CursorHasItem()))
        end
    end
    C_Timer.After(0.1, pickBack)
end
VB.SplitStackTo = SplitStackTo

-- Open Blizzard's stack-split prompt with multiple compatibility paths.
-- Midnight 12.0.5 removed the OpenStackSplitFrame() global; the method form
-- on StackSplitFrame is what survived. If both are missing, fall back to a
-- StaticPopup with a numeric input. Returns true on success.
-- Blizzard's split box is HIGH strata like the bag window, and since the bag window became
-- toplevel (2026-11-16) it could open BEHIND the bags. DIALOG puts it above them.
local function FrontSplitBox()
    local f = StackSplitFrame
    if not f then return end
    f:SetFrameStrata("DIALOG")
    f:Raise()
    local owner = f.owner
    SplitLog("box open for %s: shown=%s strata=%s level=%d, item button %s level %d",
        owner and owner.GetName and tostring(owner:GetName()) or "?",
        tostring(f:IsVisible()), f:GetFrameStrata(), f:GetFrameLevel(),
        owner and owner.GetFrameStrata and owner:GetFrameStrata() or "?",
        owner and owner.GetFrameLevel and owner:GetFrameLevel() or -1)
end

local function ShowSplitPrompt(stackCount, anchorFrame, anchorPoint, relativePoint, bag, slot)
    if type(_G.OpenStackSplitFrame) == "function" then
        _G.OpenStackSplitFrame(stackCount, anchorFrame, anchorPoint, relativePoint)
        FrontSplitBox()
        return true
    end
    if StackSplitFrame and type(StackSplitFrame.OpenStackSplitFrame) == "function" then
        StackSplitFrame:OpenStackSplitFrame(stackCount, anchorFrame, anchorPoint, relativePoint)
        FrontSplitBox()
        return true
    end
    SplitLog("no Blizzard split box, using the popup")
    -- Final fallback: StaticPopup with numeric input.
    StaticPopupDialogs["VOIDBAGS_SPLIT_STACK"] = StaticPopupDialogs["VOIDBAGS_SPLIT_STACK"] or {
        text = "Split how many of %d? (1-%d)",
        button1 = "Split",
        button2 = "Cancel",
        hasEditBox = true,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = STATICPOPUP_NUMDIALOGS,
        OnAccept = function(self, data)
            local eb = PopupEditBox(self)
            local n = tonumber((eb and eb:GetText()) or "")
            if n and data and data.bag and data.slot and n > 0 and n < (data.max or 0) then
                SplitStackTo(data.bag, data.slot, n)
            end
        end,
        EditBoxOnEnterPressed = function(self)
            local p = self:GetParent()
            local b = p and ((p.GetButton1 and p:GetButton1()) or p.Button1 or p.button1)
            if b then b:Click() end
        end,
        OnShow = function(self) local eb = PopupEditBox(self); if eb then eb:SetFocus() end end,
    }
    local data = { bag = bag, slot = slot, max = stackCount }
    local popup = StaticPopup_Show("VOIDBAGS_SPLIT_STACK", stackCount - 1, stackCount, data)
    if popup then popup.data = data end
    return popup ~= nil
end

-- Expose for Bank.lua (single source of truth for the prompt logic)
VB.ShowSplitPrompt = ShowSplitPrompt

local FONT = VB.FONT
local P = VB.palette
local REAGENT_BAG = Enum.BagIndex and Enum.BagIndex.ReagentBag or 5
local ALL_BAGS = { 0, 1, 2, 3, 4, REAGENT_BAG }

----------------------------------------------------------------------
-- Main bag frame
----------------------------------------------------------------------
local bagFrame
local bagButtons = {}      -- [bag][slot] = button
local sectionFrames = {}   -- [category] = frame
local sectionButtons = {}  -- [category] = { button, button, ... }
VB._sectionButtons = sectionButtons
local categoryCache = {}   -- [bag][slot] = { category, markers }
local bagBar
local searchBox
local goldText
local slotText
local charDropdown
local crossCharFrame
local isOpen = false
local refreshTimer
local layoutDirty = true
local pendingRefresh = false  -- hoisted: referenced by OpenBags/CloseBags + LayoutBags
local currencyText, currencyHover
local activeBagFilter = nil   -- bag-bar filter: bag ID, or nil = show all
local ApplySearch, ApplyBagFilter  -- defined below LayoutBags (which re-applies them)

----------------------------------------------------------------------
-- Currency strip (left of gold): Coffer Keys + Shards, this season's
-- upgrade crests, then anything marked "Show on Backpack".
-- Found by NAME once (no hardcoded id to go stale each season).
-- Crests: each season is a new family ("Dawncrest" S1, "Mistcrest" S2 --
-- lowercase "crest", one word). Old families are NOT flagged isTypeUnused,
-- so take the family with the highest currency id (= newest season).
-- Probed in game 2026-10-19: Mistcrest 3442-3445 carry the season cap;
-- 3439/3440 are same-named leftovers with no cap -> dedupe by name,
-- preferring the capped one.
----------------------------------------------------------------------
local PINNED_CURRENCY_NAMES = { "Restored Coffer Key", "Coffer Key Shards" }
local CREST_TIER_ORDER = { Adventurer = 1, Veteran = 2, Champion = 3, Hero = 4, Myth = 5 }
local pinnedCurrencyIDs
local crestIDs = {}

local function FindPinnedCurrencies()
    if pinnedCurrencyIDs then return pinnedCurrencyIDs end
    pinnedCurrencyIDs = {}
    if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return pinnedCurrencyIDs end
    local want, found = {}, {}
    for i, n in ipairs(PINNED_CURRENCY_NAMES) do want[n] = i end
    local crests, newestFamily, newestID = {}, nil, 0
    for id = 2800, 6000 do
        local ok, c = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
        if ok and c and c.name and c.name ~= "" then
            if want[c.name] and not found[want[c.name]] then
                found[want[c.name]] = id
            else
                local tier, family = c.name:match("^(%a+) (%a*[Cc]rest)$")
                if tier and CREST_TIER_ORDER[tier] and c.discovered then
                    crests[#crests + 1] = { id = id, name = c.name, tier = tier, family = family,
                                            capped = (c.maxQuantity or 0) > 0 }
                    if id > newestID then newestID, newestFamily = id, family end
                end
            end
        end
    end
    -- Newest family only, one currency per name (capped one wins, then higher id).
    local byName = {}
    for _, cr in ipairs(crests) do
        if cr.family == newestFamily then
            local cur = byName[cr.name]
            if not cur or (cr.capped and not cur.capped) or (cr.capped == cur.capped and cr.id > cur.id) then
                byName[cr.name] = cr
            end
        end
    end
    local picked = {}
    for _, cr in pairs(byName) do picked[#picked + 1] = cr end
    table.sort(picked, function(a, b) return CREST_TIER_ORDER[a.tier] < CREST_TIER_ORDER[b.tier] end)

    for i = 1, #PINNED_CURRENCY_NAMES do
        if found[i] then pinnedCurrencyIDs[#pinnedCurrencyIDs + 1] = found[i] end
    end
    for _, cr in ipairs(picked) do
        crestIDs[cr.id] = true
        pinnedCurrencyIDs[#pinnedCurrencyIDs + 1] = cr.id
    end
    return pinnedCurrencyIDs
end

-- Crests only count once discovered, so a crest first earned after the list was
-- built would stay missing until /reload. CURRENCY_DISPLAY_UPDATE for a crest
-- that isn't listed yet rebuilds the list on next use.
local function InvalidateCurrenciesFor(id)
    if not (pinnedCurrencyIDs and type(id) == "number" and not crestIDs[id]) then return end
    local ok, c = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
    local tier = ok and c and c.name and c.name:match("^(%a+) %a*[Cc]rest$")
    if tier and CREST_TIER_ORDER[tier] then
        pinnedCurrencyIDs = nil
        wipe(crestIDs)
    end
end

-- Returns a list of CurrencyInfo tables (+ .id) to show, pinned first.
local function GatherCurrencies()
    local list, seen = {}, {}
    local function add(id)
        if not id or seen[id] then return end
        local ok, c = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
        if ok and c and c.name then
            seen[id] = true
            c.id = id
            list[#list + 1] = c
        end
    end
    for _, id in ipairs(FindPinnedCurrencies()) do add(id) end
    if C_CurrencyInfo and C_CurrencyInfo.GetBackpackCurrencyInfo then
        for i = 1, 10 do
            local ok, b = pcall(C_CurrencyInfo.GetBackpackCurrencyInfo, i)
            if not ok or not b then break end
            add(b.currencyTypesID)
        end
    end
    return list
end

local function UpdateCurrencyText()
    if not currencyText then return end
    local parts = {}
    for _, c in ipairs(GatherCurrencies()) do
        -- Crests you hold none of stay off the bar (still listed in the tooltip).
        if not (crestIDs[c.id] and (c.quantity or 0) == 0) then
            local s = ("|T%d:12:12:0:0|t %d"):format(c.iconFileID or 134400, c.quantity or 0)
            if (c.maxWeeklyQuantity or 0) > 0 then
                s = s .. VB.C_DIM .. (" (%d/%d wk)"):format(c.quantityEarnedThisWeek or 0, c.maxWeeklyQuantity) .. "|r"
            end
            parts[#parts + 1] = s
        end
    end
    currencyText:SetText(table.concat(parts, "   "))
    if currencyHover then
        currencyHover:SetWidth(math.max(math.min(currencyText:GetStringWidth(), currencyText:GetWidth()), 1))
    end
end

----------------------------------------------------------------------
-- Create item button
----------------------------------------------------------------------
local btnCounter = 0
-- An auction house open (Blizzard's or VoidAH's): a plain right-click then hands the item to it instead of using it,
-- as Blizzard's own bags do (ContainerFrame.lua: AuctionHouseFrame:SetPostItem, then return). A CurseForge comment,
-- 2026-11-25: "not being able to right-click items into auction is frustrating"; reproduced on Forever the same night:
-- the right-click ATE the food.
VB.ahOpen = false
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("AUCTION_HOUSE_SHOW")
    ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
    ev:SetScript("OnEvent", function(_, e) VB.ahOpen = (e == "AUCTION_HOUSE_SHOW") end)
end
local function toAuction(loc)
    if VoidAH_SetSellItem and VoidAH_SetSellItem(loc) then return end   -- VoidAH runs the AH: its Sell tab
    local f = AuctionHouseFrame
    if f and f.SetPostItem and f:IsShown() then f:SetPostItem(loc) end    -- Blizzard's AH
end

-- Bind guard. While the game asks "bind it to you?" (equipping a bind-on-equip item), WoW holds the item ON THE
-- CURSOR (Blizzard's own CURSOR_CHANGED handler closes the question once the cursor is empty). A stray left-click
-- then either asks to destroy it (one "Yes" for a green) or swaps it into another bag slot. The user, 2026-11-28:
-- "if an accidental left click happens, someone could delete the item". So while that question is open:
--   * the game asking to destroy the cursor item -> it goes back to its slot instead (the delete question closes
--     itself once the cursor is empty: DELETE_ITEM's OnUpdate);
--   * a left-click on a bag slot -> the item goes back to its slot instead of swapping (CreateItemButton below).
-- Either way the equip is cancelled; right-click it again to equip.
local bindAsking = false
local bindGuard = CreateFrame("Frame")
for _, ev in ipairs({ "EQUIP_BIND_CONFIRM", "EQUIP_BIND_TRADEABLE_CONFIRM", "EQUIP_BIND_REFUNDABLE_CONFIRM",
                      "AUTOEQUIP_BIND_CONFIRM", "DELETE_ITEM_CONFIRM", "CURSOR_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }) do
    pcall(bindGuard.RegisterEvent, bindGuard, ev)   -- not every event exists on every client
end
local function putBack(why)
    local name = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
    local link = name and C_Item.GetItemLink and C_Item.GetItemLink(name)
    ClearCursor()   -- the item goes back to the slot it came from
    bindAsking = false
    print(VB.C_CYAN .. "[VoidBags]|r Put " .. (link or "it") .. " back in your bag (" .. why
        .. "). Right-click it again to equip it.")
end
bindGuard:SetScript("OnEvent", function(_, ev)
    if ev == "CURSOR_CHANGED" or ev == "PLAYER_EQUIPMENT_CHANGED" then
        if not CursorHasItem() then bindAsking = false end
    elseif ev == "DELETE_ITEM_CONFIRM" then
        if bindAsking and CursorHasItem() then putBack("you clicked off it while the game asked to bind it") end
    else
        bindAsking = true
    end
end)
function VB.BindAsking() return bindAsking and CursorHasItem() end
VB.BindPutBack = putBack

local function CreateItemButton(parent, bag, slot)
    btnCounter = btnCounter + 1
    local size = VB:GetConfig("iconSize")
    local name = "VoidBagsBtn" .. btnCounter
    local btn = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    btn:SetSize(size, size)

    -- Border (behind everything, extends 1px beyond button)
    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0, 0.78, 1, 0.5)

    -- Dark fill (covers interior, leaving 1px border visible)
    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.10, 0.92)
    btn.qualBorder = border

    -- Icon
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 1, -1)
    btn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Stack count
    btn.count = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.count, 11, "OUTLINE")
    btn.count:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.count:SetJustifyH("RIGHT")

    -- Item level
    btn.ilvlText = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.ilvlText, 10, "OUTLINE")
    -- Top-left (where it's always lived + most visible). The letter markers
    -- (L/C/T/$/A/P) moved to the top-RIGHT so a 3-digit ilvl no longer
    -- collides with them (the "L" used to sit on top of the ilvl).
    btn.ilvlText:SetPoint("TOPLEFT", 2, -2)
    btn.ilvlText:SetTextColor(P.text[1], P.text[2], P.text[3])

    -- Markers (L/C/T/$/A/P)
    btn.learnMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.learnMark, 12, "OUTLINE")
    btn.learnMark:SetPoint("TOPRIGHT", -2, -1)
    btn.learnMark:SetText("|cff00ff00L|r")
    btn.learnMark:Hide()

    btn.craftMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.craftMark, 12, "OUTLINE")
    btn.craftMark:SetPoint("TOPRIGHT", -2, -1)
    btn.craftMark:SetText("|cff00ff00C|r")
    btn.craftMark:Hide()

    btn.trashMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.trashMark, 12, "OUTLINE")
    btn.trashMark:SetPoint("TOPRIGHT", -2, -1)
    btn.trashMark:SetText("|cff00ff00T|r")
    btn.trashMark:Hide()

    btn.sellAHMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.sellAHMark, 12, "OUTLINE")
    btn.sellAHMark:SetPoint("TOPRIGHT", -2, -1)
    btn.sellAHMark:SetText("|cff00ff00$|r")
    btn.sellAHMark:Hide()

    btn.altMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.altMark, 12, "OUTLINE")
    btn.altMark:SetPoint("TOPRIGHT", -2, -1)
    btn.altMark:SetText("|cff00ff00A|r")
    btn.altMark:Hide()

    btn.protectedMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.protectedMark, 12, "OUTLINE")
    btn.protectedMark:SetPoint("TOPRIGHT", -2, -1)
    btn.protectedMark:SetText("|cff00ff00P|r")
    btn.protectedMark:Hide()

    -- Upgrade indicator: Blizzard's own bag upgrade-arrow atlas (the green arrow
    -- players already recognize) instead of a subtle "^" glyph. Bottom-left,
    -- clear of the ilvl (top-left), markers (top-right) and count (bottom-right).
    btn.upgradeMark = btn:CreateTexture(nil, "OVERLAY")
    btn.upgradeMark:SetSize(15, 15)
    btn.upgradeMark:SetPoint("BOTTOMLEFT", 1, 1)
    btn.upgradeMark:SetAtlas("bags-greenarrow")
    btn.upgradeMark:Hide()

    btn.ahMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.ahMark, 9, "OUTLINE")
    btn.ahMark:SetPoint("BOTTOMLEFT", 2, 2)
    btn.ahMark:SetTextColor(0, 1, 0)
    btn.ahMark:Hide()

    -- Leftover quest item (VoidQuest's verdict, when it's installed): red X = its quest
    -- is turned in, safe to destroy; yellow ? = no quest in your log needs it. Bottom-
    -- left: quest items never carry the upgrade arrow or an AH value. Marks only.
    btn.leftoverMark = btn:CreateTexture(nil, "OVERLAY", nil, 2)
    btn.leftoverMark:SetSize(14, 14)
    btn.leftoverMark:SetPoint("BOTTOMLEFT", 1, 1)
    btn.leftoverMark:Hide()

    -- Starts a quest you don't have yet: Blizzard's own "!" over the icon, the one players know from
    -- the default bags (the user, 2026-11-09: "when i get an item i can right click for a quest, it
    -- never shows the exclamation point").
    btn.questBang = btn:CreateTexture(nil, "OVERLAY", nil, 3)
    btn.questBang:SetTexture(TEXTURE_ITEM_QUEST_BANG or "Interface\\ContainerFrame\\UI-Icon-QuestBang")
    btn.questBang:SetAllPoints(btn.icon)
    btn.questBang:Hide()

    -- Cooldown
    btn.cooldown = CreateFrame("Cooldown", name .. "CD", btn, "CooldownFrameTemplate")
    btn.cooldown:SetAllPoints(btn.icon)
    btn.cooldown:SetDrawEdge(false)

    btn.bag = bag
    btn.slot = slot

    -- Required by StackSplitFrame
    btn.SplitStack = function(self, amount)
        SplitStackTo(self.bag, self.slot, amount)
    end

    -- Click semantics:
    --   Left-click             = pick up / place        (Lua)
    --   Right-click            = USE item               (SECURE macro — required
    --                                                    for equipment, can't be
    --                                                    done from Lua without
    --                                                    AddOnActionBlocked)
    --   Alt+Right-click        = toggle protection (P)  (Lua, secure cleared)
    --   Ctrl+Right-click       = split stack            (Lua, secure cleared)
    --   Shift+Right-click      = dress-up preview       (Lua, secure cleared)
    --   Ctrl+Left-click        = item compare           (Lua via HandleModifiedItemClick)
    --   Drag                   = pick up                (Lua)
    -- We use BOTH approaches because: plain right-click needs the secure
    -- /use macro (equipment is protected), but the modified-right variants
    -- need Lua handling. We clear shift-type2/ctrl-type2 so the secure macro
    -- doesn't fire on those modifiers; HookScript handles them instead.
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetAttribute("type2", "macro")
    btn:SetAttribute("macrotext2", "/use " .. bag .. " " .. slot)
    -- Act on mouse RELEASE regardless of the "cast on key down" setting. Addon secure
    -- buttons follow ActionButtonUseKeyDown; when it is on (WoW Forever default) the
    -- action only fires on press, and these buttons only register RightButtonUp, so
    -- right-click silently did nothing.
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("shift-type2", "")   -- shift+right handled in Lua (dressup)
    btn:SetAttribute("ctrl-type2", "")    -- ctrl+right handled in Lua (split)
    btn:SetAttribute("alt-type2", "")

    -- Left-click while a spell waits for an item target: put the spell on this item, like
    -- Blizzard's bags (SpellCanTargetItem -> use). WoW Forever's Waylaid Crate works this
    -- way (right-click the crate, then left-click the goods to pack them; the user,
    -- 2026-11-08: "our bags dont allow that"), and so do enchants, Disenchant, lockpicking.
    -- Targeting an item is protected, so it goes through the secure /use for this one
    -- click (set in PreClick, out of combat only); the Lua handler below then stays out.
    btn:SetScript("PreClick", function(self, button)
        self._targetUse = nil
        -- Was an item on the cursor BEFORE this click? The secure /use of a bind-on-equip item puts it on the
        -- cursor while the game asks "bind it to you?"; the drop-it-here below then put it back, which closed the
        -- question and cancelled the equip (CurseForge report 2026-11-28; VoidDev BindProbe: PickupContainerItem ->
        -- CURSOR_CHANGED -> StaticPopup_Hide("EQUIP_BIND") -> CancelPendingEquip).
        self._cursorHad = CursorHasItem()
        -- At the auction house a plain right-click puts the item up for sale (never uses it): the secure /use is off
        -- for this one click, OnClick hands it over, PostClick turns /use back on. In combat the attribute can't
        -- change, but no AH is usable in combat either.
        if button == "RightButton" and not IsModifiedClick() and not InCombatLockdown() and VB.ahOpen then
            local loc = ItemLocation:CreateFromBagAndSlot(self.bag, self.slot)
            if loc and C_Item.DoesItemExist(loc) then
                self:SetAttribute("type2", nil)
                self._ahPost = loc
            end
            return
        end
        -- At the bank a plain right-click puts the item in the open bank tab (bank or warband), never equips it:
        -- the secure /use is off for this one click, OnClick deposits, PostClick turns /use back on.
        if button == "RightButton" and not IsModifiedClick() and not InCombatLockdown() and VB.BankDepositType then
            local bankType = VB.BankDepositType()
            if bankType then
                self:SetAttribute("type2", nil)
                self._bankDeposit = bankType
                return
            end
        end
        -- A plain right-click at a vendor SELLS the item. Kept items (a tool / class item you need, see
        -- ForeverTools.lua, or one you protected) don't go: the secure /use is switched off for this one
        -- click. The user, 2026-11-10, lost the fishing pole and nearly the Mining Pick that way.
        if button == "RightButton" and not IsModifiedClick() and not InCombatLockdown()
            and MerchantFrame and MerchantFrame:IsShown() then
            local info = C_Container.GetContainerItemInfo(self.bag, self.slot)
            local id = info and info.itemID
            if id and not VoidLib.Secrets.IsSecret(id) then
                -- a Swap Gear / set item: only the copies its tab keeps; an extra copy sells (2026-12-08). Worked
                -- out NOW from the bags (Codex: the last layout's answer goes stale when the kept copy is equipped or
                -- moved before the next redraw). Any doubt = kept.
                local extra = false
                if VB.HomeCopies and ((VB.InGearSet and VB.InGearSet(id)) or VB.IsSwap(id)) then
                    local ok, home = pcall(VB.HomeCopies)
                    extra = ok and type(home) == "table" and not home[self.bag .. ":" .. self.slot] or false
                end
                local why = (VB.ToolKept and VB.ToolKept(self.bag, self.slot))
                    or (VoidBagsDB and VoidBagsDB.protected and VoidBagsDB.protected[id] and "protected")
                    or (not extra and VB.InGearSet and VB.InGearSet(id) and "set")   -- a set before Swap Gear (Categories.lua)
                    or (not extra and VB.IsSwap(id) and "swap")
                if why then
                    self:SetAttribute("type2", nil)
                    self._keptBlock = why
                end
            end
            return
        end
        -- (Shift / Ctrl clicks stay links and previews, as in Blizzard's bags)
        if button ~= "LeftButton" or InCombatLockdown() or IsModifiedClick() or VB.swapPick then return end
        if (SpellCanTargetItem and SpellCanTargetItem()) or (SpellCanTargetItemID and SpellCanTargetItemID()) then
            self:SetAttribute("type1", "macro")
            self:SetAttribute("macrotext1", "/use " .. self.bag .. " " .. self.slot)
            self._targetUse = true
        end
    end)
    btn:SetScript("PostClick", function(self)
        if self._ahPost then
            self._ahPost = nil
            if not InCombatLockdown() then self:SetAttribute("type2", "macro") end
        end
        if self._bankDeposit then
            self._bankDeposit = nil
            if not InCombatLockdown() then self:SetAttribute("type2", "macro") end
        end
        if self._targetUse and not InCombatLockdown() then
            self:SetAttribute("type1", nil)
            self:SetAttribute("macrotext1", nil)
        end
        if self._keptBlock then
            local why = self._keptBlock
            self._keptBlock = nil
            if not InCombatLockdown() then self:SetAttribute("type2", "macro") end
            local link = C_Container.GetContainerItemLink(self.bag, self.slot)
            print(VB.C_CYAN .. "[VoidBags]|r Kept " .. (link or "it") .. ": "
                .. (why == "protected" and "you protected it" or why == "swap" and "it's in your Swap Gear"
                    or why == "set" and ("it's in your " .. (VB.InGearSet(C_Container.GetContainerItemID(self.bag, self.slot)) or "") .. " gear set")
                    or ("you need it (" .. why .. ")"))
                .. ". To sell it anyway, drag it onto the vendor window.")
        end
    end)

    btn:HookScript("OnClick", function(self, button)
        if self._targetUse then return end   -- the secure /use put the waiting spell on it
        -- at the auction house: a right-clicked item goes up for sale (PreClick switched /use off)
        if self._ahPost and button == "RightButton" then
            -- called directly, not in a pcall: a pcall strips the hardware event, and the Sell tab's price search
            -- needs this click to count as yours (CLAUDE.md, AH taint findings)
            toAuction(self._ahPost)
            return
        end
        -- at the bank: into the open bank tab (PreClick switched /use off)
        -- a click while the game asks to bind the item on the cursor: put it back, never swap it into this slot
        if VB.BindAsking() and not (button == "RightButton" and not self._cursorHad) then
            VB.BindPutBack("you clicked a bag slot while the game asked to bind it")
            return
        end
        -- (holding an item: no /use ran, so it falls through to "drop it here" below)
        if self._bankDeposit and button == "RightButton" and not CursorHasItem() then
            local bankType = self._bankDeposit
            local loc = ItemLocation:CreateFromBagAndSlot(self.bag, self.slot)
            if not (loc and C_Item.DoesItemExist(loc)) then return end
            -- the warband bank ends a refund: Blizzard asks first; we don't move it (drag it in to confirm there)
            if VB.IsWarbandBankType(bankType) and C_Item.CanBeRefunded and C_Item.CanBeRefunded(loc) then
                print(VB.C_CYAN .. "[VoidBags]|r Not moved: putting it in the warband bank ends its refund."
                    .. " Drag it in if you're sure.")
                return
            end
            C_Container.UseContainerItem(self.bag, self.slot, nil, bankType)
            return
        end
        -- Cursor has item → place it down here regardless of button. A plain right-click on an empty cursor is the
        -- secure /use: an item on the cursor now is the one it is equipping (bind question open), so leave it.
        if CursorHasItem() and (self._cursorHad or button ~= "RightButton") then
            C_Container.PickupContainerItem(self.bag, self.slot)
            return
        end

        local info = C_Container.GetContainerItemInfo(self.bag, self.slot)
        if not info then return end  -- empty slot

        -- Choosing Swap Gear (the Swap button): a left-click puts the item in or takes it out
        if VB.swapPick and button == "LeftButton" and not IsModifiedClick() then
            VB:ToggleSwap(info.itemID)
            return
        end

        if button == "RightButton" then
            -- Alt+Right = toggle protection (P). alt-type2 is cleared above, so
            -- the secure /use macro doesn't also fire.
            if IsAltKeyDown() then
                VB:ToggleProtect(info.itemID)
                return
            end
            -- Shift+Right = dress-up preview
            if IsShiftKeyDown() then
                local link = C_Container.GetContainerItemLink(self.bag, self.slot)
                if link then DressUpItemLink(link) end
                return
            end
            -- Ctrl+Right = split stack (Blizzard default SPLITSTACK bind)
            if IsControlKeyDown() then
                SplitLog("ctrl+right on %d/%d, stack %s", self.bag, self.slot, tostring(info.stackCount))
            end
            if IsControlKeyDown() and (info.stackCount or 0) > 1 then
                if ShowSplitPrompt(info.stackCount, self, "BOTTOMLEFT", "TOPLEFT",
                                    self.bag, self.slot) then
                    return
                end
            end
            -- Plain right-click: secure /use macro handles it (required for
            -- equipment items — Lua C_Container.UseContainerItem triggers
            -- AddOnActionBlocked for protected actions). Just return.
            return
        end

        -- Left button below — Ctrl/Shift modifiers handled by HandleModifiedItemClick
        -- (dress-up preview, chat-link, item compare, etc).
        if IsModifiedClick() then
            local link = C_Container.GetContainerItemLink(self.bag, self.slot)
            if link and HandleModifiedItemClick(link) then return end
        end

        C_Container.PickupContainerItem(self.bag, self.slot)
    end)
    btn:SetScript("OnDragStart", function(self)
        -- Shift+drag moves the window, never picks the item up (in combat it does nothing: Sol 12-08)
        if IsShiftKeyDown() then VB.ShiftMoveStart(bagFrame, "position") return end
        if VB.swapPick then return end   -- choosing Swap Gear: clicks only, nothing picked up
        C_Container.PickupContainerItem(self.bag, self.slot)
    end)
    btn:SetScript("OnDragStop", VB.ShiftMoveStop)
    btn:SetScript("OnReceiveDrag", function(self)
        -- the end of a window move, or a drag that carried nothing (a Shift+drag in combat, Sol 12-08): no drop
        if VB.ShiftMoveBusy() or not GetCursorInfo() then return end
        if VB.BindAsking() then VB.BindPutBack("the game was asking to bind it") return end
        C_Container.PickupContainerItem(self.bag, self.slot)
    end)

    -- Tooltip
    btn:SetScript("OnEnter", function(self)
        -- beside the bag window, comparisons stacked under it (VoidTip.lua: at the screen's edge they piled up)
        VoidTip.Place(self)
        GameTooltip:SetBagItem(self.bag, self.slot)
        if VB.swapPick then
            GameTooltip:AddLine(self.catKey == "Swap" and "Click: take it out of Swap Gear" or "Click: put it in Swap Gear",
                0.40, 0.90, 0.75)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return btn
end

-- Upgrade arrow fallback
UPGRADE_ATLAS_FALLBACK = "^"

----------------------------------------------------------------------
-- Update a single button
----------------------------------------------------------------------
-- The quest "!" (see CreateItemButton): the item names a quest, and that quest isn't in your log.
local function UpdateQuestBang(btn, bag, slot)
    local f = C_Container and C_Container.GetContainerItemQuestInfo
    local ok, q = false, nil
    if f then ok, q = pcall(f, bag, slot) end
    local starts = ok and type(q) == "table" and q.questID and not q.isActive
    btn.questBang:SetShown(starts and true or false)
end

local function UpdateButton(btn, bag, slot, markers)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    btn.questBang:Hide()
    if not info then
        btn.icon:SetTexture(nil)
        btn.count:SetText("")
        btn.ilvlText:SetText("")
        btn.learnMark:Hide()
        btn.craftMark:Hide()
        btn.trashMark:Hide()
        btn.sellAHMark:Hide()
        btn.altMark:Hide()
        btn.protectedMark:Hide()
        btn.upgradeMark:Hide()
        btn.ahMark:Hide()
        btn.leftoverMark:Hide()
        btn.qualBorder:Hide()
        btn.qualBorder:SetColorTexture(0, 0.78, 1, 0.3)
        btn.hasItem = false
        return
    end

    btn.hasItem = true
    btn.icon:SetTexture(info.iconFileID)
    btn.icon:SetDesaturated(info.isLocked)
    UpdateQuestBang(btn, bag, slot)

    -- Stack count
    if info.stackCount and info.stackCount > 1 then
        btn.count:SetText(info.stackCount)
    else
        btn.count:SetText("")
    end

    -- Quality border
    local quality = info.quality or 0
    local qc = VB.QUALITY_COLORS[quality]
    if qc and quality > 1 then
        btn.qualBorder:SetColorTexture(qc[1], qc[2], qc[3], 0.8)
    else
        btn.qualBorder:SetColorTexture(0.15, 0.15, 0.15, 1)
    end

    -- Cooldown
    local start, duration, enable = C_Container.GetContainerItemCooldown(bag, slot)
    if start and duration and duration > 0 and enable == 1 then
        btn.cooldown:SetCooldown(start, duration)
        btn.cooldown:Show()
    else
        btn.cooldown:Hide()
    end

    -- Markers
    markers = markers or {}

    -- Item level
    if markers.ilvl and VB:GetConfig("showItemLevel") then
        btn.ilvlText:SetText(markers.ilvl)
        local qcI = VB.QUALITY_COLORS[quality] or VB.palette.text
        btn.ilvlText:SetTextColor(qcI[1], qcI[2], qcI[3])
        btn.ilvlText:Show()
    else
        btn.ilvlText:SetText("")
    end

    if VB:GetConfig("showMarkers") then
        -- Top marker priority: P > L > C > A > $ > T
        btn.learnMark:Hide()
        btn.craftMark:Hide()
        btn.trashMark:Hide()
        btn.sellAHMark:Hide()
        btn.altMark:Hide()
        btn.protectedMark:Hide()

        if markers.protected then
            btn.protectedMark:Show()
        elseif markers.learnable then
            btn.learnMark:Show()
        elseif markers.craftable then
            btn.craftMark:Show()
        elseif markers.altNeeds then
            btn.altMark:Show()
        elseif markers.sellAH then
            btn.sellAHMark:Show()
        elseif markers.trash then
            btn.trashMark:Show()
        end

        -- Upgrade
        if markers.upgrade then
            btn.upgradeMark:Show()
        else
            btn.upgradeMark:Hide()
        end
    else
        btn.learnMark:Hide()
        btn.craftMark:Hide()
        btn.trashMark:Hide()
        btn.sellAHMark:Hide()
        btn.altMark:Hide()
        btn.protectedMark:Hide()
        btn.upgradeMark:Hide()
    end

    -- AH value
    if VB:GetConfig("showAHValue") and markers.ahValue then
        btn.ahMark:SetText(VB:FormatMoney(markers.ahValue))
        btn.ahMark:Show()
    else
        btn.ahMark:Hide()
    end

    -- Leftover quest item (VoidQuest decides; the reason is in the item's tooltip)
    local verdict
    if VB:GetConfig("showMarkers") and _G.VoidQuest_LeftoverVerdict then
        local ok, v = pcall(_G.VoidQuest_LeftoverVerdict, info.itemID)
        if ok then verdict = v end
    end
    if verdict == "done" then
        btn.leftoverMark:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
        btn.leftoverMark:Show()
    elseif verdict == "unneeded" then
        btn.leftoverMark:SetTexture("Interface\\RaidFrame\\ReadyCheck-Waiting")
        btn.leftoverMark:Show()
    else
        btn.leftoverMark:Hide()
    end
end

----------------------------------------------------------------------
-- Categorize all bag items
----------------------------------------------------------------------
-- Returns the items by category, plus the reagent bag's items on their own: they get the bottom section
-- (the user, 2026-12-06: "bottom section needs to be regent bag only stuff").
-- The bag copies that belong in Swap Gear / a gear set: as many as they use (VB.GearSetCopies; Swap Gear keeps one),
-- less the ones you're wearing. Which copies: the set's own (same item, enchant and random suffix, a worn one using
-- up its match), then any enchanted copy, then bag order. Any other copy is an ordinary item in the Bags view, so a
-- second drop of something you keep can be sold (the user, 2026-12-08; Codex: never expose the enchanted one).
-- -> { ["bag:slot"] = true }
local function copyKey(link)   -- "itemID:enchant:suffix" (an item link's 1st, 2nd and 7th fields)
    local s = type(link) == "string" and not VoidLib.Secrets.IsSecret(link) and link:match("item:([%-%d:]+)")
    if not s then return nil end
    local f = {}
    for v in (s .. ":"):gmatch("([^:]*):") do f[#f + 1] = v end
    return (f[1] or "") .. ":" .. (f[2] or "") .. ":" .. (f[7] or "")
end
local function enchanted(link)
    local e = type(link) == "string" and not VoidLib.Secrets.IsSecret(link) and link:match("item:%-?%d+:(%d*)")
    return e ~= nil and e ~= false and e ~= "" and e ~= "0"
end
local function HomeCopies()
    local byID = {}
    for _, bag in ipairs(ALL_BAGS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not VoidLib.Secrets.IsSecret(id) and ((VB.InGearSet and VB.InGearSet(id)) or VB.IsSwap(id)) then
                byID[id] = byID[id] or {}
                local list = byID[id]
                list[#list + 1] = { key = bag .. ":" .. slot, link = C_Container.GetContainerItemLink(bag, slot) }
            end
        end
    end
    local home = {}
    for id, list in pairs(byID) do
        local most, perSet = 0, {}
        if VB.InGearSet and VB.InGearSet(id) and VB.GearSetCopies then most, perSet = VB.GearSetCopies(id) end
        -- want: copyKey -> copies of that version, counted inside each set, the most over the sets (the same copy
        -- saved by two sets can differ in the link's level field; two versions in two sets = both kept)
        local want = {}
        for _, links in ipairs(perSet) do
            local here = {}
            for _, link in ipairs(links) do
                local k = copyKey(link)
                if k then here[k] = (here[k] or 0) + 1 end
            end
            for k, c in pairs(here) do if c > (want[k] or 0) then want[k] = c end end
        end
        local versions, saved = 0, {}
        for k, c in pairs(want) do versions = versions + c; saved[k] = true end
        -- "any copy": what a set uses beyond its listed versions, or Swap Gear's one
        local generic = math.max(0, most - versions)
        if VB.IsSwap(id) and versions + generic < 1 then generic = 1 end
        -- a worn copy uses up its own version's match, else only the "any copy" share (Codex: wearing another
        -- version must not cost the set's enchanted copy in the bags its place)
        for inv = 1, 19 do
            local worn = GetInventoryItemID("player", inv)
            if worn and not VoidLib.Secrets.IsSecret(worn) and worn == id then
                local k = copyKey(GetInventoryItemLink("player", inv))
                if k and (want[k] or 0) > 0 then want[k] = want[k] - 1
                elseif generic > 0 then generic = generic - 1 end
            end
        end
        -- the sets' own versions from the bags
        for _, c in ipairs(list) do
            local k = copyKey(c.link)
            if k and (want[k] or 0) > 0 then home[c.key] = true; want[k] = want[k] - 1 end
        end
        -- what's left (a version not found as such, enchanted since say, plus the "any copy" share): enchanted
        -- copies first, then bag order. Unsure = kept (hidden in its tab), never shown as sellable.
        local left = generic
        for _, c in pairs(want) do left = left + c end
        for pass = 1, 2 do
            for _, c in ipairs(list) do
                if left > 0 and not home[c.key] and (pass == 2 or enchanted(c.link)) then
                    home[c.key] = true
                    left = left - 1
                end
            end
        end
        -- a copy enchanted in a way no set saved is one enchanted after the set was saved: never shown as sellable
        -- (Codex 12-11: save a set, enchant its piece, loot a plain copy: the plain one matched the saved link and the
        -- enchanted one was left over). It takes the place of a plain kept copy, which becomes the extra one; with no
        -- plain one to swap, it is kept as well. A spare enchanted like a saved version stays the sellable spare.
        for _, c in ipairs(list) do
            local k = copyKey(c.link)
            if not home[c.key] and not k then
                home[c.key] = true   -- no readable link (not loaded yet): unsure = kept (Codex 12-11)
            elseif not home[c.key] and enchanted(c.link) and not saved[k] then
                home[c.key] = true
                for _, p in ipairs(list) do
                    if home[p.key] and not enchanted(p.link) then home[p.key] = nil; break end
                end
            end
        end
    end
    return home
end
VB.HomeCopies = HomeCopies   -- (the vendor right-click asks it at the click, see PreClick)

local function CategorizeAllItems()
    wipe(categoryCache)
    local sorted, reagents = {}, {}
    for cat in pairs(VB.CATEGORIES) do
        sorted[cat] = {}
    end
    local home = HomeCopies()

    for _, bag in ipairs(ALL_BAGS) do
        categoryCache[bag] = categoryCache[bag] or {}
        local numSlots = C_Container.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                local category, markers = VB:CategorizeItem(bag, slot, home)
                category = category or "Misc"
                categoryCache[bag][slot] = { category = category, markers = markers or {}, itemID = info.itemID }
                local list = bag == REAGENT_BAG and reagents or sorted[category]
                list[#list + 1] = { bag = bag, slot = slot, markers = markers or {} }
            end
        end
    end

    return sorted, reagents
end

-- A plain section header (Empty, Reagent Bag): label + count + line, no right-click menu
local function PlainHeader(parent, text, color)
    local sf = CreateFrame("Frame", nil, parent)
    sf:SetHeight(20)
    local label = sf:CreateFontString(nil, "OVERLAY")
    VB:SetFont(label, 11, "OUTLINE")
    label:SetPoint("LEFT", 4, 0)
    label:SetTextColor(color[1], color[2], color[3])
    label:SetText(text)
    sf.label = label
    local countText = sf:CreateFontString(nil, "OVERLAY")
    VB:SetFont(countText, 9, "")
    countText:SetPoint("RIGHT", -4, 0)
    countText:SetTextColor(P.textDim[1], P.textDim[2], P.textDim[3])
    sf.countText = countText
    local line = sf:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", 0, 0)
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(color[1], color[2], color[3], 0.3)
    return sf
end

----------------------------------------------------------------------
-- Create section header
----------------------------------------------------------------------
local function CreateSectionFrame(parent, catKey)
    local catInfo = VB.CATEGORIES[catKey]
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetHeight(20)

    local label = f:CreateFontString(nil, "OVERLAY")
    VB:SetFont(label, 11, "OUTLINE")
    label:SetPoint("LEFT", 4, 0)
    label:SetTextColor(catInfo.color[1], catInfo.color[2], catInfo.color[3])
    label:SetText(catInfo.label)
    f.label = label

    local countText = f:CreateFontString(nil, "OVERLAY")
    VB:SetFont(countText, 9, "")
    countText:SetPoint("RIGHT", -4, 0)
    countText:SetTextColor(P.textDim[1], P.textDim[2], P.textDim[3])
    f.countText = countText

    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", 0, 0)
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(catInfo.color[1], catInfo.color[2], catInfo.color[3], 0.3)

    f.catKey = catKey
    -- Right-click a header: move the section (2026-11-25, a CurseForge comment: "not being able to ... organize how I
    -- want"). The order was already saved (config.sortOrder) but had no controls.
    f:EnableMouse(true)
    f:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then VB:SectionMenu(self, catKey) return end
    end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(catInfo.label, catInfo.color[1], catInfo.color[2], catInfo.color[3])
        if catKey == "Swap" then
            GameTooltip:AddLine("Items you picked with the Swap button. They have their own Swap Gear tab on the right.", 0.85, 0.85, 0.85, true)
        end
        if catKey == "GearSets" then
            GameTooltip:AddLine("Pieces of your gear sets. Each set has its own tab on the right of the bags.", 0.85, 0.85, 0.85, true)
        end
        GameTooltip:AddLine("Right-click: move this section up or down.", 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

-- Move a section in your saved order. Up / down jump over sections that are empty right now (they aren't drawn), so
-- each click visibly moves it.
function VB:MoveSection(catKey, how)
    local order = VoidBagsDB and VoidBagsDB.config and VoidBagsDB.config.sortOrder
    if type(order) ~= "table" then return end
    if how == "reset" then
        local fresh = {}
        for _, c in ipairs(VB.defaults.sortOrder) do fresh[#fresh + 1] = c end
        for _, c in ipairs(order) do
            local known = false
            for _, d in ipairs(fresh) do if d == c then known = true end end
            if not known then fresh[#fresh + 1] = c end
        end
        VoidBagsDB.config.sortOrder = fresh
    else
        local i
        for k, c in ipairs(order) do if c == catKey then i = k end end
        if not i then return end
        local function shown(c) local sf = sectionFrames[c]; return sf and sf:IsShown() end
        table.remove(order, i)
        if how == "top" then
            table.insert(order, 1, catKey)
        elseif how == "up" then
            local j = i - 1
            while j > 1 and not shown(order[j]) do j = j - 1 end
            table.insert(order, math.max(1, j), catKey)
        elseif how == "down" then
            local j = i
            while j < #order and not shown(order[j]) do j = j + 1 end
            table.insert(order, math.min(#order + 1, j + 1), catKey)
        end
    end
    layoutDirty = true
    VB._LayoutBags()
end

function VB:SectionMenu(owner, catKey)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end   -- the header's hover tip sat over the menu (retail 11-25)
    local label = VB.CATEGORIES[catKey] and VB.CATEGORIES[catKey].label or catKey
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(label)
        root:CreateButton("Move up", function() VB:MoveSection(catKey, "up") end)
        root:CreateButton("Move down", function() VB:MoveSection(catKey, "down") end)
        root:CreateButton("Move to top", function() VB:MoveSection(catKey, "top") end)
        root:CreateButton("All sections: default order", function() VB:MoveSection(catKey, "reset") end)
    end)
end

----------------------------------------------------------------------
-- Build / rebuild the bag layout — Option A: categorized + empty slots
----------------------------------------------------------------------
local function ClearButton(btn)
    btn.icon:SetTexture(nil)
    btn.count:SetText("")
    btn.ilvlText:SetText("")
    btn.learnMark:Hide()
    btn.craftMark:Hide()
    btn.trashMark:Hide()
    btn.sellAHMark:Hide()
    btn.altMark:Hide()
    btn.protectedMark:Hide()
    btn.upgradeMark:Hide()
    btn.ahMark:Hide()
    btn.leftoverMark:Hide()
    btn.questBang:Hide()
    btn.qualBorder:SetColorTexture(0, 0.78, 1, 0.3)
    btn.hasItem = false
end

local function LayoutBags()
    dbg("LayoutBags ENTER dirty=%s", tostring(layoutDirty))
    if not bagFrame then return end
    -- Item buttons are secure: Hide/SetPoint/SetSize on them is blocked in
    -- combat (e.g. the Sort timer firing just after a pull). Defer to the
    -- PLAYER_REGEN_ENABLED handlers, which re-run the layout.
    if InCombatLockdown() then pendingRefresh = true; return end

    local columns = VB:GetConfig("columns")
    local iconSize = VB:GetConfig("iconSize")
    local spacing = VB:GetConfig("spacing")
    local sectionSpacing = VB:GetConfig("sectionSpacing")
    local contentParent = bagFrame.content

    -- Hide all existing buttons and sections
    for _, btns in pairs(sectionButtons) do
        for _, btn in ipairs(btns) do btn:Hide() end
    end
    for _, sf in pairs(sectionFrames) do sf:Hide() end

    -- Categorize all items
    local sorted, reagentItems = CategorizeAllItems()

    -- Collect empty slots (the reagent bag's go in its own section at the bottom)
    local emptySlots, reagentEmpty = {}, {}
    for _, bag in ipairs(ALL_BAGS) do
        local numSlots = C_Container.GetContainerNumSlots(bag)
        local into = bag == REAGENT_BAG and reagentEmpty or emptySlots
        for slot = 1, numSlots do
            if not C_Container.GetContainerItemInfo(bag, slot) then
                into[#into + 1] = { bag = bag, slot = slot }
            end
        end
    end

    local yOffset = 0
    local totalWidth = columns * (iconSize + spacing) - spacing
    local sortOrder = VB:GetConfig("sortOrder")

    -- Swap Gear and gear set pieces have their own tabs on the right (the user, 2026-12-07: "instead of the swap gear
    -- and gear set lines in the default bag, lets make those tabs on the right so all we are doing is moving the
    -- placement of the stuff"). The Bags view leaves them out; a search still finds them, and choosing Swap Gear
    -- (the Swap button) shows its section so you can click items out. The Swap Gear tab shows only Swap Gear.
    local searching = searchBox and searchBox:GetText() ~= ""
    local swapView = VB.bagView == "swap"

    -- Render each category with header
    for _, catKey in ipairs(sortOrder) do
        local items = sorted[catKey]
        local picking = catKey == "Swap" and VB.swapPick   -- choosing Swap Gear: the bar shows even when empty
        local skip
        if swapView then
            skip = catKey ~= "Swap"
            if not skip then items = items or {} end
        else
            skip = (catKey == "Swap" and not (picking or searching)) or (catKey == "GearSets" and not searching)
        end
        if not skip and items and (#items > 0 or picking or swapView) then
            -- Section header
            if not sectionFrames[catKey] then
                sectionFrames[catKey] = CreateSectionFrame(contentParent, catKey)
            end
            local sf = sectionFrames[catKey]
            sf:SetWidth(totalWidth)
            sf:ClearAllPoints()
            sf:SetPoint("TOPLEFT", contentParent, "TOPLEFT", 0, -yOffset)
            sf.countText:SetText(#items)
            -- (Swap Gear and Gear Sets used to fold into a line here; they're tabs now, so nothing folds)
            local folded = false
            if catKey == "Swap" then
                sf.label:SetText(picking and "Swap Gear  |cffdddddd- click items to put them in or take them out, then Done|r"
                    or (#items == 0 and "Swap Gear  |cff999999- empty: click Swap at the top, then the items you want|r")
                    or "Swap Gear")
            elseif catKey == "GearSets" then
                sf.label:SetText("Gear Sets  |cff999999(each set has its tab on the right)|r")
            end
            sf:SetAlpha(1)
            sf:Show()
            yOffset = yOffset + 22

            if not sectionButtons[catKey] then
                sectionButtons[catKey] = {}
            end
            local btns = sectionButtons[catKey]

            local shown = folded and {} or items
            for i, itemData in ipairs(shown) do
                if not btns[i] then
                    btns[i] = CreateItemButton(contentParent, 0, 0)
                end
                local btn = btns[i]
                btn.bag = itemData.bag
                btn.slot = itemData.slot
                btn.catKey = catKey   -- the tooltip says what a click does while choosing Swap Gear
                -- Update secure right-click macro to point at the new slot.
                -- SetAttribute is forbidden in combat for secure templates.
                if not InCombatLockdown() then
                    btn:SetAttribute("macrotext2", "/use " .. itemData.bag .. " " .. itemData.slot)
                end

                local col = (i - 1) % columns
                local row = math.floor((i - 1) / columns)
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", contentParent, "TOPLEFT", col * (iconSize + spacing), -(yOffset + row * (iconSize + spacing)))
                btn:SetSize(iconSize, iconSize)

                btn:SetAlpha(1)  -- reused buttons keep the last search/filter dim; reapplied below
                UpdateButton(btn, itemData.bag, itemData.slot, itemData.markers)
                btn:Show()
            end

            for i = #shown + 1, #btns do
                btns[i]:Hide()
            end

            local rows = math.ceil(#shown / columns)
            yOffset = yOffset + rows * (iconSize + spacing) + sectionSpacing
        end
    end

    -- Empty slots section at bottom (not on the Swap Gear tab)
    if not swapView and #emptySlots > 0 then
        local catKey = "Empty"
        if not sectionFrames[catKey] then
            sectionFrames[catKey] = PlainHeader(contentParent, "Empty", P.textDark)
        end
        local sf = sectionFrames[catKey]
        sf:SetWidth(totalWidth)
        sf:ClearAllPoints()
        sf:SetPoint("TOPLEFT", contentParent, "TOPLEFT", 0, -yOffset)
        sf.countText:SetText(#emptySlots .. " free")
        sf:SetAlpha(1)
        sf:Show()
        yOffset = yOffset + 22

        if not sectionButtons[catKey] then
            sectionButtons[catKey] = {}
        end
        local btns = sectionButtons[catKey]

        for i, slotData in ipairs(emptySlots) do
            if not btns[i] then
                btns[i] = CreateItemButton(contentParent, 0, 0)
            end
            local btn = btns[i]
            btn.bag = slotData.bag
            btn.slot = slotData.slot
            -- Empty slot keeps a /use for its own slot (a no-op while empty): an item
            -- looted into it in combat is drawn by RefreshButtonsInPlace, and the
            -- attribute can't be set until combat ends, so it must already be right.
            if not InCombatLockdown() then
                btn:SetAttribute("macrotext2", "/use " .. slotData.bag .. " " .. slotData.slot)
            end

            local col = (i - 1) % columns
            local row = math.floor((i - 1) / columns)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", contentParent, "TOPLEFT", col * (iconSize + spacing), -(yOffset + row * (iconSize + spacing)))
            btn:SetSize(iconSize, iconSize)

            ClearButton(btn)
            btn:SetAlpha(1)
            btn.icon:SetDesaturated(false)
            btn:Show()
        end

        for i = #emptySlots + 1, #btns do
            btns[i]:Hide()
        end

        local rows = math.ceil(#emptySlots / columns)
        yOffset = yOffset + rows * (iconSize + spacing) + sectionSpacing
    end

    -- Reagent bag at the very bottom: only what's in it, then its free slots (2026-12-06)
    local reagentSlots = #reagentItems + #reagentEmpty
    if not swapView and reagentSlots > 0 then
        local catKey = "ReagentBag"
        if not sectionFrames[catKey] then
            sectionFrames[catKey] = PlainHeader(contentParent, "Reagent Bag", { 0.45, 0.85, 0.55 })
        end
        local sf = sectionFrames[catKey]
        sf:SetWidth(totalWidth)
        sf:ClearAllPoints()
        sf:SetPoint("TOPLEFT", contentParent, "TOPLEFT", 0, -yOffset)
        sf.countText:SetText(#reagentItems .. "/" .. reagentSlots .. "  (" .. #reagentEmpty .. " free)")
        sf:SetAlpha(1)
        sf:Show()
        yOffset = yOffset + 22

        sectionButtons[catKey] = sectionButtons[catKey] or {}
        local btns = sectionButtons[catKey]
        local n = 0
        -- the next button of the section, in place for (bag, slot)
        local function nextButton(d, key)
            n = n + 1
            btns[n] = btns[n] or CreateItemButton(contentParent, 0, 0)
            local btn = btns[n]
            btn.bag, btn.slot, btn.catKey = d.bag, d.slot, key
            if not InCombatLockdown() then btn:SetAttribute("macrotext2", "/use " .. d.bag .. " " .. d.slot) end
            local col, row = (n - 1) % columns, math.floor((n - 1) / columns)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", contentParent, "TOPLEFT", col * (iconSize + spacing), -(yOffset + row * (iconSize + spacing)))
            btn:SetSize(iconSize, iconSize)
            btn:SetAlpha(1)
            return btn
        end
        for _, d in ipairs(reagentItems) do
            local btn = nextButton(d, catKey)
            UpdateButton(btn, d.bag, d.slot, d.markers)
            btn:Show()
        end
        for _, d in ipairs(reagentEmpty) do
            local btn = nextButton(d, nil)
            ClearButton(btn)
            btn.icon:SetDesaturated(false)
            btn:Show()
        end
        for i = n + 1, #btns do btns[i]:Hide() end
        yOffset = yOffset + math.ceil(n / columns) * (iconSize + spacing) + sectionSpacing
    end

    contentParent:SetHeight(math.max(yOffset, 100))

    -- Update slot count and gold (the reagent bag's slots are counted in its own section)
    local usedSlots, totalSlots = 0, 0
    for _, bag in ipairs(ALL_BAGS) do
        if bag == REAGENT_BAG then break end
        local numSlots = C_Container.GetContainerNumSlots(bag)
        local free = C_Container.GetContainerNumFreeSlots(bag)
        totalSlots = totalSlots + numSlots
        usedSlots = usedSlots + (numSlots - free)
    end
    if slotText then
        slotText:SetText(VB.C_DIM .. usedSlots .. "/" .. totalSlots .. "|r")
    end
    if goldText then
        goldText:SetText(VB:FormatMoneyFull(GetMoney()))
    end
    UpdateCurrencyText()

    -- Re-apply the active search (or bag filter) to the rebuilt buttons.
    local searchText = searchBox and searchBox:GetText()
    if searchText and searchText ~= "" then
        ApplySearch(searchText)
    elseif activeBagFilter then
        ApplyBagFilter(activeBagFilter)
    end

    layoutDirty = false
end
VB._LayoutBags = LayoutBags

-- In combat the layout can't move/show secure buttons, but their textures and
-- text can change: refresh each shown button from its slot's CURRENT contents so a
-- used/moved stack doesn't keep showing what was there. Full layout after combat.
local function RefreshButtonsInPlace()
    for _, btns in pairs(sectionButtons) do
        for _, btn in ipairs(btns) do
            if btn:IsShown() and btn.bag and btn.slot then
                local info = C_Container.GetContainerItemInfo(btn.bag, btn.slot)
                if info then
                    local c = categoryCache[btn.bag] and categoryCache[btn.bag][btn.slot]
                    -- Markers belong to the item that was categorized; a different item now = none.
                    local markers = c and c.itemID == info.itemID and c.markers or nil
                    UpdateButton(btn, btn.bag, btn.slot, markers)
                else
                    ClearButton(btn)
                end
            end
        end
    end
end

-- Cooldown swipes only (BAG_UPDATE_COOLDOWN: a shared item cooldown can start
-- without any inventory change).
local function RefreshButtonCooldowns()
    for _, btns in pairs(sectionButtons) do
        for _, btn in ipairs(btns) do
            if btn:IsShown() and btn.hasItem then
                local start, duration, enable = C_Container.GetContainerItemCooldown(btn.bag, btn.slot)
                if start and duration and duration > 0 and enable == 1 then
                    btn.cooldown:SetCooldown(start, duration)
                    btn.cooldown:Show()
                else
                    btn.cooldown:Hide()
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- Search filter
----------------------------------------------------------------------
-- Bag-bar filter: dim every item not in `bag` (nil = show all). Buttons live
-- in per-category lists, so walk all of them.
ApplyBagFilter = function(bag)
    for _, btns in pairs(sectionButtons) do
        for _, btn in ipairs(btns) do
            if btn:IsShown() then
                local on = (bag == nil) or (btn.bag == bag)
                btn:SetAlpha(on and 1 or 0.3)
                btn.icon:SetDesaturated(not on)
            end
        end
    end
end

ApplySearch = function(text)
    if not text or text == "" then
        for _, btns in pairs(sectionButtons) do
            for _, btn in ipairs(btns) do
                if btn:IsShown() then
                    btn.icon:SetDesaturated(false)
                    btn:SetAlpha(1)
                end
            end
        end
        for _, sf in pairs(sectionFrames) do
            if sf:IsShown() then sf:SetAlpha(1) end
        end
        return
    end

    text = text:lower()
    local IF = VB.ItemFind   -- type, slot, bag size and tooltip words (ItemFind.lua)
    local terms = IF and IF.Terms(text)
    for catKey, btns in pairs(sectionButtons) do
        local anyMatch = false
        for _, btn in ipairs(btns) do
            if btn:IsShown() and btn.hasItem then
                local link = C_Container.GetContainerItemLink(btn.bag, btn.slot)
                -- Parse name from the link's [Name] segment directly. Avoids the
                -- new stricter C_Item.GetItemNameByID API (post-12.0.X patch)
                -- and works for Keystones/dynamic items that don't resolve via
                -- GetItemInfoInstant.
                local name = link and link:match("%[(.-)%]") or ""
                if name:lower():find(text, 1, true)
                    or (terms and IF.Match(terms, text, name, C_Container.GetContainerItemID(btn.bag, btn.slot), link, true)) then
                    btn.icon:SetDesaturated(false)
                    btn:SetAlpha(1)
                    anyMatch = true
                else
                    btn.icon:SetDesaturated(true)
                    btn:SetAlpha(0.3)
                end
            end
        end
        if sectionFrames[catKey] then
            sectionFrames[catKey]:SetAlpha(anyMatch and 1 or 0.3)
        end
    end
end

----------------------------------------------------------------------
-- Auto-sell junk
----------------------------------------------------------------------
local function SellJunk(includeTrash)
    if not MerchantFrame or not MerchantFrame:IsShown() then
        print(VB.C_CYAN .. "[VoidBags]|r Open a vendor to sell junk.")
        return
    end

    local count, total = 0, 0
    local soldNames = {}
    local protected = (VoidBagsDB and VoidBagsDB.protected) or {}
    for _, bag in ipairs(ALL_BAGS) do
        local numSlots = C_Container.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local cleanID = info and info.itemID and not VoidLib.Secrets.IsSecret(info.itemID) and info.itemID
            -- protected items, tools / class items this character needs (ForeverTools.lua) and Forever camp
            -- items (ForeverCamp.lua) are never sold
            if info and not (cleanID and (protected[cleanID] or (VB.ToolKept and VB.ToolKept(bag, slot))
                or (VB.FOREVER_CAMP and VB.FOREVER_CAMP[cleanID]) or VB.IsSwap(cleanID)
                or (VB.InGearSet and VB.InGearSet(cleanID)))) then
                local shouldSell = false
                -- Always sell grey junk
                if info.quality == 0 then
                    shouldSell = true
                end
                -- Also sell T-marked items if requested
                if includeTrash and not shouldSell then
                    local ok, cat, markers = pcall(VB.CategorizeItem, VB, bag, slot)
                    if ok and cat == "SellableReagents" and markers and markers.trash then
                        shouldSell = true
                    end
                end
                if shouldSell then
                    C_Container.UseContainerItem(bag, slot)
                    count = count + 1
                    local link = C_Container.GetContainerItemLink(bag, slot)
                    local stack = info.stackCount
                    if link and not VoidLib.Secrets.IsSecret(link) then
                        soldNames[#soldNames + 1] = link .. ((stack and not VoidLib.Secrets.IsSecret(stack) and stack > 1) and ("x" .. stack) or "")
                    end
                    -- info.itemID / stackCount can be secret values in tainted contexts; guard via VoidLib.
                    if info.itemID and not VoidLib.Secrets.IsSecret(info.itemID) then
                        local _, _, _, _, _, _, _, _, _, _, vendorPrice = C_Item.GetItemInfo(info.itemID)
                        local stack = info.stackCount or 1
                        if not VoidLib.Secrets.IsSecret(stack) then
                            total = total + (vendorPrice or 0) * stack
                        end
                    end
                end
            end
        end
    end

    if count > 0 then
        print(VB.C_CYAN .. "[VoidBags]|r Sold " .. count .. " junk items for " .. VB:FormatMoneyFull(total))
        if #soldNames > 0 then
            print(VB.C_DIM .. "  " .. table.concat(soldNames, ", ") .. "|r")
            print(VB.C_DIM .. "  Sold something by mistake? It's in the vendor's Buyback tab. Hover an item + /vb protect to keep it.|r")
        end
    else
        print(VB.C_CYAN .. "[VoidBags]|r No junk to sell.")
    end
end

----------------------------------------------------------------------
-- Cross-character search panel
----------------------------------------------------------------------
local function CreateCrossCharFrame(parent)
    if crossCharFrame then return crossCharFrame end

    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetSize(300, 200)
    f:SetPoint("TOPRIGHT", parent, "TOPLEFT", -4, 0)
    VB:CreateBackdrop(f)
    f:SetFrameStrata("HIGH")

    local title = f:CreateFontString(nil, "OVERLAY")
    VB:SetFont(title, 12, "OUTLINE")
    title:SetPoint("TOPLEFT", 8, -6)
    title:SetText(VB.C_CYAN .. "Other Characters|r")

    local closeBtn = CreateFrame("Button", nil, f)
    closeBtn:SetSize(16, 16)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetNormalFontObject(GameFontNormal)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(closeTxt, 12, "OUTLINE")
    closeTxt:SetPoint("CENTER")
    closeTxt:SetText(VB.C_RED .. "X|r")
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local scrollParent = CreateFrame("Frame", nil, f)
    scrollParent:SetPoint("TOPLEFT", 8, -24)
    scrollParent:SetPoint("BOTTOMRIGHT", -8, 8)
    f.scrollParent = scrollParent

    f.rows = {}

    f:Hide()
    crossCharFrame = f
    return f
end

local function ShowCrossCharSearch(searchText)
    if not searchText or searchText == "" then return end

    local f = CreateCrossCharFrame(bagFrame)
    local results = VB:SearchAllCharacters(searchText)

    -- Clear existing rows
    for _, row in ipairs(f.rows) do row:Hide() end

    if #results == 0 then
        if not f.rows[1] then
            f.rows[1] = f.scrollParent:CreateFontString(nil, "OVERLAY")
            VB:SetFont(f.rows[1], 10, "")
        end
        f.rows[1]:ClearAllPoints()
        f.rows[1]:SetPoint("TOPLEFT", 0, 0)
        f.rows[1]:SetPoint("RIGHT", f.scrollParent, "RIGHT", 0, 0)
        f.rows[1]:SetText(VB.C_DIM .. "No matches on other characters.|r")
        f.rows[1]:Show()
    else
        for i, r in ipairs(results) do
            if i > 15 then break end
            if not f.rows[i] then
                f.rows[i] = f.scrollParent:CreateFontString(nil, "OVERLAY")
                VB:SetFont(f.rows[i], 10, "")
            end
            -- One line per row: a long item name truncates instead of wrapping onto the next row.
            f.rows[i]:SetJustifyH("LEFT")
            f.rows[i]:SetWordWrap(false)
            local classColor = RAID_CLASS_COLORS[r.class]
            local cc = classColor and classColor.colorStr or "ffffffff"
            f.rows[i]:ClearAllPoints()
            f.rows[i]:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
            f.rows[i]:SetPoint("RIGHT", f.scrollParent, "RIGHT", 0, 0)
            f.rows[i]:SetText("|c" .. cc .. r.character .. "|r  " .. (r.link or r.name or "?") .. " x" .. (r.count or 1))
            f.rows[i]:Show()
        end
    end

    f:SetHeight(math.max(40, math.min(#results, 15) * 16 + 36))
    f:SetAlpha(1)  -- CloseBags fades it (VisualHide); Show alone left it invisible
    f:Show()
end

----------------------------------------------------------------------
-- Salvage buttons (title bar): item-targeting profession/class spells.
-- Shown only for the ones this character knows.
----------------------------------------------------------------------
VB.SALVAGE_SPELLS = {
    { id = 13262, name = "Disenchant",  how = "Click, then click an item in your bags to disenchant it." },
    { id = 51005, name = "Milling",     how = "Click, then click a stack of herbs to mill it into pigments." },
    { id = 31252, name = "Prospecting", how = "Click, then click a stack of ore to prospect it for gems." },
    { id = 1804,  name = "Pick Lock",   how = "Click, then click a lockbox to open it." },
    -- WoW Forever mages (Comprehension, class skill line 3012; 1296017 is the spellbook spell, ClassMask 128)
    { id = 1296017, name = "Comprehend Scroll", how = "Click, then click an untranslated scroll in your bags to read it." },
}

-- Global IsPlayerSpell only exists via the deprecation fallbacks (loadDeprecationFallbacks).
local IsPlayerSpell = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell

local salvagePending = false
function VB:UpdateSalvageButtons()
    if not self.salvageBtns then return end
    if InCombatLockdown() then salvagePending = true; return end   -- secure frames: no show/move in combat
    salvagePending = false
    -- Secure (protected) frames can't anchor to a FontString ("Cannot anchor protected
    -- frames to regions") -- so the first icon anchors to the title BAR, offset past the
    -- title text's width; the rest chain off the previous button (a frame, allowed).
    local prev
    for _, b in ipairs(self.salvageBtns) do
        if IsPlayerSpell(b.spellID) then
            b:ClearAllPoints()
            if prev then
                b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
            else
                local tw = self.salvageTitle and self.salvageTitle:GetStringWidth() or 60
                b:SetPoint("LEFT", self.salvageBar, "LEFT", 8 + tw + 8, 0)
            end
            b:Show()
            prev = b
        else
            b:Hide()
        end
    end
end

do
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_LOGIN", "SPELLS_CHANGED", "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        ev:RegisterEvent(e)
    end
    ev:SetScript("OnEvent", function(_, e)
        if e == "PLAYER_REGEN_ENABLED" and not salvagePending then return end
        VB:UpdateSalvageButtons()
    end)
end

----------------------------------------------------------------------
-- Create the main bag frame
----------------------------------------------------------------------
-- Drop the item on the cursor into the first free slot of bagList, so you can
-- drop anywhere on a VoidBags window instead of scrolling to an empty slot.
-- Tries one free slot per bag: if a bag refuses the item (reagent bag, a
-- restricted bank tab), the item stays on the cursor and the next bag is tried.
function VB:DropCursorItem(bagList)
    if not CursorHasItem() then return false end
    for _, bag in ipairs(bagList) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if not C_Container.GetContainerItemInfo(bag, slot) then
                C_Container.PickupContainerItem(bag, slot)
                if not CursorHasItem() then return true end
                break
            end
        end
    end
    return false
end

-- Player bags for drops: regular bags first, the reagent bag last.
local DROP_BAGS = { 0, 1, 2, 3, 4, 5 }

-- A window must fit the screen it's on now (CurseForge comment, 2026-12-07: with a portrait and a landscape monitor,
-- a size saved on the tall one was taller than the other, so the title bar sat above the top edge and the window
-- couldn't be dragged; clamping to the screen can't help a frame taller than the screen). Shrinks it to the screen
-- and pulls it back inside. The saved size and spot stay, for when the bigger screen is back. Out of combat only
-- (secure children). Works in the frame's own units (its scale can differ from UIParent's).
function VB.FitToScreen(f)
    if not f then return end
    if InCombatLockdown() then VB._fitAfterCombat = true return end   -- again when the fight ends (Sol 12-07)
    local ratio = UIParent:GetEffectiveScale() / f:GetEffectiveScale()
    local sw, sh = (UIParent:GetWidth() or 0) * ratio, (UIParent:GetHeight() or 0) * ratio
    if sw <= 0 or sh <= 0 then return end
    local maxW, maxH = sw - 20, sh - 20
    if f.SetResizeBounds then
        f:SetResizeBounds(math.min(300, maxW), math.min(300, maxH), math.max(300, math.min(900, maxW)), math.max(300, math.min(900, maxH)))
    end
    local w, h = f:GetWidth(), f:GetHeight()
    if w > maxW or h > maxH then
        w, h = math.min(w, maxW), math.min(h, maxH)
        f:SetSize(w, h)
    end
    local top, left = f:GetTop(), f:GetLeft()
    if not (top and left) then return end
    if top > sh or top - h < 0 or left < 0 or left + w > sw then
        local x = math.max(10, math.min(left, sw - w - 10))
        local y = math.max(h + 10, math.min(top, sh - 10))
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    end
end

-- Shift+drag anywhere on the bag or bank window moves it, items included (Discord #bug-reports, 2026-12-08: the game
-- window spanned two monitors of different shapes, so part of the game screen is on no monitor at all; the 1.9.1 fit
-- keeps the window inside the game screen, which can still leave the title bar in that unseen corner, and no addon
-- API tells us where the monitors are). Moving a window with secure item buttons is protected: out of combat only.
-- A drag that combat interrupts stops (and saves) when the fight ends. key = where VoidBagsDB.config keeps the spot.
local shiftMoving   -- { win, key } while a Shift+drag moves a window
function VB.ShiftMoveStart(win, key, noShift)
    if not (win and (noShift or IsShiftKeyDown())) or InCombatLockdown() then return false end
    if shiftMoving then shiftMoving.win:StopMovingOrSizing() end   -- one whose OnDragStop never came (window hidden mid-drag)
    win:StartMoving()
    shiftMoving = { win = win, key = key }
    return true
end
local shiftMoveEnded = 0
function VB.ShiftMoveStop()
    local m = shiftMoving
    if not m or InCombatLockdown() then return end   -- in combat: PLAYER_REGEN_ENABLED below finishes it
    shiftMoving = nil
    shiftMoveEnded = GetTime()
    m.win:StopMovingOrSizing()
    local point, _, relPoint, x, y = m.win:GetPoint(1)
    if point and VoidBagsDB and VoidBagsDB.config then
        VoidBagsDB.config[m.key] = { point = point, relPoint = relPoint, x = x, y = y }
    end
end
-- A window move ends with the mouse let go over an item or bag button: that's no drop (Sol 12-08, the item there got
-- picked up or swapped). True while moving and just after.
function VB.ShiftMoveBusy()
    return shiftMoving ~= nil or GetTime() - shiftMoveEnded < 0.3
end
-- The window takes Shift+drags on its empty space (the item buttons call these too). A drag eats the window's
-- OnMouseUp, which drops a carried item in the first free slot: a plain drag's stop does that drop instead.
function VB.ShiftMoveWindow(win, key, onDrop)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) VB.ShiftMoveStart(self, key) end)
    win:SetScript("OnDragStop", function()
        if shiftMoving then VB.ShiftMoveStop() elseif onDrop then onDrop() end
    end)
end
-- A grab handle: a plain drag on it moves the window, no Shift (the user, 2026-12-08: "a grab from the bottom of the
-- box"). The bag window's bottom row (slots, currencies, gold) is one, so a window whose top is out of reach can be
-- moved from below. Hover and click on what's in the row keep working: a click isn't a drag.
function VB.GrabHandle(handle, win, key)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function() VB.ShiftMoveStart(win, key, true) end)
    handle:SetScript("OnDragStop", VB.ShiftMoveStop)
end

local function CreateBagFrame()
    if bagFrame then return bagFrame end

    local f = CreateFrame("Frame", "VoidBagsFrame", UIParent, "BackdropTemplate")
    f:SetSize(520, 600)
    f:SetPoint("RIGHT", UIParent, "RIGHT", -68, 0)   -- room for the side tabs (GearTabs.lua, 48 wide): -20 cut them off (retail 12-20)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(100)
    -- toplevel: Raise() only reorders toplevel frames, and toplevel Void windows drew over the
    -- bags whatever their level (measured on the son's PC, 2026-11-16). Set here, out of combat.
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetPropagateKeyboardInput(true)
    VB:CreateBackdrop(f, "transparent")

    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(300, 300, 900, 900)
    end

    -- Drop anywhere on the bag window (empty space between items included).
    f:SetScript("OnReceiveDrag", function() VB:DropCursorItem(DROP_BAGS) end)
    f:SetScript("OnMouseUp", function() VB:DropCursorItem(DROP_BAGS) end)
    VB.ShiftMoveWindow(f, "position", function() VB:DropCursorItem(DROP_BAGS) end)

    -- Restore position
    if VoidBagsDB and VoidBagsDB.config and VoidBagsDB.config.position then
        local pos = VoidBagsDB.config.position
        f:ClearAllPoints()
        f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    end
    if VoidBagsDB and VoidBagsDB.config and VoidBagsDB.config.size then
        f:SetSize(VoidBagsDB.config.size.w, VoidBagsDB.config.size.h)
    end

    -- Title bar
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetHeight(28)
    titleBar:SetPoint("TOPLEFT", 0, 0)
    titleBar:SetPoint("TOPRIGHT", 0, 0)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    -- Move/size are protected on a frame with secure children: not in combat.
    -- (the shared move, VB.ShiftMoveStart: a drop right after it is ignored, a fight mid-drag finishes it after)
    titleBar:SetScript("OnDragStart", function() VB.ShiftMoveStart(f, "position", true) end)
    titleBar:SetScript("OnDragStop", VB.ShiftMoveStop)

    local title = titleBar:CreateFontString(nil, "OVERLAY")
    VB:SetFont(title, 13, "OUTLINE")
    title:SetPoint("LEFT", 8, 0)
    title:SetText(VB.C_CYAN .. "VoidBags|r")

    -- Close button
    local closeBtn = CreateFrame("Button", nil, titleBar)
    closeBtn:SetSize(18, 18)
    closeBtn:SetPoint("RIGHT", -6, 0)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(closeTxt, 14, "OUTLINE")
    closeTxt:SetPoint("CENTER")
    closeTxt:SetText(VB.C_RED .. "X|r")
    closeBtn:SetScript("OnClick", function() VB:CloseBags() end)

    -- Sort button
    local sortBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    sortBtn:SetSize(50, 18)
    sortBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(sortBtn, "section")
    local sortTxt = sortBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(sortTxt, 10, "")
    sortTxt:SetPoint("CENTER")
    sortTxt:SetText(VB.C_DIM .. "Sort|r")
    sortBtn:SetScript("OnClick", function()
        C_Container.SortBags()
        C_Timer.After(0.5, function() layoutDirty = true; LayoutBags() end)
    end)

    -- Swap button: Swap Gear (your own picks, pinned at the top). Click it, click items to put them in or take
    -- them out, click Done. (A drag-and-drop box came first; the user didn't like it, 2026-11-23.)
    local swapBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    swapBtn:SetSize(44, 18)
    swapBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(swapBtn, "section")
    local swapTxt = swapBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(swapTxt, 10, "")
    swapTxt:SetPoint("CENTER")
    f._swapTxt = swapTxt
    swapTxt:SetText("|cff66e6bfSwap|r")
    swapBtn:SetScript("OnClick", function() VB:SetSwapPick(not VB.swapPick) end)
    swapBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Swap Gear", 0.40, 0.90, 0.75)
        GameTooltip:AddLine("Keep items you swap in and out (riding gear, stealth gear...) together at the top of your bags. They're never sold.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine(VB.swapPick and "Click: done" or "Click, then click items to put them in or take them out", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    swapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Settings gear button — opens popup with auto-sell/auto-repair toggles
    local settingsBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    settingsBtn:SetSize(22, 20)
    settingsBtn:SetPoint("RIGHT", swapBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(settingsBtn, "section")
    -- Recognizable gear/cog icon (the default WoW font has no cog glyph, so
    -- use Blizzard's options-button texture instead of the old "*" asterisk,
    -- which read as decoration and was easy to miss).
    local settingsTex = settingsBtn:CreateTexture(nil, "OVERLAY")
    settingsTex:SetPoint("CENTER")
    settingsTex:SetSize(15, 15)
    settingsTex:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    settingsTex:SetVertexColor(0.95, 0.85, 0.5)
    settingsBtn:SetScript("OnEnter", function(self)
        settingsTex:SetVertexColor(1, 1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("VoidBags Settings", 0, 0.78, 1)
        GameTooltip:AddLine("Auto-sell junk, auto-repair, guild repair", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    settingsBtn:SetScript("OnLeave", function()
        settingsTex:SetVertexColor(0.95, 0.85, 0.5)
        GameTooltip:Hide()
    end)
    settingsBtn:SetScript("OnClick", function() VB:ToggleSettings(f) end)

    -- Sell Junk button (left-click = grey only, right-click = grey + T items)
    local junkBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    junkBtn:SetSize(70, 18)
    junkBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(junkBtn, "section")
    local junkTxt = junkBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(junkTxt, 10, "")
    junkTxt:SetPoint("CENTER")
    junkTxt:SetText(VB.C_DIM .. "Sell Junk|r")
    junkBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    junkBtn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            SellJunk(true)
        else
            SellJunk(false)
        end
    end)
    junkBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Sell Junk", 0, 0.78, 1)
        GameTooltip:AddLine("Left-click: Sell grey items only", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Right-click: Sell grey + T-marked items", 1, 0.84, 0)
        GameTooltip:Show()
    end)
    junkBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Cross-char search button
    local crossBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    crossBtn:SetSize(18, 18)
    crossBtn:SetPoint("RIGHT", junkBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(crossBtn, "section")
    local crossTxt = crossBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(crossTxt, 11, "OUTLINE")
    crossTxt:SetPoint("CENTER")
    crossTxt:SetText(VB.C_CYAN .. "?|r")
    crossBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Search other characters")
        GameTooltip:Show()
    end)
    crossBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    crossBtn:SetScript("OnClick", function()
        local text = searchBox and searchBox:GetText() or ""
        if text ~= "" then
            ShowCrossCharSearch(text)
        else
            print(VB.C_CYAN .. "[VoidBags]|r Type a search term first, then click ? to search other characters.")
        end
    end)

    -- Guild bank button — opens the guild bank view (live at a banker, or the
    -- cached snapshot when browsing away from one).
    local guildBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    guildBtn:SetSize(48, 18)
    guildBtn:SetPoint("RIGHT", crossBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(guildBtn, "section")
    local guildTxt = guildBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(guildTxt, 10, "")
    guildTxt:SetPoint("CENTER")
    guildTxt:SetText(VB.C_DIM .. "Guild|r")
    guildBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Guild Bank", 0, 0.78, 1)
        GameTooltip:AddLine("View the guild bank — live at a banker,", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("or the last-seen snapshot when away.", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    guildBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    guildBtn:SetScript("OnClick", function() if VB.ToggleGuildBank then VB:ToggleGuildBank() end end)

    -- Bank button: your bank and the warband bank as last seen, anywhere (Bank.lua's
    -- "bank anywhere"; the user, 2026-11-09: which recipes did I put in the bank?)
    local bankBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    bankBtn:SetSize(42, 18)
    bankBtn:SetPoint("RIGHT", guildBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(bankBtn, "section")
    local bankTxt = bankBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(bankTxt, 10, "")
    bankTxt:SetPoint("CENTER")
    bankTxt:SetText(VB.C_DIM .. "Bank|r")
    bankBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Bank", 0, 0.78, 1)
        GameTooltip:AddLine("Your bank and the warband bank as they were", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("the last time you opened them, from anywhere.", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    bankBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bankBtn:SetScript("OnClick", function() if VB.ToggleBankView then VB:ToggleBankView() end end)

    -- AH button: VoidAH's "Auction House anywhere" (last visit's prices), only when VoidAH is
    -- installed; VoidBags never requires it (the user, 2026-11-09)
    if VoidUI and VoidUI.AHAnywhere then
        local ahBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
        ahBtn:SetSize(30, 18)
        ahBtn:SetPoint("RIGHT", bankBtn, "LEFT", -4, 0)
        VB:CreateBackdrop(ahBtn, "section")
        local ahTxt = ahBtn:CreateFontString(nil, "OVERLAY")
        VB:SetFont(ahTxt, 10, "")
        ahTxt:SetPoint("CENTER")
        ahTxt:SetText(VB.C_DIM .. "AH|r")
        ahBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Auction House", 0, 0.78, 1)
            GameTooltip:AddLine("VoidAH's prices from your last visit,", 0.9, 0.9, 0.9)
            GameTooltip:AddLine("from anywhere.", 0.9, 0.9, 0.9)
            GameTooltip:Show()
        end)
        ahBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ahBtn:SetScript("OnClick", function()
            -- at an Auctioneer VoidAH's own window is already up
            if VoidUI.AH and VoidUI.AH.ahOpen then return end
            VoidUI.AHAnywhere:Toggle()
        end)
    end

    -- Salvage/profession buttons beside the title: one icon per item-targeting spell this
    -- character KNOWS (Disenchant, Milling, Prospecting, Pick Lock). Click it, then click the
    -- item in the bags -- same as casting the spell from the spellbook. Casting is a protected
    -- action, so these are SecureActionButtons (type=spell); show/hide/re-layout only out of
    -- combat (VB:UpdateSalvageButtons).
    VB.salvageTitle = title
    VB.salvageBar = titleBar
    VB.salvageBtns = {}
    for i, s in ipairs(VB.SALVAGE_SPELLS) do
        local b = CreateFrame("Button", "VoidBagsSalvage" .. i, titleBar, "SecureActionButtonTemplate")
        b:SetSize(18, 18)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("useOnKeyDown", false)   -- act on release even with cast-on-key-down on
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", s.id)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetTexture((C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(s.id)) or 134400)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText((C_Spell.GetSpellName and C_Spell.GetSpellName(s.id)) or s.name, 0, 0.78, 1)
            GameTooltip:AddLine(s.how, 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b.spellID = s.id
        b:Hide()
        VB.salvageBtns[i] = b
    end
    -- never let a salvage-button problem take down the rest of the bag frame
    pcall(VB.UpdateSalvageButtons, VB)

    -- Search box
    searchBox = CreateFrame("EditBox", "VoidBagsSearch", f, "SearchBoxTemplate")
    searchBox:SetSize(200, 20)
    searchBox:SetPoint("TOPLEFT", 8, -30)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnTextChanged", function(self)
        -- Template handler first: hides the grey "Search" placeholder, shows the clear X.
        if SearchBoxTemplate_OnTextChanged then SearchBoxTemplate_OnTextChanged(self) end
        local text = self:GetText()
        -- Search and the bag-bar filter are mutually exclusive: any search edit
        -- drops the bag filter (a bag click clears the search first, then sets it).
        activeBagFilter = nil
        -- starting or clearing a search shows / folds the hidden Swap Gear items again
        local searching = text ~= ""
        if searching ~= (self._wasSearching or false) then
            self._wasSearching = searching
            if VoidBagsCharDB and VoidBagsCharDB.swap and next(VoidBagsCharDB.swap) then
                layoutDirty = true
                LayoutBags()   -- re-applies the search itself
            end
        end
        ApplySearch(text)
        if crossCharFrame and crossCharFrame:IsShown() and text ~= "" then
            ShowCrossCharSearch(text)
        end
    end)
    searchBox:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        ApplySearch("")
        if crossCharFrame then crossCharFrame:Hide() end
    end)

    -- Scroll frame for content
    local scrollFrame = CreateFrame("ScrollFrame", "VoidBagsScroll", f, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 8, -54)
    scrollFrame:SetPoint("BOTTOMRIGHT", -28, 52)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(1, 1)
    scrollFrame:SetScrollChild(content)
    f.content = content
    f.scroll = scrollFrame

    -- Gold and slot count at bottom
    goldText = f:CreateFontString(nil, "OVERLAY")
    VB:SetFont(goldText, 11, "")
    goldText:SetPoint("BOTTOMRIGHT", -8, 8)
    -- hover: what this session earned; click: the income box (Income.lua)
    if VB.Income then VB.Income:AttachGold(f, goldText) end

    slotText = f:CreateFontString(nil, "OVERLAY")
    VB:SetFont(slotText, 11, "")
    slotText:SetPoint("BOTTOMLEFT", 8, 8)

    -- Currencies sit just left of the gold; hover for names + weekly caps.
    currencyText = f:CreateFontString(nil, "OVERLAY")
    VB:SetFont(currencyText, 11, "")
    currencyText:SetPoint("RIGHT", goldText, "LEFT", -14, 0)
    -- Bounded on the left by the slot count so a narrow bag truncates instead of overlapping.
    currencyText:SetPoint("LEFT", slotText, "RIGHT", 12, 0)
    currencyText:SetJustifyH("RIGHT")
    currencyText:SetWordWrap(false)
    currencyHover = CreateFrame("Frame", nil, f)
    currencyHover:SetPoint("RIGHT", currencyText, "RIGHT")
    currencyHover:SetHeight(14)
    currencyHover:SetWidth(1)
    currencyHover:EnableMouse(true)
    currencyHover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Currencies")
        for _, c in ipairs(GatherCurrencies()) do
            local right = tostring(c.quantity or 0)
            if (c.maxWeeklyQuantity or 0) > 0 then
                right = right .. ("  (%d/%d this week)"):format(c.quantityEarnedThisWeek or 0, c.maxWeeklyQuantity)
            elseif c.useTotalEarnedForMaxQty and (c.maxQuantity or 0) > 0 then
                -- Crests: the cap is season-to-date earned, raised every week.
                right = right .. ("  (earned %d/%d)"):format(c.totalEarned or 0, c.maxQuantity)
            end
            GameTooltip:AddDoubleLine(("|T%d:14:14:0:0|t %s"):format(c.iconFileID or 134400, c.name),
                right, 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine("Add more: Currency tab > right-click > Show on Backpack", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    currencyHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The bottom row is a grab handle (VB.GrabHandle): drag it to move the window. Under the currencies and the gold,
    -- which keep their hover (the currencies move the window too; the gold is a button, a drag there could click it).
    -- The resize corner stays clear.
    local grab = CreateFrame("Frame", nil, f)
    grab:SetPoint("BOTTOMLEFT", 0, 0)
    grab:SetPoint("BOTTOMRIGHT", -20, 0)
    grab:SetHeight(26)
    grab:SetFrameLevel(f:GetFrameLevel() + 1)
    VB.GrabHandle(grab, f, "position")
    currencyHover:SetFrameLevel(f:GetFrameLevel() + 2)
    VB.GrabHandle(currencyHover, f, "position")
    if f.voidIncomeHover then f.voidIncomeHover:SetFrameLevel(f:GetFrameLevel() + 2) end

    -- Bag bar
    if VB:GetConfig("showBagBar") then
        bagBar = CreateFrame("Frame", nil, f)
        bagBar:SetHeight(32)
        bagBar:SetPoint("BOTTOMLEFT", 8, 26)
        bagBar:SetPoint("BOTTOMRIGHT", -8, 26)
        -- Bar spans 26..58; end the item view above it so its top row isn't covered.
        scrollFrame:SetPoint("BOTTOMRIGHT", -28, 62)

        activeBagFilter = nil -- nil = show all (file-level: LayoutBags re-applies it)

        -- Bag filter dropdown menu
        local filterMenu
        local BAG_FILTERS = {
            { flag = Enum.BagSlotFlags.ClassEquipment, label = "Equipment" },
            { flag = Enum.BagSlotFlags.ClassConsumables, label = "Consumables" },
            { flag = Enum.BagSlotFlags.ClassProfessionGoods, label = "Trade Goods" },
            { flag = Enum.BagSlotFlags.ClassQuestItems, label = "Quest Items" },
            { flag = Enum.BagSlotFlags.ClassReagents, label = "Reagents" },
            { flag = Enum.BagSlotFlags.ClassJunk, label = "Junk" },
        }

        local function ShowFilterMenu(bagID, anchor)
            if bagID == 0 then return end -- can't filter backpack
            if not filterMenu then
                filterMenu = CreateFrame("Frame", "VoidBagsFilterMenu", f, "BackdropTemplate")
                filterMenu:SetFrameStrata("DIALOG")
                filterMenu:SetSize(150, 10)
                VB:CreateBackdrop(filterMenu, "transparent")
                filterMenu.buttons = {}
            end

            -- Clear old buttons
            for _, btn in ipairs(filterMenu.buttons) do btn:Hide() end

            local yOff = -4
            for i, fInfo in ipairs(BAG_FILTERS) do
                if not filterMenu.buttons[i] then
                    local fb = CreateFrame("Button", nil, filterMenu)
                    fb:SetHeight(18)
                    fb.text = fb:CreateFontString(nil, "OVERLAY")
                    VB:SetFont(fb.text, 10, "")
                    fb.text:SetPoint("LEFT", 20, 0)
                    fb.check = fb:CreateFontString(nil, "OVERLAY")
                    VB:SetFont(fb.check, 10, "OUTLINE")
                    fb.check:SetPoint("LEFT", 4, 0)
                    fb:SetScript("OnEnter", function(self) self.text:SetTextColor(P.accent[1], P.accent[2], P.accent[3]) end)
                    fb:SetScript("OnLeave", function(self) self.text:SetTextColor(P.text[1], P.text[2], P.text[3]) end)
                    filterMenu.buttons[i] = fb
                end
                local fb = filterMenu.buttons[i]
                fb:SetPoint("TOPLEFT", 4, yOff)
                fb:SetPoint("RIGHT", -4, 0)
                fb.text:SetText(fInfo.label)
                fb.text:SetTextColor(P.text[1], P.text[2], P.text[3])

                local ok, active = pcall(C_Container.GetBagSlotFlag, bagID, fInfo.flag)
                fb.check:SetText((ok and active) and VB.C_GREEN .. "+|r" or VB.C_DIM .. "-|r")

                fb:SetScript("OnClick", function()
                    local curOk, curActive = pcall(C_Container.GetBagSlotFlag, bagID, fInfo.flag)
                    pcall(C_Container.SetBagSlotFlag, bagID, fInfo.flag, not (curOk and curActive))
                    -- Refresh checks
                    C_Timer.After(0.1, function() ShowFilterMenu(bagID, anchor) end)
                end)
                fb:Show()
                yOff = yOff - 18
            end

            filterMenu:SetHeight(math.abs(yOff) + 8)
            filterMenu:ClearAllPoints()
            filterMenu:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
            filterMenu._bag = bagID
            filterMenu:Show()
        end

        for bagIdx, bag in ipairs(ALL_BAGS) do
            local bagBtn = CreateFrame("Button", nil, bagBar, "BackdropTemplate")
            bagBtn:SetSize(30, 30)
            bagBtn:SetPoint("LEFT", (bagIdx - 1) * 34, 0)
            VB:CreateBackdrop(bagBtn, "section")
            bagBtn._bagID = bag

            local bagIcon = bagBtn:CreateTexture(nil, "ARTWORK")
            bagIcon:SetPoint("TOPLEFT", 2, -2)
            bagIcon:SetPoint("BOTTOMRIGHT", -2, 2)
            bagIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

            local function refreshIcon()
                if bag == 0 then
                    bagIcon:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
                else
                    local texID = GetInventoryItemTexture("player", C_Container.ContainerIDToInventoryID(bag))
                    bagIcon:SetTexture(texID or "Interface\\Icons\\INV_Misc_Bag_07")
                end
            end
            refreshIcon()

            bagBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            -- Bag swapping (Blizzard's own bag-slot API on the container's
            -- inventory slot): drag a bag onto a slot to equip it, drag it out to
            -- remove, or click a slot while holding a bag to slot it in. Backpack
            -- (bag 0) is built-in, so it has no swap.
            if bag > 0 then
                bagBtn:RegisterForDrag("LeftButton")
                bagBtn:SetScript("OnDragStart", function()
                    if IsShiftKeyDown() then VB.ShiftMoveStart(bagFrame, "position") return end   -- moves the window
                    PickupBagFromSlot(C_Container.ContainerIDToInventoryID(bag))
                    C_Timer.After(0.1, refreshIcon)
                end)
                bagBtn:SetScript("OnDragStop", VB.ShiftMoveStop)
                bagBtn:SetScript("OnReceiveDrag", function()
                    if VB.ShiftMoveBusy() or not GetCursorInfo() then return end
                    PutItemInBag(C_Container.ContainerIDToInventoryID(bag))
                    C_Timer.After(0.1, refreshIcon)
                end)
            end
            bagBtn:SetScript("OnClick", function(self, mouseBtn)
                -- Holding a bag on the cursor? Slot it into this bag slot.
                if bag > 0 and CursorHasItem() then
                    PutItemInBag(C_Container.ContainerIDToInventoryID(bag))
                    C_Timer.After(0.1, refreshIcon)
                    return
                end
                if mouseBtn == "RightButton" then
                    -- Right-click: show filter assignment menu
                    if filterMenu and filterMenu:IsShown() and filterMenu._bag == bag then
                        filterMenu:Hide()
                    else
                        ShowFilterMenu(bag, self)
                    end
                else
                    -- Left-click: toggle highlight for this bag
                    local newFilter = (activeBagFilter ~= bag) and bag or nil  -- same bag again = reset
                    -- Mutually exclusive with search: clear it first (its OnTextChanged
                    -- resets the filter, so set the filter after).
                    if searchBox and (searchBox:GetText() or "") ~= "" then searchBox:SetText("") end
                    activeBagFilter = newFilter
                    ApplyBagFilter(activeBagFilter)
                    if filterMenu then filterMenu:Hide() end
                end
            end)

            bagBtn:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if bag == 0 then
                    GameTooltip:AddLine("Backpack", P.accent[1], P.accent[2], P.accent[3])
                else
                    GameTooltip:SetInventoryItem("player", C_Container.ContainerIDToInventoryID(bag))
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Left-click: Filter this bag", P.textDim[1], P.textDim[2], P.textDim[3])
                if bag > 0 then
                    GameTooltip:AddLine("Right-click: Assign bag type", P.textDim[1], P.textDim[2], P.textDim[3])
                    GameTooltip:AddLine("Drag a bag here (or click holding one) to swap it in", P.textDim[1], P.textDim[2], P.textDim[3])
                    GameTooltip:AddLine("Drag out to remove the bag", P.textDim[1], P.textDim[2], P.textDim[3])
                end
                GameTooltip:Show()
            end)
            bagBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end

    -- Resize handle
    local resizer = CreateFrame("Button", nil, f)
    resizer:SetSize(16, 16)
    resizer:SetPoint("BOTTOMRIGHT", -2, 2)
    resizer:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizer:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizer:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizer:SetScript("OnMouseDown", function()
        if not InCombatLockdown() then f:StartSizing("BOTTOMRIGHT") end
    end)
    resizer:SetScript("OnMouseUp", function()
        if InCombatLockdown() then return end
        f:StopMovingOrSizing()
        VoidBagsDB.config.size = { w = f:GetWidth(), h = f:GetHeight() }
        -- sizing re-anchors the window: keep where it is now, or a restart puts it elsewhere (11-12)
        local point, _, relPoint, x, y = f:GetPoint(1)
        if point then VoidBagsDB.config.position = { point = point, relPoint = relPoint, x = x, y = y } end
        layoutDirty = true
        LayoutBags()
    end)

    -- Mouse-blocking overlay. EnableMouse(false) on the parent doesn't
    -- propagate to SecureActionButton children, so they remain clickable
    -- through the "invisible" bag. This overlay sits on top of every child
    -- at the same strata and silently consumes mouse clicks + wheel events
    -- when shown. We Show()/Hide() the overlay only (regular Frame, no
    -- secure children) so it's combat-safe.
    local block = CreateFrame("Frame", nil, f)
    block:SetAllPoints(f)
    block:SetFrameStrata(f:GetFrameStrata())
    block:SetFrameLevel((f:GetFrameLevel() or 1) + 1000)
    block:EnableMouse(true)
    block:EnableMouseWheel(true)
    block:SetScript("OnMouseDown",  function() end)  -- swallow clicks
    block:SetScript("OnMouseWheel", function() end)  -- swallow scroll
    block:Hide()
    f._mouseBlocker = block

    -- DON'T Hide() the bag frame here — bagFrame contains SecureActionButton-
    -- Template children, so any Hide() in combat causes "Cannot change
    -- equipment status." We keep it permanently Shown and toggle visibility
    -- with alpha + the mouse-blocker overlay instead.
    f:SetAlpha(0)
    f:EnableMouse(false)
    f:SetFrameStrata("BACKGROUND")     -- start hidden + out of the way
    block:SetFrameStrata("BACKGROUND")
    block:Show()                       -- start in blocked state
    -- Trace (opt-in) anything that hides/fades the bag behind VoidBags' back.
    f:HookScript("OnHide", function() VB:Trace("bagFrame OnHide isOpen=" .. tostring(isOpen)) end)
    hooksecurefunc(f, "SetAlpha", function(_, a)
        if a == 0 and isOpen then VB:Trace("bagFrame SetAlpha(0) while isOpen") end
    end)
    f.search = searchBox
    bagFrame = f
    -- gear set tabs on the top right edge (GearTabs.lua)
    if VB.GearTabs then VB.GearTabs:Attach(f) end
    return f
end

----------------------------------------------------------------------
-- Open / Close
----------------------------------------------------------------------
-- ALPHA-ONLY visibility. We never call Show()/Hide() on bagFrame after
-- creation because bagFrame contains SecureActionButtonTemplate children;
-- Show()/Hide() on such a parent in combat triggers "Cannot change
-- equipment status." The frame is always technically Shown; alpha + mouse
-- enable/disable controls whether the user can see/interact with it.
-- A non-secure overlay frame swallows mouse clicks/wheel when the bag is
-- "hidden" so the invisible-but-shown SecureActionButton children can't
-- still receive clicks.
-- Strata management: bag lives at HIGH when visible (above default UI so it
-- renders on top). When "hidden" we drop to BACKGROUND so other windows
-- (Character / Talents / Spec / etc.) can be clicked over the bag's right-side
-- footprint. The blocker preserves its parent-relative level so it still
-- swallows clicks meant for the SecureActionButton children below it, but
-- because the whole stratum is BACKGROUND, any other UI at MEDIUM+ sits
-- above it and gets clicks first.
-- In combat, a frame with secure children is itself protected: Show/Hide,
-- EnableMouse and SetFrameStrata on it are BLOCKED (ADDON_ACTION_BLOCKED,
-- seen in WoW Forever 2026-10-20). Only SetAlpha and the non-secure mouse
-- blocker are allowed, so the combat paths use just those and the
-- PLAYER_REGEN_ENABLED handler finishes the job.
local function Locked(frame)
    return InCombatLockdown() and frame:IsProtected()
end

-- Returns false if the bag can't be shown until combat ends.
local function VisualShow(frame)
    if not frame then return false end
    if Locked(frame) then
        -- Closed out of combat = really :Hide()'n, and :Show() is blocked now.
        if not frame:IsShown() then return false end
        frame:SetAlpha(1)
        if frame._mouseBlocker then frame._mouseBlocker:Hide() end
        return true
    end
    if not frame:IsShown() then frame:Show() end
    frame:SetAlpha(1)
    frame:EnableMouse(true)
    frame:SetFrameStrata("HIGH")
    frame:Raise()   -- in front of Void windows opened before it (opened behind VoidBounty, 2026-11-16)
    if frame._mouseBlocker then
        frame._mouseBlocker:SetFrameStrata("HIGH")
        frame._mouseBlocker:Hide()
    end
    return true
end

-- ESC: Blizzard's CloseAllWindows only counts frames listed in UISpecialFrames
-- as "something was closed"; otherwise it opens the Game Menu too. The bag
-- frame can't be listed (CloseAllWindows calls :Hide(), which its secure item
-- buttons forbid in combat), so a plain stand-in frame is listed instead: shown
-- while the bags are open, ESC hides it, and its OnHide closes the bags the
-- combat-safe way (VisualHide).
local escProxy = CreateFrame("Frame", "VoidBagsEscProxy", UIParent)
escProxy:Hide()
tinsert(UISpecialFrames, "VoidBagsEscProxy")
escProxy:SetScript("OnHide", function()
    if isOpen then VB:Trace("escProxy OnHide"); VB:CloseBags() end
end)

local function VisualHide(frame)
    if not frame then return end
    -- OUT OF COMBAT: actually :Hide() the frame. This is the only way to
    -- prevent the "ghost bag" — alpha 0 still leaves the frame rendered
    -- and the mouse blocker on top swallows clicks in the bag's footprint.
    -- :Hide() during combat would taint SecureActionButton children.
    if not InCombatLockdown() then
        frame:SetAlpha(0)
        frame:EnableMouse(false)
        frame:Hide()
        if frame._mouseBlocker then frame._mouseBlocker:Hide() end
        return
    end
    -- IN COMBAT: alpha + blocker only. The blocker is a plain frame (no secure
    -- children) so it may be shown here; it stays at the bag's strata so it
    -- still covers the invisible item buttons. Real hide happens after combat.
    frame:SetAlpha(0)
    if not frame:IsProtected() then
        frame:EnableMouse(false)
        frame:SetFrameStrata("BACKGROUND")
    end
    if frame._mouseBlocker then
        frame._mouseBlocker:Show()
    end
end

function VB:OpenBags()
    dbg("OpenBags ENTER incombat=%s bagFrame=%s isOpen=%s",
        tostring(InCombatLockdown()), tostring(bagFrame ~= nil), tostring(isOpen))
    if InCombatLockdown() then
        if not bagFrame then
            print(VB.C_CYAN .. "[VoidBags]|r |cffff5555Bags weren't initialized before combat. Try /vb after combat ends.|r")
            return
        end
        if not VisualShow(bagFrame) then
            -- Bag was fully hidden before combat; the game won't let it be
            -- shown until combat ends. Open it then.
            VB._openAfterCombat = true
            print(VB.C_CYAN .. "[VoidBags]|r Bags will open when combat ends.")
            return
        end
        isOpen = true
        escProxy:Show()
        VB._pendingClose = nil
        pendingRefresh = true
        dbg("OpenBags EXIT (combat path)")
        return
    end
    if not bagFrame then
        dbg("OpenBags: creating bagFrame for first time")
        CreateBagFrame()
    end
    VB:UpdateProfessions()
    layoutDirty = true
    LayoutBags()
    VisualShow(bagFrame)
    VB.FitToScreen(bagFrame)
    isOpen = true
    escProxy:Show()
    VB:SnapshotInventory()
    dbg("OpenBags EXIT (normal) alpha=%s shown=%s",
        bagFrame and tostring(bagFrame:GetAlpha()) or "nil",
        bagFrame and tostring(bagFrame:IsShown()) or "nil")
end

-- Opt-in trace of WHO opens/closes the bag (with call stack), saved to
-- VoidBagsDB.trace for reading after /reload. Off unless VoidBagsDB.trace is a
-- table: /run VoidBagsDB.trace={}   Kept small (last 40 entries).
function VB:Trace(tag)
    local t = VoidBagsDB and VoidBagsDB.trace
    if type(t) ~= "table" then return end
    local ok, s = pcall(debugstack, 3, 14, 0)
    t[#t + 1] = ("%.2f %s\n%s"):format(GetTime(), tag, ok and s or "?")
    while #t > 40 do table.remove(t, 1) end
end

function VB:CloseBags()
    VB:Trace("CloseBags isOpen=" .. tostring(isOpen))
    dbg("CloseBags ENTER incombat=%s isOpen=%s",
        tostring(InCombatLockdown()), tostring(isOpen))
    VisualHide(bagFrame)
    VisualHide(crossCharFrame)
    isOpen = false
    if VB.swapPick then VB:SetSwapPick(false) end   -- choosing Swap Gear ends with the bags
    if VB.GearTabs then VB.GearTabs:Select(nil) end   -- the bags open on the Bags tab again
    if escProxy:IsShown() then escProxy:Hide() end   -- isOpen is false first, so OnHide is a no-op
    VB._pendingClose = nil
    dbg("CloseBags EXIT")
end

-- Post-combat handler: restore alpha for any frame that was left open
-- during combat, and apply any deferred layout refresh.
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function()
        -- Finish what combat wouldn't allow: proper strata/mouse when open,
        -- a real :Hide() when closed, or an open that was asked for in combat.
        if bagFrame then
            if VB._openAfterCombat and not isOpen then
                VB._openAfterCombat = nil
                VB:OpenBags()
            elseif isOpen then
                VisualShow(bagFrame)
            else
                VisualHide(bagFrame)
            end
        end
        VB._openAfterCombat = nil
        if pendingRefresh and isOpen and bagFrame then
            pendingRefresh = false
            layoutDirty = true
            LayoutBags()
        end
        -- Finish any Blizzard ContainerFrame hides that were deferred in combat
        if VB._pendingBlizzHide then
            for frame in pairs(VB._pendingBlizzHide) do
                if frame then
                    frame:ClearAllPoints()
                    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 0)
                    frame:SetAlpha(0)
                    frame:Hide()
                end
            end
            VB._pendingBlizzHide = nil
        end
    end)
end

----------------------------------------------------------------------
-- Settings popup panel — toggles for auto-sell, auto-repair, guild repair
----------------------------------------------------------------------
local settingsFrame
function VB:ToggleSettings(parent)
    if settingsFrame and settingsFrame:IsShown() then
        settingsFrame:Hide()
        return
    end
    if not settingsFrame then
        local f = CreateFrame("Frame", "VoidBagsSettings", parent or UIParent, "BackdropTemplate")
        f:SetSize(300, 300)
        f:SetFrameStrata("DIALOG")
        VB:CreateBackdrop(f, "main")

        local title = f:CreateFontString(nil, "OVERLAY")
        VB:SetFont(title, 12, "OUTLINE")
        title:SetPoint("TOP", 0, -8)
        title:SetTextColor(0, 0.78, 1)
        title:SetText("VoidBags Settings")

        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetSize(22, 22)
        close:SetPoint("TOPRIGHT", 0, 0)
        close:SetScript("OnClick", function() f:Hide() end)

        -- Helper to make a checkbox + label row
        local function MakeToggle(yOffset, configKey, labelText, tooltip)
            local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
            cb:SetPoint("TOPLEFT", 12, yOffset)
            cb:SetSize(22, 22)
            cb:SetChecked(VB:GetConfig(configKey))
            cb:SetScript("OnClick", function(self)
                VoidBagsDB.config[configKey] = self:GetChecked()
                print(VB.C_CYAN .. "[VoidBags]|r " .. labelText .. " " ..
                    (self:GetChecked() and "|cff30ff30on|r" or "|cffff4040off|r"))
            end)
            local lbl = f:CreateFontString(nil, "OVERLAY")
            VB:SetFont(lbl, 11, "")
            lbl:SetPoint("LEFT", cb, "RIGHT", 4, 0)
            lbl:SetText(labelText)
            if tooltip then
                cb:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(labelText, 0, 0.78, 1)
                    GameTooltip:AddLine(tooltip, 0.85, 0.85, 0.85, true)
                    GameTooltip:Show()
                end)
                cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            return cb
        end

        f._cbAutoSell = MakeToggle(-32, "autoSellJunk", "Auto-sell junk at vendor",
            "Sell grey-quality items automatically when a vendor opens.")
        f._cbAutoRepair = MakeToggle(-58, "autoRepair", "Auto-repair gear at vendor",
            "Repair all gear automatically when you visit a repair vendor.")
        f._cbGuildRepair = MakeToggle(-84, "useGuildRepair", "Use guild bank for repairs",
            "Try guild bank funds first; fall back to your gold if unavailable.")

        -- Repair cap input
        local capLbl = f:CreateFontString(nil, "OVERLAY")
        VB:SetFont(capLbl, 10, "")
        capLbl:SetPoint("TOPLEFT", 14, -114)
        capLbl:SetText(VB.C_DIM .. "Personal repair cap (gold, 0=none):|r")

        local capBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        capBox:SetSize(60, 18)
        capBox:SetPoint("TOPLEFT", 16, -130)
        capBox:SetAutoFocus(false)
        capBox:SetNumeric(true)
        capBox:SetText(tostring(VB:GetConfig("repairCostCap") or 0))
        capBox:SetScript("OnEnterPressed", function(self)
            local v = tonumber(self:GetText()) or 0
            VoidBagsDB.config.repairCostCap = v
            print(VB.C_CYAN .. "[VoidBags]|r Repair cap = " .. v .. "g (0 = no cap)")
            self:ClearFocus()
        end)
        capBox:SetScript("OnEscapePressed", function(self)
            self:SetText(tostring(VB:GetConfig("repairCostCap") or 0))
            self:ClearFocus()
        end)

        -- Item-marker legend — explains the little letters drawn on bag slots
        -- so users know what L / C / T / ^ / $ mean. Marker colors mirror the
        -- actual in-bag markers (green) so the legend reads at a glance.
        local legendHdr = f:CreateFontString(nil, "OVERLAY")
        VB:SetFont(legendHdr, 11, "OUTLINE")
        legendHdr:SetPoint("TOPLEFT", 14, -156)
        legendHdr:SetTextColor(0, 0.78, 1)
        legendHdr:SetText("Item markers")

        -- { letter (already colored), meaning }. Descriptions kept short enough
        -- to fit one line in the widened panel; word-wrap is off so a row can
        -- never spill into the one below it.
        local legend = {
            { "|cff00ff00L|r", "Learnable — appearance / recipe / mount / pet / toy" },
            { "|cff00ff00C|r", "Craftable — mat for a profession you know" },
            { "|cff00ff00T|r", "Trash — vendor junk, sell for gold" },
            { "|cff00ff00^|r", "Upgrade — higher item level than equipped" },
            { "|cff00ff00$|r", "Value — worth more on the Auction House than vendor" },
        }
        local rowY = -174
        for _, row in ipairs(legend) do
            local key = f:CreateFontString(nil, "OVERLAY")
            VB:SetFont(key, 11, "OUTLINE")
            key:SetPoint("TOPLEFT", 16, rowY)
            key:SetWidth(12)
            key:SetJustifyH("LEFT")
            key:SetText(row[1])

            local desc = f:CreateFontString(nil, "OVERLAY")
            VB:SetFont(desc, 9, "")
            desc:SetPoint("LEFT", key, "RIGHT", 6, 0)
            desc:SetJustifyH("LEFT")
            desc:SetWordWrap(false)
            desc:SetTextColor(0.82, 0.82, 0.82)
            desc:SetText(row[2])

            rowY = rowY - 18
        end

        -- Blizzard's own bags instead (2026-11-25): kept across sessions, under the legend
        f._cbBlizz = MakeToggle(rowY - 6, "useBlizzardBags", "Use Blizzard's bags instead",
            "Turn VoidBags' bag window off and use the game's own bags (kept after a reload). The bank, Swap Gear, " ..
            "gold per hour and the item markers in tooltips keep working. This window goes away with VoidBags' bags: " ..
            "turn it back off in the Void hub's quick box (left-click the hub button), then /reload.")
        f._cbBlizz:SetScript("OnClick", function(self) VB:UseBlizzardBags(self:GetChecked()) end)
        f:SetHeight(f:GetHeight() + 30)
        -- (CurseForge comment, 2026-12-07)
        f._cbCharOpen = MakeToggle(rowY - 32, "openWithCharacter", "Open with the character window",
            "Your bags open when you open the character window (C), and close with it. Bags you already had open stay open.")
        f:SetHeight(f:GetHeight() + 26)

        -- Manual action buttons
        local repairBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
        repairBtn:SetSize(80, 22)
        repairBtn:SetPoint("BOTTOMLEFT", 12, 12)
        VB:CreateBackdrop(repairBtn, "section")
        local rT = repairBtn:CreateFontString(nil, "OVERLAY")
        VB:SetFont(rT, 11, "")
        rT:SetPoint("CENTER")
        rT:SetText("Repair Now")
        repairBtn:SetScript("OnClick", function() VB:DoAutoRepair() end)

        local sellBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
        sellBtn:SetSize(80, 22)
        sellBtn:SetPoint("LEFT", repairBtn, "RIGHT", 6, 0)
        VB:CreateBackdrop(sellBtn, "section")
        local sT = sellBtn:CreateFontString(nil, "OVERLAY")
        VB:SetFont(sT, 11, "")
        sT:SetPoint("CENTER")
        sT:SetText("Sell Junk")
        sellBtn:SetScript("OnClick", function() VB:DoSellJunk() end)

        settingsFrame = f
    end
    -- Sync checkbox states (in case toggled via slash)
    if settingsFrame._cbAutoSell then settingsFrame._cbAutoSell:SetChecked(VB:GetConfig("autoSellJunk")) end
    if settingsFrame._cbAutoRepair then settingsFrame._cbAutoRepair:SetChecked(VB:GetConfig("autoRepair")) end
    if settingsFrame._cbGuildRepair then settingsFrame._cbGuildRepair:SetChecked(VB:GetConfig("useGuildRepair")) end
    if settingsFrame._cbCharOpen then settingsFrame._cbCharOpen:SetChecked(VB:GetConfig("openWithCharacter")) end

    -- Position next to bag frame. Default opens to the RIGHT of the bag; if the
    -- bag is near the right screen edge that would push the panel off-screen, so
    -- flip it to the LEFT of the bag instead. SetClampedToScreen is a final
    -- safety net (also keeps it on-screen if the user drags the bag mid-open).
    settingsFrame:SetClampedToScreen(true)
    settingsFrame:ClearAllPoints()
    if parent and parent:IsShown() then
        settingsFrame:SetPoint("TOPLEFT", parent, "TOPRIGHT", 6, 0)
        settingsFrame:Show()
        local right = settingsFrame:GetRight()
        local screenRight = UIParent:GetRight()
        if right and screenRight and right > screenRight then
            settingsFrame:ClearAllPoints()
            settingsFrame:SetPoint("TOPRIGHT", parent, "TOPLEFT", -6, 0)
        end
    else
        settingsFrame:SetPoint("CENTER")
        settingsFrame:Show()
    end
end

function VB:ToggleBags()
    -- Toggle off the frame's ACTUAL visible state, not the isOpen flag. The flag can
    -- desync (frame hidden by something other than CloseBags), which would leave the
    -- bag button stuck only-opening. Visible = shown AND not alpha-hidden (combat).
    local visible = bagFrame and bagFrame:IsShown() and (bagFrame:GetAlpha() or 0) > 0.5
    if visible then
        VB:CloseBags()
    else
        VB:OpenBags()
    end
end

-- The screen changed under an open window (resolution, the game moved to another monitor, UI scale): fit it again
local fitEv = CreateFrame("Frame")
fitEv:RegisterEvent("DISPLAY_SIZE_CHANGED")
fitEv:RegisterEvent("UI_SCALE_CHANGED")
fitEv:RegisterEvent("PLAYER_REGEN_ENABLED")   -- a fit that combat put off
fitEv:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        VB.ShiftMoveStop()   -- a Shift+drag the fight interrupted
        if not VB._fitAfterCombat then return end
        VB._fitAfterCombat = nil
    end
    C_Timer.After(0.2, function()   -- the new size settles first
        if bagFrame and bagFrame:IsShown() then VB.FitToScreen(bagFrame) end
        local bank = _G.VoidBagsBankFrame
        if bank and bank:IsShown() then VB.FitToScreen(bank) end
    end)
end)

-- Open with the character window (CurseForge comment, 2026-12-07: "can I open my bag with my character page"): a
-- setting, off by default. Bags opened this way close with the character window; bags you had open stay open.
local charOpened
local function bagsVisible() return bagFrame and bagFrame:IsShown() and (bagFrame:GetAlpha() or 0) > 0.5 end
function VB:CharacterShown()
    if not VB:GetConfig("openWithCharacter") or VB._useBlizzardBags or bagsVisible() then return end
    charOpened = true
    VB:OpenBags()
end
function VB:CharacterHidden()
    if not charOpened then return end
    charOpened = nil
    VB._openAfterCombat = nil   -- opened in a fight, closed before it ended: don't open after it (Sol 12-07)
    if bagsVisible() then VB:CloseBags() end
end
hooksecurefunc(VB, "CloseBags", function() charOpened = nil end)   -- closed some other way: not ours any more
local charEv = CreateFrame("Frame")
charEv:RegisterEvent("PLAYER_LOGIN")
charEv:SetScript("OnEvent", function()
    local cf = _G.CharacterFrame
    if not cf or cf._vbOpenHooked then return end
    cf._vbOpenHooked = true
    cf:HookScript("OnShow", function() VB:CharacterShown() end)
    cf:HookScript("OnHide", function() VB:CharacterHidden() end)
end)

----------------------------------------------------------------------
-- Debounced refresh (combat-safe).
-- `pendingRefresh` is hoisted to the top of the file so OpenBags/CloseBags
-- and the PLAYER_REGEN_ENABLED handler can all see the same upvalue.
----------------------------------------------------------------------
local function DebouncedRefresh()
    if refreshTimer then refreshTimer:Cancel() end
    refreshTimer = C_Timer.NewTimer(0.1, function()
        if InCombatLockdown() then
            -- No re-layout in combat (secure buttons); update contents in place.
            pendingRefresh = true
            if isOpen then RefreshButtonsInPlace() end
            return
        end
        if isOpen then
            LayoutBags()
        end
    end)
end

-- Toggle "protected" (P) on an item: never marked T/Junk, never auto-sold.
-- Shared by Alt+Right-click on a bag slot and /vb protect.
-- Developer self-test (2026-11-10): every item in your bags with whether it's kept as a tool / class item,
-- why, and the category it lands in, saved to VoidBagsDB.toolTest (/run VoidBags:ToolSelfTest(), then /reload).
function VB:ToolSelfTest()
    local out = { class = select(2, UnitClass("player")), profs = {}, items = {} }
    local list = { GetProfessions() }
    for i = 1, 5 do
        if list[i] then out.profs[#out.profs + 1] = (GetProfessionInfo(list[i])) end
    end
    for _, bag in ipairs(ALL_BAGS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not VoidLib.Secrets.IsSecret(info.itemID) then
                local ok, cat = pcall(VB.CategorizeItem, VB, bag, slot)
                -- needed: the KIND is needed; kept: THIS copy is the one kept (one per kind; stackables all)
                out.items[#out.items + 1] = ("%d %s | needed: %s | kept: %s | %s"):format(info.itemID,
                    C_Item.GetItemNameByID(info.itemID) or "?", tostring(VB.ToolNeeded and VB.ToolNeeded(info.itemID)),
                    tostring(VB.ToolKept and VB.ToolKept(bag, slot)), ok and tostring(cat) or "error")
            end
        end
    end
    VoidBagsDB.toolTest = out
    print(VB.C_CYAN .. "[VoidBags]|r tool self-test saved (" .. #out.items .. " items); /reload to write it.")
end

function VB:ToggleProtect(itemID)
    if not itemID then return end
    VoidBagsDB.protected = VoidBagsDB.protected or {}
    local name = C_Item.GetItemNameByID(itemID) or "item"
    if VoidBagsDB.protected[itemID] then
        VoidBagsDB.protected[itemID] = nil
        print(VB.C_CYAN .. "[VoidBags]|r Unprotected: " .. name)
    else
        VoidBagsDB.protected[itemID] = true
        print(VB.C_CYAN .. "[VoidBags]|r Protected: " .. name .. " — will never be marked T or auto-sold.")
    end
    if isOpen then DebouncedRefresh() end
end

----------------------------------------------------------------------
-- Swap Gear: items you put there yourself, per character (VoidBagsCharDB.swap = { [itemID] = true })
----------------------------------------------------------------------
local function SwapList()
    VoidBagsCharDB = VoidBagsCharDB or {}
    VoidBagsCharDB.swap = VoidBagsCharDB.swap or {}
    return VoidBagsCharDB.swap
end

-- Choosing Swap Gear: on, a left-click on an item puts it in or takes it out (nothing is picked up).
-- Not saved: closing the bags ends it.
function VB:SetSwapPick(on)
    local T = VB.GearTabs
    -- choosing happens in the Bags view (every item to click); Done goes back to the Swap Gear tab if you came from it
    if on and T and (VB.bagView or T.cur) then
        VB.swapBackTo = VB.bagView == "swap"
        T:Select(nil)
    elseif not on and VB.swapPick and VB.swapBackTo and T then
        VB.swapBackTo = nil
        VB.swapPick = nil
        T:Select("swap")
    end
    VB.swapPick = on and true or nil
    if bagFrame and bagFrame._swapTxt then
        bagFrame._swapTxt:SetText(VB.swapPick and "|cffffd100Done|r" or "|cff66e6bfSwap|r")
    end
    layoutDirty = true
    if isOpen then LayoutBags() end
end

-- Lay the bags out again (a gear set changed, GearTabs.lua); in combat it waits for combat to end
function VB:RelayoutBags()
    layoutDirty = true
    if isOpen then LayoutBags() end
end

-- Put an item in Swap Gear, or take it out. Nothing moves: the section is only how the bags are shown.
function VB:ToggleSwap(itemID)
    if not itemID or VoidLib.Secrets.IsSecret(itemID) then return end
    local list = SwapList()
    local name = C_Item.GetItemNameByID(itemID) or "item"
    if list[itemID] then
        list[itemID] = nil
        print(VB.C_CYAN .. "[VoidBags]|r Out of Swap Gear: " .. name)
    else
        list[itemID] = true
        print(VB.C_CYAN .. "[VoidBags]|r In Swap Gear: " .. name .. " (kept at the top, never sold)")
    end
    layoutDirty = true
    if isOpen then LayoutBags() end   -- in combat it waits for combat to end by itself
end

----------------------------------------------------------------------
-- Suppress Blizzard's auto-opened ContainerFrame*s
-- Blizzard auto-opens individual bag panels when a Merchant/Mail/Trade/Bank
-- frame opens. VoidBags hooks Show but Blizzard sometimes bypasses Show()
-- by directly setting alpha or calling internal methods. This function
-- forcibly hides ANY ContainerFrame* in _G plus the combined-bags frame,
-- and is called on every relevant event.
----------------------------------------------------------------------
-- Permanent OnShow hook: when ANY Blizzard ContainerFrame tries to Show
-- itself, immediately re-Hide. Survives any internal Blizzard code path
-- (auto-loot, bank tab open, merchant suppression races, etc.) because
-- it's frame-level, not event-driven. OnShow is non-secure so safe to hook.
-- Blizzard's own bags instead of VoidBags (Settings > "Use Blizzard's bags", or /vb default), kept across sessions
-- (2026-11-25, a CurseForge comment: "not being able to ... look at my bags normally"; it used to last one session).
-- On: Blizzard's bags show again at once. Off: VoidBags hides them again after a /reload.
function VB:UseBlizzardBags(on)
    VB._useBlizzardBags = on and true or nil
    if VoidBagsDB and VoidBagsDB.config then VoidBagsDB.config.useBlizzardBags = on and true or false end
    if on then
        if VB.CloseBags then VB:CloseBags() end   -- combat-safe path (the bag frame has secure children)
        for i = 1, 30 do
            local f = _G["ContainerFrame" .. i]
            if f then f:SetAlpha(1); f:EnableMouse(true); f:ClearAllPoints() end
        end
        if ContainerFrameCombinedBags then
            ContainerFrameCombinedBags:SetAlpha(1)
            ContainerFrameCombinedBags:EnableMouse(true)
            ContainerFrameCombinedBags:ClearAllPoints()
            ContainerFrameCombinedBags:SetPoint("BOTTOMRIGHT", -100, 100)
        end
        print(VB.C_CYAN .. "[VoidBags]|r Using Blizzard's bags (kept after a reload). Press B to open. " ..
            "Turn it off in the Void hub's quick box (left-click the hub button) or " .. VB.C_DIM .. "/vb default|r.")
        ToggleBackpack()
    else
        print(VB.C_CYAN .. "[VoidBags]|r Back to VoidBags. Reload to finish: |cffffd700/reload|r")
    end
end

local function _hideOnShow(self)
    if VB._useBlizzardBags then return end   -- /vb default
    self:SetAlpha(0)
    self:EnableMouse(false)
    self:Hide()
end

local function InstallContainerFrameOnShowHooks()
    if ContainerFrameCombinedBags and not ContainerFrameCombinedBags._vbOnShowHooked then
        ContainerFrameCombinedBags._vbOnShowHooked = true
        ContainerFrameCombinedBags:HookScript("OnShow", _hideOnShow)
    end
    for i = 1, 30 do
        local f = _G["ContainerFrame" .. i]
        if f and not f._vbOnShowHooked then
            f._vbOnShowHooked = true
            f:HookScript("OnShow", _hideOnShow)
        end
    end
end

local function SuppressBlizzardBags()
    if VB._useBlizzardBags then return end   -- /vb default
    -- Ensure OnShow hooks are installed (newly-created frames get covered)
    InstallContainerFrameOnShowHooks()
    -- Combined frame
    if ContainerFrameCombinedBags then
        ContainerFrameCombinedBags:SetAlpha(0)
        ContainerFrameCombinedBags:EnableMouse(false)
        ContainerFrameCombinedBags:Hide()
    end
    -- Numbered ContainerFrames (1-13 covers backpack + bags + reagent + bank tabs)
    for i = 1, 30 do
        local f = _G["ContainerFrame" .. i]
        if f then
            f:SetAlpha(0)
            f:EnableMouse(false)
            f:Hide()
        end
    end
    -- Repeat after the next frame in case Blizzard re-shows them
    C_Timer.After(0, function()
        if ContainerFrameCombinedBags then ContainerFrameCombinedBags:SetAlpha(0); ContainerFrameCombinedBags:Hide() end
        for i = 1, 30 do
            local f = _G["ContainerFrame" .. i]
            if f then f:SetAlpha(0); f:Hide() end
        end
    end)
end

-- (Watchdog removed — using targeted event-driven suppression only.)
local function StartContainerFrameWatchdog() end

----------------------------------------------------------------------
-- Auto-repair (guild bank first, fall back to personal funds)
-- Stored on VB so settings panel buttons (defined earlier in file) can call it.
----------------------------------------------------------------------
local AutoRepair
function VB:DoAutoRepair() if AutoRepair then AutoRepair() end end
function VB:DoSellJunk() SellJunk(false) end
AutoRepair = function()
    if not MerchantFrame or not MerchantFrame:IsShown() then return end
    if not CanMerchantRepair or not CanMerchantRepair() then return end
    local cost, canRepair = GetRepairAllCost()
    if not canRepair or not cost or cost <= 0 then return end

    -- Try guild bank repair first if enabled
    if VB:GetConfig("useGuildRepair") and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair() then
        -- C_GuildBank.GetWithdrawMoney is the 11.x replacement for the deprecated global.
        local getGuildMoney = (C_GuildBank and C_GuildBank.GetWithdrawMoney) or GetGuildBankWithdrawMoney
        local guildAvail = getGuildMoney and getGuildMoney() or 0
        -- -1 means unlimited (guild leader)
        if guildAvail == -1 or guildAvail >= cost then
            RepairAllItems(true)
            print(VB.C_CYAN .. "[VoidBags]|r Repaired for " .. VB:FormatMoney(cost) ..
                "|r |cff30ff30(guild bank)|r")
            return
        end
    end

    -- Fall back to personal gold
    local cap = VB:GetConfig("repairCostCap") or 0
    if cap > 0 and cost > cap * 10000 then
        print(VB.C_CYAN .. "[VoidBags]|r Repair cost " .. VB:FormatMoney(cost) ..
            " exceeds cap (" .. cap .. "g). Skipping. |cff888888/vb repair|r to override.")
        return
    end
    if GetMoney() < cost then
        print(VB.C_CYAN .. "[VoidBags]|r Cannot afford repair (" .. VB:FormatMoney(cost) .. ").")
        return
    end
    RepairAllItems(false)
    print(VB.C_CYAN .. "[VoidBags]|r Repaired for " .. VB:FormatMoney(cost) .. "|r |cffffd700(personal)|r")
end

----------------------------------------------------------------------
-- Auto-sell junk + auto-repair at vendor
----------------------------------------------------------------------
local function OnMerchantShow()
    if VB:GetConfig("autoRepair") then
        C_Timer.After(0.2, AutoRepair)
    end
    if VB:GetConfig("autoSellJunk") then
        C_Timer.After(0.5, SellJunk)
    end
end

----------------------------------------------------------------------
-- Event handler
----------------------------------------------------------------------
local ef = CreateFrame("Frame")
ef:RegisterEvent("ADDON_LOADED")
ef:RegisterEvent("BAG_UPDATE")
ef:RegisterEvent("BAG_UPDATE_DELAYED")
-- the quest "!" goes away once you take the quest (and comes back if you abandon it)
pcall(ef.RegisterEvent, ef, "QUEST_ACCEPTED")
pcall(ef.RegisterEvent, ef, "QUEST_REMOVED")
ef:RegisterEvent("ITEM_LOCK_CHANGED")
ef:RegisterEvent("BAG_UPDATE_COOLDOWN")
ef:RegisterEvent("PLAYER_MONEY")
ef:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
ef:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ef:RegisterEvent("MERCHANT_SHOW")
ef:RegisterEvent("MERCHANT_CLOSED")
ef:RegisterEvent("MAIL_SHOW")
ef:RegisterEvent("MAIL_CLOSED")
ef:RegisterEvent("TRADE_SHOW")
ef:RegisterEvent("TRADE_CLOSED")
ef:RegisterEvent("BANKFRAME_OPENED")
ef:RegisterEvent("BANKFRAME_CLOSED")
ef:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
ef:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
ef:RegisterEvent("PLAYER_ENTERING_WORLD")
ef:RegisterEvent("PLAYER_REGEN_ENABLED")
ef:RegisterEvent("GET_ITEM_INFO_RECEIVED")

ef:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == "VoidBags" then
        VB:InitDB()
        VB:UpdateProfessions()

        -- Hook every Blizzard bag-toggle entry point. Pressing B triggers
        -- BACKPACKTOGGLE → ToggleBackpack(), which often internally also
        -- invokes OpenAllBags / OpenBackpack as part of Blizzard's combined-
        -- bags chain. That cascade fires multiple of our hooks in a single
        -- keystroke, and a naive `hooking` boolean reset between hooks lets
        -- the state flip twice (open then close) — net result B "does
        -- nothing." We collapse cascades with a deferred "intent" applied
        -- on the next frame: the LAST intent wins, which matches what the
        -- user actually pressed.
        local pendingOp, pendingTimer = nil, nil
        local function applyPending()
            pendingTimer = nil
            local op = pendingOp
            pendingOp = nil
            dbg("applyPending FIRE op=%s", tostring(op))
            if     op == "toggle" then VB:ToggleBags()
            elseif op == "open"   then VB:OpenBags()
            elseif op == "close"  then VB:CloseBags()
            end
        end
        local function scheduleOp(op, src)
            if VB._useBlizzardBags then return end   -- /vb default: Blizzard's bags handle B
            VB:Trace("hook " .. tostring(src) .. " -> " .. op .. " (pending=" .. tostring(pendingOp) .. ")")
            dbg("hook %s -> queue %s (was=%s)", tostring(src), op, tostring(pendingOp))
            -- Precedence, NOT recency. Pressing B / clicking the bag button fires a
            -- "toggle", and Blizzard's ToggleBackpack/ToggleAllBags then internally
            -- ALSO fires OpenAllBags/OpenBackpack in the SAME keystroke. With plain
            -- last-wins, that trailing "open" clobbered the "toggle" -> the bag button
            -- could only ever OPEN, never close (the reported bug). So once a "toggle"
            -- is queued for this cascade it wins; a lone "open"/"close" with no
            -- preceding toggle (e.g. bags auto-opening at a merchant) still applies.
            if pendingOp ~= "toggle" then
                pendingOp = op
            end
            if not pendingTimer and C_Timer and C_Timer.NewTimer then
                pendingTimer = C_Timer.NewTimer(0.01, applyPending)
            end
        end

        -- Blizzard's new-player bag tutorial (Blizzard_Tutorials/BagTutorialUtil:
        -- "Press SHIFT-B to open your bag") checks whether BLIZZARD's bag frames are
        -- all open -- VoidBags keeps those hidden, so it decides "not all open" and
        -- calls ToggleAllBags() itself, which toggled VoidBags straight back shut,
        -- over and over (WoW Forever, 2026-10-20). The NPE "Change Equipment"
        -- tutorial (Blizzard_NewPlayerExperience) does worse: whenever a Blizzard
        -- bag frame "closes" (VoidBags hiding it) it resets via CloseAllBags().
        -- So: a toggle from tutorial code means "open", and a close from tutorial
        -- code is ignored. (Both call through TutorialHelper -- "Tutorial" is in
        -- every one of those file paths.)
        local function fromTutorial()
            local ok, s = pcall(debugstack, 2, 12, 0)
            return ok and type(s) == "string" and s:find("Tutorial", 1, true) ~= nil
        end
        local function toggleOp(src)
            if fromTutorial() then scheduleOp("open", src .. "(tutorial)")
            else scheduleOp("toggle", src) end
        end
        local function closeOp(src)
            if fromTutorial() then VB:Trace("IGNORED " .. src .. " (tutorial)") return end
            scheduleOp("close", src)
        end

        hooksecurefunc("ToggleAllBags",  function() toggleOp("ToggleAllBags") end)
        hooksecurefunc("OpenAllBags",    function() scheduleOp("open",   "OpenAllBags")    end)
        hooksecurefunc("CloseAllBags",   function() closeOp("CloseAllBags") end)
        if ToggleBackpack then hooksecurefunc("ToggleBackpack", function() toggleOp("ToggleBackpack") end) end
        if OpenBackpack   then hooksecurefunc("OpenBackpack",   function() scheduleOp("open",   "OpenBackpack")   end) end
        if CloseBackpack  then hooksecurefunc("CloseBackpack",  function() closeOp("CloseBackpack") end) end
        -- Normal-clicking ANY bag slot (backpack, held bags, AND the reagent bag)
        -- calls ToggleBag(id) — NOT ToggleAllBags (that's the Shift-click path).
        -- Held bags then internally hit OpenBackpack (our "open" hook) so they only
        -- ever opened; the reagent bag hits no hooked function so it never opened.
        -- Routing ToggleBag through "toggle" makes every bag slot toggle VoidBags.
        if ToggleBag then hooksecurefunc("ToggleBag", function() toggleOp("ToggleBag") end) end

        -- Hide Blizzard bags — combat-safe.
        -- In combat we can only touch unprotected attrs (alpha, mouse).
        -- ClearAllPoints/SetPoint/Hide on a ContainerFrame (which contains
        -- SecureActionButtonTemplate item buttons) trigger ADDON_ACTION_BLOCKED
        -- = "Cannot change equipment status while in combat".
        local function HideBlizzBag(frame)
            if not frame then return end
            -- "Use Blizzard's bags" on: leave them as they are (this first hide ran regardless and left them at
            -- alpha 0 off-screen after a reload; found on the laptop 2026-11-25). The Show hook below still goes in,
            -- and it checks the setting too.
            if not VB._useBlizzardBags then
                frame:SetAlpha(0)
                frame:EnableMouse(false)
                if not InCombatLockdown() then
                    frame:ClearAllPoints()
                    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 0)
                    frame:Hide()
                end
            end
            if not frame._voidHooked then
                hooksecurefunc(frame, "Show", function(self)
                    if VB._useBlizzardBags then return end   -- /vb default
                    -- ALWAYS safe: alpha + mouse-off
                    self:SetAlpha(0)
                    self:EnableMouse(false)
                    -- COMBAT-PROTECTED: position changes + Hide. Skip in combat;
                    -- run them on PLAYER_REGEN_ENABLED instead.
                    if InCombatLockdown() then
                        VB._pendingBlizzHide = VB._pendingBlizzHide or {}
                        VB._pendingBlizzHide[self] = true
                        return
                    end
                    self:ClearAllPoints()
                    self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 0)
                    C_Timer.After(0, function()
                        if InCombatLockdown() then
                            VB._pendingBlizzHide = VB._pendingBlizzHide or {}
                            VB._pendingBlizzHide[self] = true
                            return
                        end
                        self:SetAlpha(0)
                        self:Hide()
                    end)
                end)
                frame._voidHooked = true
            end
        end
        HideBlizzBag(ContainerFrameCombinedBags)
        for i = 1, 30 do
            HideBlizzBag(_G["ContainerFrame" .. i])
        end

        -- Start the watchdog ticker — it'll continuously suppress any
        -- ContainerFrame that becomes visible from any auto-open path.
        StartContainerFrameWatchdog()

        return
    end

    if event == "BAG_UPDATE" or event == "BAG_UPDATE_DELAYED" or event == "ITEM_LOCK_CHANGED"
       or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
        DebouncedRefresh()
        return
    end

    if event == "BAG_UPDATE_COOLDOWN" then
        if isOpen then RefreshButtonCooldowns() end
        return
    end

    -- An item that was still loading when the bags were laid out has arrived:
    -- re-sort so it moves out of the placeholder spot. Only items the bags asked
    -- for (VB:WaitForItem) count: other addons load thousands (an AH scan) and
    -- each one used to redraw the bags. The 0.1 s debounce folds the burst after a
    -- loading screen into one layout.
    if event == "GET_ITEM_INFO_RECEIVED" then
        local itemID = arg1
        if itemID and VB._waitingFor and VB._waitingFor[itemID] then
            VB._waitingFor[itemID] = nil
            if isOpen then DebouncedRefresh() end
        end
        return
    end

    if event == "PLAYER_MONEY" then
        if goldText and isOpen then
            goldText:SetText(VB:FormatMoneyFull(GetMoney()))
        end
        return
    end

    if event == "CURRENCY_DISPLAY_UPDATE" then
        InvalidateCurrenciesFor(arg1)
        if isOpen then UpdateCurrencyText() end
        return
    end

    if event == "PLAYER_EQUIPMENT_CHANGED" then
        DebouncedRefresh()
        return
    end

    if event == "PLAYER_REGEN_ENABLED" then
        -- Combat ended — process any pending refresh
        if pendingRefresh and isOpen then
            pendingRefresh = false
            LayoutBags()
        end
        return
    end

    if event == "MERCHANT_SHOW" then
        OnMerchantShow()
        SuppressBlizzardBags()
        return
    end

    if event == "MAIL_SHOW" or event == "TRADE_SHOW" or event == "BANKFRAME_OPENED" then
        SuppressBlizzardBags()
        return
    end

    -- PLAYER_INTERACTION_MANAGER_FRAME_SHOW fires for EVERY NPC interaction
    -- (merchant, banker, trainer, mailbox, auction house, transmog, ...).
    -- Filter to only the ones that should suppress bags. Without this filter
    -- we were calling SuppressBlizzardBags on trainer/quest/gossip too.
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        local IT = Enum.PlayerInteractionType
        if arg1 == IT.Banker or arg1 == IT.Merchant or arg1 == IT.MailInfo
           or arg1 == IT.TradePartner or arg1 == IT.GuildBanker
           or arg1 == IT.AuctionHouse or arg1 == IT.VoidStorageBanker then
            SuppressBlizzardBags()
        end
        return
    end

    if event == "MERCHANT_CLOSED" or event == "MAIL_CLOSED" or event == "TRADE_CLOSED"
       or event == "BANKFRAME_CLOSED" then
        -- Suppress again on close — Blizzard sometimes re-opens bags during the close transition
        SuppressBlizzardBags()
        return
    end

    -- Modern (TWW+) bank-close path. BANKFRAME_CLOSED is being phased out;
    -- PLAYER_INTERACTION_MANAGER_FRAME_HIDE with Enum.PlayerInteractionType.Banker
    -- is the canonical close signal for the unified banking flow.
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        local IT = Enum.PlayerInteractionType
        if arg1 == IT.Banker or arg1 == IT.Merchant or arg1 == IT.MailInfo
           or arg1 == IT.TradePartner or arg1 == IT.GuildBanker
           or arg1 == IT.AuctionHouse or arg1 == IT.VoidStorageBanker then
            SuppressBlizzardBags()
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        -- Install ContainerFrame OnShow hooks RIGHT NOW so ghost bags
        -- can never appear, even briefly. Called again on every event
        -- via SuppressBlizzardBags to catch newly-created frames (e.g.
        -- bank tabs that only exist after BANKFRAME_OPENED).
        InstallContainerFrameOnShowHooks()
        VB:UpdateProfessions()
        VB:CheckTutorial()
        C_Timer.After(2, function()
            if VoidBagsDB then VB:SnapshotInventory() end
        end)
        return
    end
end)

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
SLASH_VOIDBAGS1 = "/vb"
SLASH_VOIDBAGS2 = "/voidbags"
SlashCmdList["VOIDBAGS"] = function(msg)
    msg = (msg or ""):lower():trim()

    if msg == "" or msg == "toggle" then
        VB:ToggleBags()
        return
    end

    if msg == "reset" then
        if InCombatLockdown() then   -- bagFrame has secure children: no move/resize in combat
            print(VB.C_CYAN .. "[VoidBags]|r Can't reset during combat.")
            return
        end
        VoidBagsDB.config.position = nil
        VoidBagsDB.config.size = nil
        VoidBagsDB.config.bankPosition = nil
        VoidBagsDB.config.bankSize = nil
        VoidBagsDB.config.guildPosition = nil
        if VoidBagsDB.positions then VoidBagsDB.positions.bankView = nil end
        if bagFrame then
            bagFrame:ClearAllPoints()
            bagFrame:SetPoint("RIGHT", UIParent, "RIGHT", -20, 0)
            bagFrame:SetSize(520, 600)
            layoutDirty = true
            if isOpen then LayoutBags() end
        end
        print(VB.C_CYAN .. "[VoidBags]|r Position and size reset.")
        return
    end

    if msg == "sell" then
        SellJunk()
        return
    end

    if msg == "income" and VB.Income then   -- the income box on/off (also: click the gold in the bag window)
        VB.Income:SetShown(not VB.Income:Shown())
        return
    end

    if msg == "repair" then
        AutoRepair()
        return
    end

    if msg == "autorepair" then
        VoidBagsDB.config.autoRepair = not VB:GetConfig("autoRepair")
        print(VB.C_CYAN .. "[VoidBags]|r Auto-repair " ..
            (VB:GetConfig("autoRepair") and "|cff30ff30enabled|r" or "|cffff4040disabled|r"))
        return
    end

    if msg == "guildrepair" then
        VoidBagsDB.config.useGuildRepair = not VB:GetConfig("useGuildRepair")
        print(VB.C_CYAN .. "[VoidBags]|r Guild-bank repair " ..
            (VB:GetConfig("useGuildRepair") and "|cff30ff30enabled|r" or "|cffff4040disabled|r (personal funds only)"))
        return
    end

    if msg == "autosell" then
        VoidBagsDB.config.autoSellJunk = not VB:GetConfig("autoSellJunk")
        print(VB.C_CYAN .. "[VoidBags]|r Auto-sell junk " ..
            (VB:GetConfig("autoSellJunk") and "|cff30ff30enabled|r" or "|cffff4040disabled|r"))
        return
    end

    if msg == "default" or msg == "blizz" then
        -- Swap to Blizzard's default bag UI (kept now: the same as Settings > "Use Blizzard's bags").
        VB:UseBlizzardBags(not VB._useBlizzardBags)
        return
    end
    if msg == "hideghost" or msg == "killbags" then
        -- Force-hide every Blizzard ContainerFrame right now (no reload needed).
        local n = 0
        for i = 1, 30 do
            local f = _G["ContainerFrame" .. i]
            if f then
                f:SetAlpha(0)
                f:EnableMouse(false)
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 0)
                f:Hide()
                if f.IsShown and not f:IsShown() then n = n + 1 end
            end
        end
        if ContainerFrameCombinedBags then
            ContainerFrameCombinedBags:SetAlpha(0)
            ContainerFrameCombinedBags:EnableMouse(false)
            ContainerFrameCombinedBags:ClearAllPoints()
            ContainerFrameCombinedBags:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 0)
            ContainerFrameCombinedBags:Hide()
        end
        print(VB.C_CYAN .. "[VoidBags]|r Force-hid " .. n .. " ContainerFrames + Combined.")
        return
    end

    if msg == "bankdebug" then
        VB._bankClickDebug = not VB._bankClickDebug
        print(VB.C_CYAN .. "[VoidBags]|r Bank click debug " ..
            (VB._bankClickDebug and "|cff30ff30ON|r — click items in the bank" or "|cffff4040off|r"))
        return
    end

    if msg == "diag" or msg == "ghost" then
        -- Diagnostic: dump every visible top-level frame on the right half of
        -- the screen. Run this WITH THE GHOST BAG VISIBLE to find what it is.
        local lines = {}
        local function L(s) lines[#lines+1] = s end
        local screenW = GetScreenWidth() or 1920
        local rightThreshold = screenW * 0.5  -- right half of screen
        L("=== VoidBags Ghost-Bag Diagnostic ===")
        L(string.format("Screen width: %.0f, scanning frames with Left > %.0f", screenW, rightThreshold))
        L("")

        L("--- All ContainerFrame* in _G (visible AND hidden) ---")
        for i = 1, 30 do
            local f = _G["ContainerFrame" .. i]
            if f then
                L(string.format("  ContainerFrame%d shown=%s alpha=%.2f size=%.0fx%.0f left=%s",
                    i, tostring(f:IsShown()), f:GetAlpha() or 0,
                    f:GetWidth() or 0, f:GetHeight() or 0,
                    tostring(f:GetLeft())))
            end
        end
        if ContainerFrameCombinedBags then
            L(string.format("  ContainerFrameCombinedBags shown=%s alpha=%.2f left=%s",
                tostring(ContainerFrameCombinedBags:IsShown()),
                ContainerFrameCombinedBags:GetAlpha() or 0,
                tostring(ContainerFrameCombinedBags:GetLeft())))
        end
        L("")

        L("--- Visible frames on right half (recursive 2 levels) ---")
        local count = 0
        local function ScanChildren(parent, depth)
            local ok, kids = pcall(function() return { parent:GetChildren() } end)
            if not ok then return end
            for _, frame in ipairs(kids) do
                if type(frame) == "table" and frame.IsShown then
                    local okShown, shown = pcall(frame.IsShown, frame)
                    if okShown and shown then
                        local left = frame.GetLeft and frame:GetLeft()
                        local alpha = (frame.GetAlpha and frame:GetAlpha()) or 0
                        if left and left > rightThreshold and alpha > 0.1 then
                            local name = (frame.GetName and frame:GetName()) or "(unnamed)"
                            local w, h = frame:GetSize()
                            if (w or 0) > 30 and (h or 0) > 30 then
                                count = count + 1
                                L(string.format("%s%s | left=%.0f top=%.0f size=%.0fx%.0f alpha=%.2f",
                                    string.rep("  ", depth + 1), name, left,
                                    frame:GetTop() or 0, w, h, alpha))
                            end
                            if depth < 2 then ScanChildren(frame, depth + 1) end
                        end
                    end
                end
            end
        end
        ScanChildren(UIParent, 0)
        L("")
        L(string.format("Total visible frames on right: %d", count))
        L("")
        L("If you see UNNAMED frames here, they're probably the ghost bag.")
        L("Note any frames that look bag-shaped (small + tall/skinny strips).")

        local Angler = _G.VoidFisher and _G.VoidFisher._modules and _G.VoidFisher._modules.Angler
        if Angler and Angler.ShowPopup then
            Angler:ShowPopup("VoidBags Ghost Diag", table.concat(lines, "\n"))
        else
            for _, l in ipairs(lines) do print(l) end
        end
        return
    end

    if msg:find("^threshold") then
        local val = tonumber(msg:match("threshold%s+(%d+)"))
        if val then
            VoidBagsDB.config.ahThresholdFloor = val
            print(VB.C_CYAN .. "[VoidBags]|r AH threshold set to " .. val .. "g")
        else
            print(VB.C_CYAN .. "[VoidBags]|r Current AH threshold: " .. (VB:GetConfig("ahThresholdFloor") or 50) .. "g. Usage: /vb threshold 200")
        end
        return
    end

    -- /vb override <itemID> <category>  → forces an item into a specific category
    -- /vb override <itemID> clear        → removes the override
    -- /vb override list                  → lists all current overrides
    if msg:find("^override") then
        VoidBagsDB.itemOverrides = VoidBagsDB.itemOverrides or {}
        local rest = msg:match("override%s+(.+)") or ""
        if rest == "" or rest == "list" then
            local count = 0
            print(VB.C_CYAN .. "[VoidBags]|r Item overrides:")
            for id, cat in pairs(VoidBagsDB.itemOverrides) do
                count = count + 1
                local name = C_Item.GetItemNameByID(id) or ("itemID " .. id)
                print("  " .. id .. " → " .. cat .. "  " .. VB.C_DIM .. "(" .. name .. ")|r")
            end
            if count == 0 then
                print("  " .. VB.C_DIM .. "(none)|r")
            end
            print(VB.C_DIM .. "Usage: /vb override <itemID> <Category>  |  /vb override <itemID> clear|r")
            print(VB.C_DIM .. "Categories: Equipment, Flasks, Potions, Food, Consumables, AlchemyMats, CookingMats, JewelcraftingMats, MyProfMats, SellableReagents, Junk, Misc, QuestItems, Keys|r")
            return
        end
        local id, cat = rest:match("(%d+)%s+(.+)")
        if not id then
            print(VB.C_CYAN .. "[VoidBags]|r Usage: /vb override <itemID> <Category>")
            return
        end
        id = tonumber(id)
        -- msg was lowercased above; map back to the real (case-sensitive) category key.
        for key in pairs(VB.CATEGORIES) do
            if key:lower() == cat then cat = key; break end
        end
        if cat == "clear" or cat == "remove" or cat == "none" then
            VoidBagsDB.itemOverrides[id] = nil
            print(VB.C_CYAN .. "[VoidBags]|r Override cleared for itemID " .. id)
        elseif VB.CATEGORIES[cat] then
            VoidBagsDB.itemOverrides[id] = cat
            local name = C_Item.GetItemNameByID(id) or ("itemID " .. id)
            print(VB.C_CYAN .. "[VoidBags]|r " .. name .. " → " .. cat)
        else
            print(VB.C_CYAN .. "[VoidBags]|r Unknown category '" .. cat .. "'. Valid: " ..
                "Equipment, Flasks, Potions, Food, Consumables, AlchemyMats, CookingMats, JewelcraftingMats, MyProfMats, SellableReagents, Junk, Misc")
        end
        -- Force a re-layout so the change reflects immediately
        layoutDirty = true
        if isOpen then DebouncedRefresh() end
        return
    end

    if msg == "search" or msg:find("^search") then
        local term = msg:match("search%s+(.+)")
        if term and term ~= "" then
            local results = VB:SearchAllCharacters(term)
            if #results == 0 then
                print(VB.C_CYAN .. "[VoidBags]|r No matches for '" .. term .. "' on other characters.")
            else
                print(VB.C_CYAN .. "[VoidBags]|r Found on your characters:")
                for _, r in ipairs(results) do
                    local classColor = RAID_CLASS_COLORS[r.class]
                    local cc = classColor and classColor.colorStr or "ffffffff"
                    print("  |c" .. cc .. r.character .. "|r  " .. (r.link or r.name) .. " x" .. r.count)
                end
            end
        else
            print(VB.C_CYAN .. "[VoidBags]|r Usage: /vb search <item name>")
        end
        return
    end

    if msg == "chars" then
        local chars = VB:GetCharacterList()
        if #chars == 0 then
            print(VB.C_CYAN .. "[VoidBags]|r No other characters tracked yet. Log into them to snapshot their bags.")
        else
            print(VB.C_CYAN .. "[VoidBags]|r Tracked characters:")
            for _, c in ipairs(chars) do
                local classColor = RAID_CLASS_COLORS[c.data.class]
                local cc = classColor and classColor.colorStr or "ffffffff"
                local ago = time() - (c.data.timestamp or 0)
                local agoStr = ago < 3600 and (math.floor(ago / 60) .. "m ago") or (math.floor(ago / 3600) .. "h ago")
                print("  |c" .. cc .. c.label .. "|r  ilvl " .. (c.data.ilvl or "?") .. "  " .. VB:FormatMoneyFull(c.data.money or 0) .. "  " .. VB.C_DIM .. agoStr .. "|r")
            end
        end
        return
    end

    if msg == "protect" then
        -- Protect the item currently under the cursor tooltip
        local _, itemLink = GameTooltip:GetItem()
        if itemLink then
            local itemID = C_Item.GetItemInfoInstant(itemLink)
            if itemID then VB:ToggleProtect(itemID) end
        else
            -- Nothing hovered: list what's protected (README: "/vb protect — List protected items").
            -- Item names come from the client cache; ask the server for any missing ones
            -- and print once they arrive instead of showing "item 238373".
            local ids = {}
            for id in pairs(VoidBagsDB.protected or {}) do ids[#ids + 1] = id end
            if #ids == 0 then
                print(VB.C_CYAN .. "[VoidBags]|r No protected items yet.")
                print(VB.C_DIM .. "  Hover an item and type /vb protect to protect or unprotect it.|r")
                return
            end
            local function PrintList()
                local names = {}
                for _, id in ipairs(ids) do
                    names[#names + 1] = C_Item.GetItemNameByID(id) or ("item " .. id)
                end
                table.sort(names)
                print(VB.C_CYAN .. "[VoidBags]|r Protected items (" .. #names .. "): " .. table.concat(names, ", "))
                print(VB.C_DIM .. "  Hover an item and type /vb protect to protect or unprotect it.|r")
            end
            local missing = false
            for _, id in ipairs(ids) do
                if not C_Item.GetItemNameByID(id) then
                    missing = true
                    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
                end
            end
            if missing then C_Timer.After(0.6, PrintList) else PrintList() end
        end
        return
    end

    if msg == "help" then
        print(VB.C_CYAN .. "VoidBags Commands:|r")
        print("  /vb — Toggle bags")
        print("  /vb reset — Reset position/size")
        print("  /vb sell — Sell junk items")
        print("  /vb protect — Toggle protection on hovered item")
        print("  /vb income — Gold-per-hour box on/off (or click the gold in the bag window)")
        print("  /vb threshold <gold> — Set AH value threshold")
        print("  /vb search <name> — Search other characters")
        print("  /vb chars — List tracked characters")
        return
    end

    print(VB.C_CYAN .. "[VoidBags]|r Unknown command. Type /vb help")
end

----------------------------------------------------------------------
-- Keybind support (B key opens bags via backpack functions)
-- Not hooked separately — ToggleAllBags already handles B key
----------------------------------------------------------------------

-- Switches in the Void hub's quick box (left-click the hub; VoidHubBundle.lua)
VoidHubToggles = VoidHubToggles or {}
table.insert(VoidHubToggles, {
    id = "VoidBags.autosell", group = "Bags", label = "Auto-sell junk", order = 1,
    tip = "Sells your grey items when you open a vendor.",
    get = function() return VB:GetConfig("autoSellJunk") end,
    set = function(on) VoidBagsDB.config.autoSellJunk = on and true or false end,
})
table.insert(VoidHubToggles, {
    id = "VoidBags.autorepair", group = "Bags", label = "Auto-repair", order = 2,
    tip = "Repairs your gear when you open a vendor who can.",
    get = function() return VB:GetConfig("autoRepair") end,
    set = function(on) VoidBagsDB.config.autoRepair = on and true or false end,
})
-- The way back without typing: with Blizzard's bags on, VoidBags' bag window (and the settings gear on it) is gone
-- (retail 11-25: the settings panel vanished with the window).
table.insert(VoidHubToggles, {
    id = "VoidBags.blizzbags", group = "Bags", label = "Use Blizzard's bags", order = 3,
    tip = "Show the game's own bags instead of VoidBags' window. Turning it off needs a /reload.",
    get = function() return VB._useBlizzardBags and true or false end,
    set = function(on) VB:UseBlizzardBags(on) end,
})
