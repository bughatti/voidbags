----------------------------------------------------------------------
-- VoidBags: Bank — bank frame, warband bank, cross-char viewer
----------------------------------------------------------------------
local _, ns = ...   -- ns.Move (VoidMove.lua)
local _, VB = ...

local P = VB.palette
local bankFrame
local bankButtons = {}
local bankSections = {}
local bankSectionButtons = {}
local bankIsOpen = false
local warbandTab
local bankRefreshTimer
local blizzBankRevealed = false  -- true only while the player is buying a tab via Blizzard's bank
local hidingBlizzBank = false    -- reentrancy guard for the BankFrame:SetPoint hook
-- The bank's item buttons are secure: no layout / Show / Hide of them (or of
-- bankFrame, their parent) in combat. These defer that work to PLAYER_REGEN_ENABLED.
local bankLayoutPending = false
local bankHidePending = false
local activeBankBagFilter = nil  -- bag-bar filter: bag ID, or nil = show all

-- In-combat close: bankFrame can't be hidden or moved (secure item buttons), so
-- fade it and show its plain (non-secure) click-swallowing overlay -- the same
-- pattern as the bag frame's VisualHide -- so the invisible item buttons can't be
-- clicked. The real Hide happens on PLAYER_REGEN_ENABLED.
local function CombatCloseBank(f)
    f:SetAlpha(0)
    if f._mouseBlocker then f._mouseBlocker:Show() end
    bankHidePending = true
end

----------------------------------------------------------------------
-- Bank bag IDs (Midnight 12.0)
----------------------------------------------------------------------
local BagIndex = Enum.BagIndex
-- TWW+ unified bank: character bank lives entirely in CharacterBankTab_1..6.
-- The legacy main-bank container (BANK_CONTAINER = -1) was removed in 11.0.
-- (Prior code had `Characterbanktab or -2` — lowercase 't' was never a valid
-- enum key, and -2 is unused container space, so it silently iterated 0 slots.)
local BANK_BAG_IDS = {
    BagIndex.CharacterBankTab_1 or 6,
    BagIndex.CharacterBankTab_2 or 7,
    BagIndex.CharacterBankTab_3 or 8,
    BagIndex.CharacterBankTab_4 or 9,
    BagIndex.CharacterBankTab_5 or 10,
    BagIndex.CharacterBankTab_6 or 11,
}
local WARBAND_BAG_IDS = {
    BagIndex.AccountBankTab_1 or 12,
    BagIndex.AccountBankTab_2 or 13,
    BagIndex.AccountBankTab_3 or 14,
    BagIndex.AccountBankTab_4 or 15,
    BagIndex.AccountBankTab_5 or 16,
}

-- The lists above are a FALLBACK. The authoritative container IDs for the tabs
-- you actually own come from C_Bank.FetchPurchasedBankTabData(bankType) -> each
-- entry's .ID. A tab purchased after login can land on a container the static
-- guess doesn't cover, so it read 0 slots and never appeared (even after a
-- /reload). RefreshBankBagIDs rebuilds both lists IN PLACE (wipe+refill keeps the
-- table identity, so every existing reference stays valid) from the real data.
-- If the API returns nothing yet (bank not loaded), the fallback contents remain.
local function RefreshBankBagIDs()
    if not (C_Bank and C_Bank.FetchPurchasedBankTabData) then return end
    local function fill(dst, bankType)
        local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabData, bankType)
        if ok and type(tabs) == "table" and #tabs > 0 then
            local ids = {}
            for _, tab in ipairs(tabs) do
                if tab and tab.ID then ids[#ids + 1] = tab.ID end
            end
            if #ids > 0 then
                wipe(dst)
                for _, id in ipairs(ids) do dst[#dst + 1] = id end
            end
        end
    end
    fill(BANK_BAG_IDS, (Enum.BankType and Enum.BankType.Character) or 0)
    fill(WARBAND_BAG_IDS, (Enum.BankType and Enum.BankType.Account) or 2)
end

----------------------------------------------------------------------
-- Categorize bank items
----------------------------------------------------------------------
local function CategorizeBank(bagList)
    local sorted = {}
    for cat in pairs(VB.CATEGORIES) do
        sorted[cat] = {}
    end

    for _, bag in ipairs(bagList) do
        local numSlots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, numSlots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                local ok, category, markers = pcall(VB.CategorizeItem, VB, bag, slot)
                if ok and category then
                    sorted[category][#sorted[category] + 1] = { bag = bag, slot = slot, markers = markers or {} }
                else
                    sorted["Misc"][#sorted["Misc"] + 1] = { bag = bag, slot = slot, markers = {} }
                end
            end
        end
    end

    return sorted
end

local LayoutBank -- forward declaration

----------------------------------------------------------------------
-- Create bank item button (same pattern as bag buttons)
----------------------------------------------------------------------
local bankBtnCounter = 0
local function CreateBankButton(parent, bag, slot)
    bankBtnCounter = bankBtnCounter + 1
    local size = VB:GetConfig("iconSize")
    local name = "VoidBankBtn" .. bankBtnCounter
    local btn = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    btn:SetSize(size, size)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0, 0.78, 1, 0.5)

    local bg = btn:CreateTexture(nil, "BORDER")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.10, 0.92)
    btn.qualBorder = border

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 1, -1)
    btn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn.count = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.count, 11, "OUTLINE")
    btn.count:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.count:SetJustifyH("RIGHT")

    btn.ilvlText = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.ilvlText, 10, "OUTLINE")
    btn.ilvlText:SetPoint("TOPLEFT", 2, -2)  -- markers moved to top-right instead (see VoidBags.lua)
    btn.ilvlText:SetTextColor(P.text[1], P.text[2], P.text[3])

    btn.learnMark = btn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(btn.learnMark, 12, "OUTLINE")
    btn.learnMark:SetPoint("TOPRIGHT", -2, -1)
    btn.learnMark:SetText("|cff00ff00L|r") --green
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

    -- Recognizable green upgrade arrow (bottom-left), matching the main bag.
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

    btn.cooldown = CreateFrame("Cooldown", name .. "CD", btn, "CooldownFrameTemplate")
    btn.cooldown:SetAllPoints(btn.icon)
    btn.cooldown:SetDrawEdge(false)

    btn.bag = bag
    btn.slot = slot
    btn.hasItem = false

    btn.SplitStack = function(self, amount)
        C_Container.SplitContainerItem(self.bag, self.slot, amount)
    end

    -- Middle-click protection toggle is handled directly in the button's
    -- OnClick HookScript below (no overlay needed). The overlay caused
    -- click-propagation conflicts that blocked left/right clicks.

    -- Click semantics — mirrors VoidBags.lua main bag layout:
    --   Left            = pick up / place           (Lua)
    --   Right           = USE item                  (SECURE macro — required
    --                                                for equipment)
    --   Ctrl+Right      = split stack               (Lua, secure cleared)
    --   Shift+Right     = dress-up preview          (Lua, secure cleared)
    --   Ctrl+Left       = compare                   (Lua via HandleModifiedItemClick)
    --   Middle          = toggle item protection    (Lua)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetAttribute("type2", "macro")
    btn:SetAttribute("macrotext2", "/use " .. bag .. " " .. slot)
    btn:SetAttribute("useOnKeyDown", false)   -- act on release even with "cast on key down" on (see VoidBags.lua)
    btn:SetAttribute("shift-type2", "")
    btn:SetAttribute("ctrl-type2", "")
    btn:SetAttribute("alt-type2", "")

    -- the cursor before the secure /use ran (see VoidBags.lua PreClick: a bind-on-equip /use leaves the item on the
    -- cursor while the game asks to bind it, and dropping it back cancelled that)
    btn:HookScript("PreClick", function(self) self._cursorHad = CursorHasItem() end)
    btn:HookScript("OnClick", function(self, button)
        -- Middle-click: toggle protection
        if button == "MiddleButton" then
            local info = C_Container.GetContainerItemInfo(self.bag, self.slot)
            if info and info.itemID then
                VoidBagsDB.protected = VoidBagsDB.protected or {}
                if VoidBagsDB.protected[info.itemID] then
                    VoidBagsDB.protected[info.itemID] = nil
                    local itemName = C_Item.GetItemNameByID(info.itemID) or "item"
                    print(VB.C_CYAN .. "[VoidBags]|r Unprotected: " .. itemName)
                else
                    VoidBagsDB.protected[info.itemID] = true
                    local itemName = C_Item.GetItemNameByID(info.itemID) or "item"
                    print(VB.C_CYAN .. "[VoidBags]|r Protected: " .. itemName ..
                        " — will never be marked T or auto-sold.")
                end
                if bankIsOpen and bankFrame then
                    C_Timer.After(0.1, function()
                        LayoutBank(bankFrame.activeTab == "warband" and WARBAND_BAG_IDS or BANK_BAG_IDS)
                    end)
                end
            end
            return
        end

        -- the game is asking to bind the item on the cursor (equipping from the bags): back to its slot, never swapped
        -- into the bank (VoidBags.lua bind guard)
        -- (not the plain right-click whose own /use just started that question)
        if VB.BindAsking and VB.BindAsking() and not (button == "RightButton" and not self._cursorHad) then
            VB.BindPutBack("you clicked a bank slot while the game asked to bind it")
            return
        end
        -- Cursor has item → place it (not when a plain right-click's /use put it there)
        if CursorHasItem() and (self._cursorHad or button ~= "RightButton") then
            C_Container.PickupContainerItem(self.bag, self.slot)
            return
        end

        local info = C_Container.GetContainerItemInfo(self.bag, self.slot)
        if not info then return end

        if button == "RightButton" then
            if IsShiftKeyDown() then
                local link = C_Container.GetContainerItemLink(self.bag, self.slot)
                if link then DressUpItemLink(link) end
                return
            end
            if IsControlKeyDown() and (info.stackCount or 0) > 1 then
                if VB.ShowSplitPrompt then
                    if VB.ShowSplitPrompt(info.stackCount, self, "BOTTOMLEFT", "TOPLEFT",
                                           self.bag, self.slot) then
                        return
                    end
                end
            end
            -- Plain right-click handled by secure macro (set via SetAttribute)
            return
        end

        -- Left button: modified clicks (dress-up, compare, chat-link, etc)
        if IsModifiedClick() then
            local link = C_Container.GetContainerItemLink(self.bag, self.slot)
            if link and HandleModifiedItemClick(link) then return end
        end

        C_Container.PickupContainerItem(self.bag, self.slot)
    end)
    btn:SetScript("OnDragStart", function(self)
        -- Shift+drag moves the window, never picks the item up (VoidBags.lua)
        if IsShiftKeyDown() then VB.ShiftMoveStart(bankFrame, "bankPosition") return end
        C_Container.PickupContainerItem(self.bag, self.slot)
    end)
    btn:SetScript("OnDragStop", VB.ShiftMoveStop)
    btn:SetScript("OnReceiveDrag", function(self)
        if VB.ShiftMoveBusy() or not GetCursorInfo() then return end   -- a window move or an empty drag: no drop (VoidBags.lua)
        if VB.BindAsking and VB.BindAsking() then VB.BindPutBack("the game was asking to bind it") return end
        C_Container.PickupContainerItem(self.bag, self.slot)
    end)
    btn:SetScript("OnEnter", function(self)
        VoidTip.Place(self)   -- (beside the bank window, comparisons under it)
        GameTooltip:SetBagItem(self.bag, self.slot)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return btn
end

----------------------------------------------------------------------
-- Update bank button (reuse logic from bags)
----------------------------------------------------------------------
local function UpdateBankButton(btn, bag, slot, markers)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then
        btn.icon:SetTexture(nil)
        btn.count:SetText("")
        btn.ilvlText:SetText("")
        btn.learnMark:Hide()
        btn.craftMark:Hide()
        btn.trashMark:Hide()
        btn.upgradeMark:Hide()
        btn.ahMark:Hide()
        btn.qualBorder:SetColorTexture(0, 0.78, 1, 0.3)
        btn.hasItem = false
        return
    end

    btn.hasItem = true
    btn.icon:SetTexture(info.iconFileID)
    btn.icon:SetDesaturated(info.isLocked)

    if info.stackCount and info.stackCount > 1 then
        btn.count:SetText(info.stackCount)
    else
        btn.count:SetText("")
    end

    local quality = info.quality or 0
    local qc = VB.QUALITY_COLORS[quality]
    if qc and quality > 1 then
        btn.qualBorder:SetColorTexture(qc[1], qc[2], qc[3], 0.8)
    else
        btn.qualBorder:SetColorTexture(0.15, 0.15, 0.15, 1)
    end

    markers = markers or {}

    if markers.ilvl and VB:GetConfig("showItemLevel") then
        btn.ilvlText:SetText(markers.ilvl)
        local qcI = VB.QUALITY_COLORS[quality] or P.text
        btn.ilvlText:SetTextColor(qcI[1], qcI[2], qcI[3])
    else
        btn.ilvlText:SetText("")
    end

    if VB:GetConfig("showMarkers") then
        if markers.learnable then
            btn.learnMark:Show() btn.craftMark:Hide() btn.trashMark:Hide()
        elseif markers.craftable then
            btn.learnMark:Hide() btn.craftMark:Show() btn.trashMark:Hide()
        elseif markers.trash then
            btn.learnMark:Hide() btn.craftMark:Hide() btn.trashMark:Show()
        else
            btn.learnMark:Hide() btn.craftMark:Hide() btn.trashMark:Hide()
        end
        if markers.upgrade then btn.upgradeMark:Show() else btn.upgradeMark:Hide() end
    else
        btn.learnMark:Hide() btn.craftMark:Hide() btn.trashMark:Hide() btn.upgradeMark:Hide()
    end

    if VB:GetConfig("showAHValue") and markers.ahValue then
        btn.ahMark:SetText(VB:FormatMoney(markers.ahValue))
        btn.ahMark:Show()
    else
        btn.ahMark:Hide()
    end
end

----------------------------------------------------------------------
-- Create section header for bank
----------------------------------------------------------------------
local function CreateBankSectionFrame(parent, catKey)
    local catInfo = VB.CATEGORIES[catKey]
    local f = CreateFrame("Frame", nil, parent)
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

    return f
end

----------------------------------------------------------------------
-- Layout bank content — categorized + empty slots
----------------------------------------------------------------------
local function ClearBankButton(btn)
    btn.icon:SetTexture(nil)
    btn.count:SetText("")
    btn.ilvlText:SetText("")
    btn.learnMark:Hide()
    btn.craftMark:Hide()
    btn.trashMark:Hide()
    btn.upgradeMark:Hide()
    btn.ahMark:Hide()
    btn.qualBorder:SetColorTexture(0, 0.78, 1, 0.3)
    btn.hasItem = false
end

-- Set the bank scroll position robustly. SetVerticalScroll alone doesn't update
-- the scrollbar, so when the content height changes UIPanelScrollFrame's
-- OnScrollRangeChanged re-applies the bar's stale value and the view snaps to the
-- bottom. Driving the scrollbar itself (immediately AND again next frame, after
-- the range recalcs) makes the position stick. The bar clamps the value.
local function SetBankScroll(value)
    local scroll = bankFrame and bankFrame.scroll
    if not scroll then return end
    local sb = scroll.ScrollBar
    if not sb and scroll.GetName and scroll:GetName() then
        sb = _G[scroll:GetName() .. "ScrollBar"]
    end
    if sb and sb.SetValue then pcall(sb.SetValue, sb, value) end
    if scroll.SetVerticalScroll then pcall(scroll.SetVerticalScroll, scroll, value) end
end

-- Search filter: dim items whose name doesn't match (empty text = show all).
local function ApplyBankSearch(text)
    if not text or text == "" then
        for _, btns in pairs(bankSectionButtons) do
            for _, btn in ipairs(btns) do
                if btn:IsShown() then
                    btn.icon:SetDesaturated(false)
                    btn:SetAlpha(1)
                end
            end
        end
        for _, sf in pairs(bankSections) do
            if sf:IsShown() then sf:SetAlpha(1) end
        end
        return
    end
    text = text:lower()
    local IF = VB.ItemFind
    local terms = IF and IF.Terms(text)
    for catKey, btns in pairs(bankSectionButtons) do
        local anyMatch = false
        for _, btn in ipairs(btns) do
            if btn:IsShown() and btn.hasItem then
                local link = C_Container.GetContainerItemLink(btn.bag, btn.slot)
                -- Parse name from link to avoid stricter C_Item.GetItemNameByID
                -- signature in 12.0.X — also works for Keystones/dynamic items.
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
        if bankSections[catKey] then
            bankSections[catKey]:SetAlpha(anyMatch and 1 or 0.3)
        end
    end
end

-- Bag-bar filter: dim every item not in `bag` (nil = show all). Buttons live
-- in per-category lists, so walk all of them.
local function ApplyBankBagFilter(bag)
    for _, btns in pairs(bankSectionButtons) do
        for _, btn in ipairs(btns) do
            if btn:IsShown() then
                local on = (bag == nil) or (btn.bag == bag)
                btn:SetAlpha(on and 1 or 0.3)
                btn.icon:SetDesaturated(not on)
            end
        end
    end
end

----------------------------------------------------------------------
-- Materials for your crafters (Warband tab, needs VoidGather): what in your
-- bags another of your characters crafts with (its crafting goals first, then
-- any recipe it knows), with one button to put it all in the warband bank.
-- Once deposited the section clears itself.
----------------------------------------------------------------------
local gatherSection

local function DepositForCrafters()
    local G = _G.VoidGather and VoidGather.Goals
    local list = G and G.ToDeposit and G:ToDeposit()
    if not (list and #list > 0) then return end
    local bankType = (Enum and Enum.BankType and Enum.BankType.Account) or 2
    -- One budget per material: its quality ranks (e.ids) share it.
    local want, matOf = {}, {}   -- material -> how many still to move; itemID -> material
    for _, e in ipairs(list) do
        want[e.id] = (want[e.id] or 0) + e.count
        for _, id in ipairs(e.ids) do matOf[id] = e.id end
    end
    local function carried()
        local n = 0
        for id in pairs(matOf) do n = n + (C_Item.GetItemCount(id) or 0) end
        return n
    end
    -- whole stacks, smallest first, until each material's count is covered
    local stacks = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and matOf[info.itemID] and not info.isLocked then
                local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                if not C_Bank.IsItemAllowedInBankType or C_Bank.IsItemAllowedInBankType(bankType, loc) then
                    stacks[#stacks + 1] = { bag = bag, slot = slot, id = info.itemID, n = info.stackCount or 1 }
                end
            end
        end
    end
    table.sort(stacks, function(a, b) return a.n < b.n end)
    local toMove = {}
    for _, s in ipairs(stacks) do
        local mat = matOf[s.id]
        if want[mat] > 0 then
            want[mat] = want[mat] - s.n
            toMove[#toMove + 1] = s
        end
    end
    if #toMove == 0 then
        print(VB.C_CYAN .. "[VoidBags]|r Nothing to deposit: those materials can't go in the warband bank.")
        return
    end
    local before = carried()
    local idx = 0
    local function MoveNext()
        idx = idx + 1
        if idx > #toMove or not bankIsOpen then
            -- report what actually left the bags (a full warband bank refuses quietly)
            C_Timer.After(0.5, function()
                local moved = before - carried()
                if moved > 0 then
                    print(VB.C_CYAN .. "[VoidBags]|r Deposited " .. moved .. " item" .. (moved == 1 and "" or "s")
                        .. " for your crafters.")
                else
                    print(VB.C_CYAN .. "[VoidBags]|r Nothing was deposited. Is the warband bank full?")
                end
                if bankIsOpen and bankFrame.activeTab == "warband" then LayoutBank(WARBAND_BAG_IDS) end
            end)
            return
        end
        local s = toMove[idx]
        -- the slot may have changed since the list was made (a sort, a move): check it
        local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
        if info and info.itemID == s.id and not info.isLocked then
            C_Container.UseContainerItem(s.bag, s.slot, nil, bankType)
        end
        C_Timer.After(0.05, MoveNext)
    end
    MoveNext()
end

----------------------------------------------------------------------
-- Your materials in the warband bank (Warband tab, needs VoidGather): the
-- reverse of Deposit for crafters. What in the warband bank this character
-- crafts with, back into its bags in one click (the user, 2026-11-03: "a
-- button that says something like pull mats, just for my stuff").
----------------------------------------------------------------------
local takeSection

local function TakeMyMaterials()
    local G = _G.VoidGather and VoidGather.Goals
    local want = G and G.ToTake and G:ToTake() or {}
    if not next(want) then return end
    local function carried()
        local n = 0
        for id in pairs(want) do n = n + (C_Item.GetItemCount(id) or 0) end
        return n
    end
    local free = 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0)
    end
    local toMove = {}
    for _, bag in ipairs(WARBAND_BAG_IDS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and want[info.itemID] and not info.isLocked and #toMove < free then
                toMove[#toMove + 1] = { bag = bag, slot = slot, id = info.itemID }
            end
        end
    end
    if #toMove == 0 then
        print(VB.C_CYAN .. "[VoidBags]|r Your bags are full.")
        return
    end
    local before = carried()
    local idx = 0
    local function MoveNext()
        idx = idx + 1
        if idx > #toMove or not bankIsOpen then
            C_Timer.After(0.5, function()
                local moved = carried() - before
                print(VB.C_CYAN .. "[VoidBags]|r Took " .. moved .. " of your materials from the warband bank"
                    .. (#toMove >= free and " (bags full: make room and press it again)" or "") .. ".")
                if bankIsOpen and bankFrame.activeTab == "warband" then LayoutBank(WARBAND_BAG_IDS) end
            end)
            return
        end
        local s = toMove[idx]
        local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
        if info and info.itemID == s.id and not info.isLocked then
            C_Container.UseContainerItem(s.bag, s.slot)
        end
        C_Timer.After(0.05, MoveNext)
    end
    MoveNext()
end

-- Below the crafters section (y = where it ended); returns its height (0 = hidden).
local function LayoutTakeSection(parent, width, y0)
    local G = _G.VoidGather and VoidGather.Goals
    local want = G and G.ToTake and G:ToTake() or {}
    local ids = {}
    for id in pairs(want) do ids[#ids + 1] = id end
    if #ids == 0 then
        if takeSection then takeSection:Hide() end
        return 0
    end
    table.sort(ids, function(a, b) return want[a] > want[b] end)
    local f = takeSection
    if not f then
        f = CreateFrame("Frame", nil, parent)
        f.head = f:CreateFontString(nil, "OVERLAY")
        VB:SetFont(f.head, 11, "OUTLINE")
        f.head:SetPoint("TOPLEFT", 4, -3)
        f.head:SetTextColor(0, 0.78, 1)
        f.head:SetText("Your materials in the warband bank")
        local line = f:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", 0, -20)
        line:SetPoint("TOPRIGHT", 0, -20)
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetVertexColor(0, 0.78, 1, 0.3)
        f.text = f:CreateFontString(nil, "OVERLAY")
        VB:SetFont(f.text, 10, "")
        f.text:SetPoint("TOPLEFT", 4, -25)
        f.text:SetJustifyH("LEFT")
        f.text:SetWordWrap(true)
        f.text:SetTextColor(P.textDim[1], P.textDim[2], P.textDim[3])
        local b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b:SetSize(130, 20)
        VB:CreateBackdrop(b, "section")
        b.text = b:CreateFontString(nil, "OVERLAY")
        VB:SetFont(b.text, 10, "")
        b.text:SetPoint("CENTER")
        b.text:SetText(VB.C_GREEN .. "Take my materials|r")
        b:SetScript("OnClick", TakeMyMaterials)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Take my materials", 0, 0.78, 1)
            GameTooltip:AddLine("Moves what this character crafts with from the warband bank into your bags. Disenchanting materials and anything another character's crafting goal needs stay.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.button = b
        takeSection = f
    end
    f:SetParent(parent)
    f:SetWidth(width)
    f.text:SetWidth(width - 8)
    -- one wrapped line of names instead of a row each: it's usually a lot
    local names = {}
    for i = 1, math.min(#ids, 8) do
        names[#names + 1] = ("%s |cffffffffx%d|r"):format(C_Item.GetItemNameByID(ids[i]) or ("item " .. ids[i]), want[ids[i]])
    end
    f.text:SetText("This character crafts with these: " .. table.concat(names, ", ")
        .. (#ids > 8 and (" and %d more"):format(#ids - 8) or "") .. ".")
    local y = -25 - math.ceil(f.text:GetStringHeight()) - 6
    f.button:ClearAllPoints()
    f.button:SetPoint("TOPLEFT", 6, y - 4)
    y = y - 4 - 20 - 10
    f:SetHeight(-y)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y0)
    f:Show()
    return -y
end

-- Lays the section out at the top of the content; returns its height (0 = hidden).
local function LayoutGatherSection(parent, width)
    local G = _G.VoidGather and VoidGather.Goals
    local list = G and G.ToDeposit and G:ToDeposit() or {}
    if #list == 0 then
        if gatherSection then gatherSection:Hide() end
        return 0
    end
    local f = gatherSection
    if not f then
        f = CreateFrame("Frame", nil, parent)
        f.head = f:CreateFontString(nil, "OVERLAY")
        VB:SetFont(f.head, 11, "OUTLINE")
        f.head:SetPoint("TOPLEFT", 4, -3)
        f.head:SetTextColor(0, 0.78, 1)
        f.head:SetText("Materials for your crafters")
        local line = f:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", 0, -20)
        line:SetPoint("TOPRIGHT", 0, -20)
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetVertexColor(0, 0.78, 1, 0.3)
        f.note = f:CreateFontString(nil, "OVERLAY")
        VB:SetFont(f.note, 10, "")
        f.note:SetPoint("TOPLEFT", 4, -25)   -- width set per layout: a RIGHT anchor would pin its height and cut it off
        f.note:SetJustifyH("LEFT")
        f.note:SetWordWrap(true)
        f.note:SetTextColor(P.textDim[1], P.textDim[2], P.textDim[3])
        f.note:SetText("Your other characters craft with these (their crafting goals first). What this character crafts with stays in its bags, except disenchanting materials. Put them in the warband bank so they can use them.")
        local b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b:SetSize(130, 20)
        VB:CreateBackdrop(b, "section")
        b.text = b:CreateFontString(nil, "OVERLAY")
        VB:SetFont(b.text, 10, "")
        b.text:SetPoint("CENTER")
        b.text:SetText(VB.C_GREEN .. "Deposit for crafters|r")
        b:SetScript("OnClick", DepositForCrafters)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Deposit for crafters", 0, 0.78, 1)
            GameTooltip:AddLine("Moves every material listed here from your bags into the warband bank, whole stacks.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.button = b
        f.lines = {}
        gatherSection = f
    end
    f:SetParent(parent)
    f:SetWidth(width)
    f.note:SetWidth(width - 8)
    local y = -25 - math.ceil(f.note:GetStringHeight()) - 6
    -- every material any crafter uses can be a long list: show the first ones
    local MAX_LINES = 12
    local shown = math.min(#list, MAX_LINES)
    local function line(i)
        local fs = f.lines[i]
        if not fs then
            fs = f:CreateFontString(nil, "OVERLAY")
            VB:SetFont(fs, 11, "")
            fs:SetJustifyH("LEFT")
            f.lines[i] = fs
        end
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 8, y)
        fs:Show()
        y = y - 16
        return fs
    end
    for i = 1, shown do
        local e = list[i]
        local tex = select(5, C_Item.GetItemInfoInstant(e.id))
        local name = C_Item.GetItemNameByID(e.id) or ("item " .. e.id)
        -- every character that crafts with it (two enchanters: both named)
        local who = {}
        for _, k in ipairs(e.keys or { e.key }) do who[#who + 1] = G:Who(k) end
        line(i):SetText(("%s%s |cffffffffx%d|r  |cff8c8c9efor|r %s%s"):format(
            tex and ("|T" .. tex .. ":14:14|t ") or "", name, e.count, table.concat(who, ", "),
            e.goal and " |cff8c8c9e(goal)|r" or ""))
    end
    local used = shown
    if #list > shown then
        used = used + 1
        line(used):SetText(("|cff8c8c9e...and %d more|r"):format(#list - shown))
    end
    for i = used + 1, #f.lines do f.lines[i]:Hide() end
    f.button:ClearAllPoints()
    f.button:SetPoint("TOPLEFT", 6, y - 4)
    y = y - 4 - 20 - 10
    f:SetHeight(-y)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    f:Show()
    return -y
end

LayoutBank = function(bagList)
    if not bankFrame then return end
    if InCombatLockdown() then bankLayoutPending = true; return end

    -- Preserve the player's scroll position across a refresh (clamped to the new
    -- range) so moving an item doesn't fling the view to the bottom or the top.
    local prevScroll = (bankFrame.scroll and bankFrame.scroll:GetVerticalScroll()) or 0

    local columns = VB:GetConfig("columns")
    local iconSize = VB:GetConfig("iconSize")
    local spacing = VB:GetConfig("spacing")
    local sectionSpacing = VB:GetConfig("sectionSpacing")
    local contentParent = bankFrame.content

    -- Hide all existing buttons and sections
    for _, btns in pairs(bankSectionButtons) do
        for _, btn in ipairs(btns) do btn:Hide() end
    end
    for _, sf in pairs(bankSections) do sf:Hide() end

    -- Categorize bank items
    local sorted = CategorizeBank(bagList)

    -- Collect empty slots
    local emptySlots = {}
    for _, bag in ipairs(bagList) do
        local numSlots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, numSlots do
            if not C_Container.GetContainerItemInfo(bag, slot) then
                emptySlots[#emptySlots + 1] = { bag = bag, slot = slot }
            end
        end
    end

    local totalWidth = columns * (iconSize + spacing) - spacing
    local yOffset = 0
    if bagList == WARBAND_BAG_IDS then
        yOffset = LayoutGatherSection(contentParent, totalWidth)
        yOffset = yOffset + LayoutTakeSection(contentParent, totalWidth, yOffset)
    else
        if gatherSection then gatherSection:Hide() end
        if takeSection then takeSection:Hide() end
    end
    local sortOrder = VB:GetConfig("sortOrder")
    local totalItems = 0

    -- Render each category with header
    for _, catKey in ipairs(sortOrder) do
        local items = sorted[catKey]
        if items and #items > 0 then
            totalItems = totalItems + #items

            if not bankSections[catKey] then
                bankSections[catKey] = CreateBankSectionFrame(contentParent, catKey)
            end
            local sf = bankSections[catKey]
            sf:SetWidth(totalWidth)
            sf:ClearAllPoints()
            sf:SetPoint("TOPLEFT", contentParent, "TOPLEFT", 0, -yOffset)
            sf.countText:SetText(#items)
            sf:SetAlpha(1)
            sf:Show()
            yOffset = yOffset + 22

            if not bankSectionButtons[catKey] then
                bankSectionButtons[catKey] = {}
            end
            local btns = bankSectionButtons[catKey]

            for i, itemData in ipairs(items) do
                if not btns[i] then
                    btns[i] = CreateBankButton(contentParent, 0, 0)
                end
                local btn = btns[i]
                btn.bag = itemData.bag
                btn.slot = itemData.slot
                if not InCombatLockdown() then pcall(btn.SetAttribute, btn, "macrotext2", "/use " .. itemData.bag .. " " .. itemData.slot) end

                local col = (i - 1) % columns
                local row = math.floor((i - 1) / columns)
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", contentParent, "TOPLEFT", col * (iconSize + spacing), -(yOffset + row * (iconSize + spacing)))
                btn:SetSize(iconSize, iconSize)

                btn:SetAlpha(1)  -- reused buttons keep the last search/filter dim; reapplied below
                UpdateBankButton(btn, itemData.bag, itemData.slot, itemData.markers)
                btn:Show()
            end

            for i = #items + 1, #btns do
                btns[i]:Hide()
            end

            local rows = math.ceil(#items / columns)
            yOffset = yOffset + rows * (iconSize + spacing) + sectionSpacing
        end
    end

    -- Empty slots section at bottom
    if #emptySlots > 0 then
        local catKey = "Empty"
        if not bankSections[catKey] then
            local sf = CreateFrame("Frame", nil, contentParent)
            sf:SetHeight(20)
            local label = sf:CreateFontString(nil, "OVERLAY")
            VB:SetFont(label, 11, "OUTLINE")
            label:SetPoint("LEFT", 4, 0)
            label:SetTextColor(P.textDark[1], P.textDark[2], P.textDark[3])
            label:SetText("Empty")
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
            line:SetVertexColor(P.textDark[1], P.textDark[2], P.textDark[3], 0.3)
            bankSections[catKey] = sf
        end
        local sf = bankSections[catKey]
        sf:SetWidth(totalWidth)
        sf:ClearAllPoints()
        sf:SetPoint("TOPLEFT", contentParent, "TOPLEFT", 0, -yOffset)
        sf.countText:SetText(#emptySlots .. " free")
        sf:SetAlpha(1)
        sf:Show()
        yOffset = yOffset + 22

        if not bankSectionButtons[catKey] then
            bankSectionButtons[catKey] = {}
        end
        local btns = bankSectionButtons[catKey]

        for i, slotData in ipairs(emptySlots) do
            if not btns[i] then
                btns[i] = CreateBankButton(contentParent, 0, 0)
            end
            local btn = btns[i]
            btn.bag = slotData.bag
            btn.slot = slotData.slot
            if not InCombatLockdown() then pcall(btn.SetAttribute, btn, "macrotext2", "") end

            local col = (i - 1) % columns
            local row = math.floor((i - 1) / columns)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", contentParent, "TOPLEFT", col * (iconSize + spacing), -(yOffset + row * (iconSize + spacing)))
            btn:SetSize(iconSize, iconSize)

            ClearBankButton(btn)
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

    contentParent:SetHeight(math.max(yOffset, 100))

    -- Re-apply the active search (or bag filter) to the rebuilt buttons.
    local searchText = bankFrame.searchBox and bankFrame.searchBox:GetText()
    if searchText and searchText ~= "" then
        ApplyBankSearch(searchText)
    elseif activeBankBagFilter then
        ApplyBankBagFilter(activeBankBagFilter)
    end

    if bankFrame.scroll then
        SetBankScroll(prevScroll)
        C_Timer.After(0, function() SetBankScroll(prevScroll) end)
    end

    -- Empty message if no items AND no slots
    if totalItems == 0 and #emptySlots == 0 then
        if not bankFrame.emptyText then
            bankFrame.emptyText = bankFrame.content:CreateFontString(nil, "OVERLAY")
            VB:SetFont(bankFrame.emptyText, 12, "")
            bankFrame.emptyText:SetPoint("CENTER", bankFrame.content, "TOP", 0, -60)
        end
        bankFrame.emptyText:SetText(VB.C_DIM .. "No items in this tab.|r")
        bankFrame.emptyText:Show()
    elseif bankFrame.emptyText then
        bankFrame.emptyText:Hide()
    end
end

----------------------------------------------------------------------
-- Create bank frame
----------------------------------------------------------------------
local function CreateBankFrame()
    if bankFrame then return bankFrame end

    local f = CreateFrame("Frame", "VoidBagsBankFrame", UIParent, "BackdropTemplate")
    f:SetSize(560, 650)
    f:SetPoint("LEFT", UIParent, "LEFT", 20, 0)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(100)
    f:EnableMouse(true)
    VB:CreateBackdrop(f, "transparent")

    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(300, 300, 900, 900)
    end

    -- Drop anywhere on the bank window -> first free slot of the open tab
    -- (Bank or Warband), no scrolling to find an empty slot.
    local function DropHere()
        VB:DropCursorItem(f.activeTab == "warband" and WARBAND_BAG_IDS or BANK_BAG_IDS)
    end
    f:SetScript("OnReceiveDrag", DropHere)
    f:SetScript("OnMouseUp", DropHere)
    VB.ShiftMoveWindow(f, "bankPosition", DropHere)   -- Shift+drag anywhere moves it

    -- the saved size (it was saved but never read back; found 11-12)
    local bs = VoidBagsDB and VoidBagsDB.config and VoidBagsDB.config.bankSize
    if type(bs) == "table" and tonumber(bs.w) and tonumber(bs.h) then f:SetSize(bs.w, bs.h) end
    if VoidBagsDB and VoidBagsDB.config and VoidBagsDB.config.bankPosition then
        local pos = VoidBagsDB.config.bankPosition
        f:ClearAllPoints()
        f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    end

    -- Title bar
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetHeight(28)
    titleBar:SetPoint("TOPLEFT", 0, 0)
    titleBar:SetPoint("TOPRIGHT", 0, 0)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    -- Move/size are protected on a frame with secure children: not in combat.
    -- (the shared move in VoidBags.lua: a drop right after it is ignored, a fight mid-drag finishes it after)
    titleBar:SetScript("OnDragStart", function() VB.ShiftMoveStart(f, "bankPosition", true) end)
    titleBar:SetScript("OnDragStop", VB.ShiftMoveStop)

    local title = titleBar:CreateFontString(nil, "OVERLAY")
    VB:SetFont(title, 13, "OUTLINE")
    title:SetPoint("LEFT", 8, 0)
    title:SetText(VB.C_CYAN .. "VoidBags — Bank|r")
    f.titleText = title

    -- Close button
    local closeBtn = CreateFrame("Button", nil, titleBar)
    closeBtn:SetSize(18, 18)
    closeBtn:SetPoint("RIGHT", -6, 0)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(closeTxt, 14, "OUTLINE")
    closeTxt:SetPoint("CENTER")
    closeTxt:SetText(VB.C_RED .. "X|r")
    closeBtn:SetScript("OnClick", function()
        if C_Bank and C_Bank.CloseBankFrame then
            C_Bank.CloseBankFrame()
        elseif BankFrame and BankFrame.CloseBank then
            BankFrame:CloseBank()
        end
        if InCombatLockdown() and f:IsProtected() then
            CombatCloseBank(f)   -- real Hide after combat
        else
            f:Hide()
        end
        bankIsOpen = false
    end)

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
        -- Gate on C_Bank.IsBankUIInteractionAllowed to avoid client errors when
        -- the bank window closed mid-action (e.g., user walks away from banker).
        if C_Bank and C_Bank.IsBankUIInteractionAllowed
           and not C_Bank.IsBankUIInteractionAllowed() then
            return
        end
        if f.activeTab == "warband" then
            if C_Container.SortAccountBankBags then
                C_Container.SortAccountBankBags()
            end
        else
            if C_Container.SortBankBags then
                C_Container.SortBankBags()
            end
        end
        C_Timer.After(0.5, function()
            if bankIsOpen then
                LayoutBank(f.activeTab == "warband" and WARBAND_BAG_IDS or BANK_BAG_IDS)
            end
        end)
    end)

    -- Tab: Bank / Warband
    local bankTabBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    bankTabBtn:SetSize(60, 18)
    bankTabBtn:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(bankTabBtn, "section")
    local bankTabTxt = bankTabBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(bankTabTxt, 10, "")
    bankTabTxt:SetPoint("CENTER")
    bankTabTxt:SetText(VB.C_CYAN .. "Bank|r")
    f.bankTabBtn = bankTabBtn

    local warbandTabBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    warbandTabBtn:SetSize(70, 18)
    warbandTabBtn:SetPoint("RIGHT", bankTabBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(warbandTabBtn, "section")
    local warbandTabTxt = warbandTabBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(warbandTabTxt, 10, "")
    warbandTabTxt:SetPoint("CENTER")
    warbandTabTxt:SetText(VB.C_DIM .. "Warband|r")
    f.warbandTabBtn = warbandTabBtn

    -- Deposit Warband Gear button — visible only on Warband tab.
    -- Blizzard's C_Bank.AutoDepositItemsIntoBank moves EVERY warbound item,
    -- consumables included, eating warband-bank space. We only move warbound
    -- gear (armor/weapons in the Warband category), one item at a time like
    -- the T -> Bags button.
    local depositBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    depositBtn:SetSize(100, 18)
    depositBtn:SetPoint("RIGHT", warbandTabBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(depositBtn, "section")
    local depositTxt = depositBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(depositTxt, 10, "")
    depositTxt:SetPoint("CENTER")
    depositTxt:SetText(VB.C_GREEN .. "Deposit Warband|r")
    depositBtn:SetScript("OnClick", function()
        local bankType = (Enum and Enum.BankType and Enum.BankType.Account) or 2
        local toMove = {}
        for bag = 0, NUM_BAG_SLOTS or 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID and not info.isLocked then
                    local classID = select(6, C_Item.GetItemInfoInstant(info.itemID))
                    local isGear = classID == Enum.ItemClass.Armor or classID == Enum.ItemClass.Weapon
                    if isGear then
                        local ok, cat = pcall(VB.CategorizeItem, VB, bag, slot)
                        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                        local allowed = not C_Bank.IsItemAllowedInBankType
                            or C_Bank.IsItemAllowedInBankType(bankType, loc)
                        if ok and cat == "Warband" and allowed then
                            toMove[#toMove + 1] = { bag = bag, slot = slot }
                        end
                    end
                end
            end
        end

        if #toMove == 0 then
            print(VB.C_CYAN .. "[VoidBags]|r No warbound gear in your bags.")
            return
        end

        local idx = 0
        local function MoveNext()
            idx = idx + 1
            if idx > #toMove or not bankIsOpen then
                print(VB.C_CYAN .. "[VoidBags]|r Deposited " .. (idx - 1) .. " warbound gear item"
                    .. (idx - 1 == 1 and "" or "s") .. " (consumables stay in your bags).")
                C_Timer.After(0.3, function()
                    if bankIsOpen then LayoutBank(WARBAND_BAG_IDS) end
                end)
                return
            end
            local item = toMove[idx]
            C_Container.UseContainerItem(item.bag, item.slot, nil, bankType)
            C_Timer.After(0.05, MoveNext)
        end
        MoveNext()
    end)
    depositBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Deposit Warband Gear", 0, 0.78, 1)
        GameTooltip:AddLine("Moves warbound armor and weapons from your bags", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("into the Warband bank. Consumables stay put.", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    depositBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    depositBtn:Hide()  -- only show on Warband tab
    f.depositBtn = depositBtn

    -- Warband bank gold: what's in it, Deposit / Withdraw (2026-11-25, a CurseForge comment: "It would be really nice
    -- to be able to withdraw and deposit Warbank funds"). VoidBags hides Blizzard's bank, and its gold buttons with it.
    -- Plain, unrestricted calls (C_Bank.DepositMoney / WithdrawMoney, as Blizzard's BankFrame.lua makes them), through
    -- VoidBags' own popups so Blizzard's are never touched. Shown on the Warband tab only where the game supports it
    -- (retail; not WoW Forever).
    local ACCOUNT = Enum and Enum.BankType and Enum.BankType.Account
    local function goldOK()
        return ACCOUNT and C_Bank and C_Bank.DoesBankTypeSupportMoneyTransfer
            and C_Bank.DoesBankTypeSupportMoneyTransfer(ACCOUNT) and true or false
    end
    local wb = CreateFrame("Frame", nil, f)
    wb:SetSize(270, 22)
    wb:SetPoint("BOTTOMRIGHT", -10, 44)   -- its own row above the tab buttons (Codex: in a narrow window it covered the 5th tab)
    wb:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
    local function smallBtn(label, w)
        local b = CreateFrame("Button", nil, wb, "BackdropTemplate")
        b:SetSize(w, 18)
        VB:CreateBackdrop(b, "section")
        b.txt = b:CreateFontString(nil, "OVERLAY")
        VB:SetFont(b.txt, 10, "")
        b.txt:SetPoint("CENTER")
        b.txt:SetText(label)
        return b
    end
    wb.withdraw = smallBtn("Withdraw", 70); wb.withdraw:SetPoint("RIGHT", 0, 0)
    wb.deposit = smallBtn("Deposit", 70); wb.deposit:SetPoint("RIGHT", wb.withdraw, "LEFT", -4, 0)
    wb.money = wb:CreateFontString(nil, "OVERLAY")
    VB:SetFont(wb.money, 11, "")
    wb.money:SetPoint("RIGHT", wb.deposit, "LEFT", -8, 0)
    wb:Hide()
    f.warbandGold = wb
    function f.RefreshWarbandGold()
        -- the item list gives the row its space while it shows
        local show = f.activeTab == "warband" and goldOK()
        -- the list holds secure item buttons: it moves out of combat only (PLAYER_MONEY can fire mid-fight with the
        -- bank still up; Codex Sol), then once the fight ends
        if f.scroll then
            if InCombatLockdown() then f._wbAnchorPending = true
            else f._wbAnchorPending = nil; f.scroll:SetPoint("BOTTOMRIGHT", -28, show and 68 or 42) end
        end
        if not show then wb:Hide() return end
        local have = C_Bank.FetchDepositedMoney and C_Bank.FetchDepositedMoney(ACCOUNT) or 0
        -- every coin, like the bag footer ("0" alone read as nothing; the top bar's "Deposit Warband" is for items)
        wb.money:SetText(VB.C_DIM .. "Warband gold:|r " .. (VB.FormatMoneyFull and VB:FormatMoneyFull(have) or GetCoinTextureString(have)))
        local canIn = not C_Bank.CanDepositMoney or C_Bank.CanDepositMoney(ACCOUNT)
        local canOut = not C_Bank.CanWithdrawMoney or C_Bank.CanWithdrawMoney(ACCOUNT)
        wb.deposit:SetEnabled(canIn and true or false); wb.deposit:SetAlpha(canIn and 1 or 0.4)
        wb.withdraw:SetEnabled(canOut and true or false); wb.withdraw:SetAlpha(canOut and 1 or 0.4)
        wb:Show()
    end
    local function moneyPopup(which, title, call)
        StaticPopupDialogs[which] = StaticPopupDialogs[which] or {
            text = title, button1 = ACCEPT, button2 = CANCEL,
            hasMoneyInputFrame = 1, timeout = 0, hideOnEscape = 1, preferredIndex = 3,
            OnAccept = function(dialog)
                local mi = dialog.MoneyInputFrame or dialog.moneyInputFrame
                local copper = mi and MoneyInputFrame_GetCopper(mi) or 0
                if copper > 0 then call(copper) end
            end,
            OnHide = function(dialog)
                local mi = dialog.MoneyInputFrame or dialog.moneyInputFrame
                if mi then MoneyInputFrame_ResetMoney(mi) end
            end,
            EditBoxOnEnterPressed = function(editBox)
                local dialog = editBox:GetParent():GetParent()
                local mi = dialog.MoneyInputFrame or dialog.moneyInputFrame
                local copper = mi and MoneyInputFrame_GetCopper(mi) or 0
                if copper > 0 then call(copper) end
                dialog:Hide()
            end,
        }
        StaticPopup_Show(which)
    end
    wb.deposit:SetScript("OnClick", function()
        moneyPopup("VOIDBAGS_WARBAND_DEPOSIT", "Put how much gold into the Warband bank?",
            function(c) C_Bank.DepositMoney(ACCOUNT, c) end)
    end)
    wb.withdraw:SetScript("OnClick", function()
        moneyPopup("VOIDBAGS_WARBAND_WITHDRAW", "Take how much gold out of the Warband bank?",
            function(c) C_Bank.WithdrawMoney(ACCOUNT, c) end)
    end)
    do
        local ev = CreateFrame("Frame")
        ev:RegisterEvent("PLAYER_MONEY")
        pcall(ev.RegisterEvent, ev, "ACCOUNT_MONEY")
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
        ev:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_ENABLED" and not f._wbAnchorPending then return end
            if f:IsShown() or f._wbAnchorPending then f.RefreshWarbandGold() end
        end)
    end

    -- Move T to Bags button (anchored left of Deposit button)
    local moveTBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    moveTBtn:SetSize(90, 18)
    moveTBtn:SetPoint("RIGHT", depositBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(moveTBtn, "section")
    local moveTTxt = moveTBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(moveTTxt, 10, "")
    moveTTxt:SetPoint("CENTER")
    moveTTxt:SetText(VB.C_DIM .. "T -> Bags|r")
    moveTBtn:SetScript("OnClick", function()
        local toMove = {}
        local bankBags = f.activeTab == "warband" and WARBAND_BAG_IDS or BANK_BAG_IDS
        for _, bankBag in ipairs(bankBags) do
            local numSlots = C_Container.GetContainerNumSlots(bankBag) or 0
            for slot = 1, numSlots do
                local info = C_Container.GetContainerItemInfo(bankBag, slot)
                if info then
                    local ok, cat, markers = pcall(VB.CategorizeItem, VB, bankBag, slot)
                    if ok and cat == "SellableReagents" and markers and markers.trash then
                        toMove[#toMove + 1] = { bag = bankBag, slot = slot }
                    end
                end
            end
        end

        if #toMove == 0 then
            print(VB.C_CYAN .. "[VoidBags]|r No T-marked items to move.")
            return
        end

        -- Move items one at a time with delay so WoW processes each
        local idx = 0
        local function MoveNext()
            idx = idx + 1
            if idx > #toMove then
                print(VB.C_CYAN .. "[VoidBags]|r Moved " .. #toMove .. " vendor-trash items to bags. Visit a vendor to sell.")
                C_Timer.After(0.3, function()
                    if bankIsOpen then
                        LayoutBank(f.activeTab == "warband" and WARBAND_BAG_IDS or BANK_BAG_IDS)
                    end
                    VB:OpenBags()
                end)
                return
            end
            local item = toMove[idx]
            C_Container.UseContainerItem(item.bag, item.slot)
            C_Timer.After(0.05, MoveNext)
        end
        MoveNext()
    end)
    moveTBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Move to Bags", 0, 0.78, 1)
        GameTooltip:AddLine("Moves all T-marked (vendor trash) items", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("from bank to your bags for selling.", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    moveTBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Buy Tab button — reveals Blizzard's native bank so the player can buy the
    -- next tab there. C_Bank.PurchaseBankTab is a RESTRICTED api (HasRestrictions
    -- in BankDocumentation.lua) — an addon CANNOT call it, even via a StaticPopup:
    -- the click is silently refused (no tab, no charge). The only working path is
    -- Blizzard's own secure bank UI, which we normally park off-screen, so on click
    -- we un-hide it. Reading cost/afford (CanPurchaseBankTab / FetchNextPurchasable
    -- BankTabData) is NOT restricted, so the button can still show the price.
    local buyTabBtn = CreateFrame("Button", nil, titleBar, "BackdropTemplate")
    buyTabBtn:SetSize(64, 18)
    buyTabBtn:SetPoint("RIGHT", moveTBtn, "LEFT", -4, 0)
    VB:CreateBackdrop(buyTabBtn, "section")
    local buyTabTxt = buyTabBtn:CreateFontString(nil, "OVERLAY")
    VB:SetFont(buyTabTxt, 10, "")
    buyTabTxt:SetPoint("CENTER")
    buyTabTxt:SetText(VB.C_GREEN .. "Buy Tab|r")
    buyTabBtn.txt = buyTabTxt
    f.buyTabBtn = buyTabBtn

    local function CurrentBankType()
        if f.activeTab == "warband" then
            return (Enum and Enum.BankType and Enum.BankType.Account) or 2
        end
        return (Enum and Enum.BankType and Enum.BankType.Character) or 0
    end

    -- Refresh visibility / cost. Hidden when the bank type is maxed or has no
    -- purchasable tab; green when affordable, dim when not.
    function f.UpdateBuyTabButton()
        local btn = f.buyTabBtn
        if not btn then return end
        if not (C_Bank and C_Bank.CanPurchaseBankTab) then btn:Hide(); return end
        local bankType = CurrentBankType()
        if C_Bank.HasMaxBankTabs and C_Bank.HasMaxBankTabs(bankType) then
            btn:Hide(); return
        end
        local cost, canAfford
        if C_Bank.FetchNextPurchasableBankTabData then
            local ok, data = pcall(C_Bank.FetchNextPurchasableBankTabData, bankType)
            if ok and data then cost, canAfford = data.tabCost, data.canAfford end
        end
        if cost == nil then btn:Hide(); return end  -- nothing left to purchase
        btn.cost, btn.canAfford = cost, canAfford
        btn.txt:SetText((canAfford and VB.C_GREEN or VB.C_DIM) .. "Buy Tab|r")
        btn:Show()
    end

    buyTabBtn:SetScript("OnClick", function()
        local bankType = CurrentBankType()
        if C_Bank and C_Bank.HasMaxBankTabs and C_Bank.HasMaxBankTabs(bankType) then
            print(VB.C_CYAN .. "[VoidBags]|r You already own the maximum number of tabs.")
            return
        end
        -- PurchaseBankTab is restricted; addons can't buy tabs. Reveal Blizzard's
        -- real bank (we parked it off-screen) so the player clicks its native "+"
        -- purchase tab. BANK_TABS_CHANGED then refreshes our view automatically.
        -- Set the reveal flag first so the park-hook doesn't immediately re-hide it.
        blizzBankRevealed = true
        if BankFrame then
            BankFrame:SetAlpha(1)
            BankFrame:EnableMouse(true)
            BankFrame:ClearAllPoints()
            BankFrame:SetPoint("LEFT", UIParent, "LEFT", 40, 0)
            pcall(BankFrame.Raise, BankFrame)
        end
        print(VB.C_CYAN .. "[VoidBags]|r Blizzard's bank is now shown on the left. " ..
            "Addons can't buy tabs directly, so click the \"" .. VB.C_GREEN .. "+|r\" purchase tab " ..
            "on its edge to buy. It re-hides next time you open the bank.")
    end)
    buyTabBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(f.activeTab == "warband" and "Buy Warband Bank Tab" or "Buy Bank Tab", 0, 0.78, 1)
        if self.cost then
            GameTooltip:AddLine("Next tab cost: " .. GetMoneyString(self.cost, true), 0.9, 0.9, 0.9)
            if self.canAfford == false then
                GameTooltip:AddLine("You can't afford this yet.", 1, 0.3, 0.3)
            end
        end
        GameTooltip:AddLine("Opens Blizzard's bank to buy (addons can't purchase", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("tabs directly). Click its \"+\" tab to complete.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    buyTabBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Bound the title's right edge to the left of the button cluster so a long
    -- title ("VoidBags — Warband Bank") can never overlap the buttons on a
    -- narrow window. Single-line, left-justified, truncates instead of bleeding.
    title:SetPoint("RIGHT", buyTabBtn, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)

    f.activeTab = "bank"

    -- Title, tab highlight and Deposit-button visibility for f.activeTab
    -- (used when the bank reopens: it always starts on the character bank).
    function f.ApplyTabChrome()
        local wb = f.activeTab == "warband"
        bankTabTxt:SetText((wb and VB.C_DIM or VB.C_CYAN) .. "Bank|r")
        warbandTabTxt:SetText((wb and VB.C_CYAN or VB.C_DIM) .. "Warband|r")
        title:SetText(VB.C_CYAN .. (wb and "VoidBags — Warband Bank|r" or "VoidBags — Bank|r"))
        f.depositBtn:SetShown(wb)
        if f.RefreshWarbandGold then f.RefreshWarbandGold() end
    end

    bankTabBtn:SetScript("OnClick", function()
        f.activeTab = "bank"
        RefreshBankBagIDs()
        bankTabTxt:SetText(VB.C_CYAN .. "Bank|r")
        warbandTabTxt:SetText(VB.C_DIM .. "Warband|r")
        title:SetText(VB.C_CYAN .. "VoidBags — Bank|r")
        activeBankBagFilter = nil
        if f.depositBtn then f.depositBtn:Hide() end
        if f.BuildBagBar then f.BuildBagBar(BANK_BAG_IDS, "Bank") end
        LayoutBank(BANK_BAG_IDS)
        if f.UpdateBuyTabButton then f.UpdateBuyTabButton() end
        if f.RefreshWarbandGold then f.RefreshWarbandGold() end
    end)

    warbandTabBtn:SetScript("OnClick", function()
        f.activeTab = "warband"
        RefreshBankBagIDs()
        if f.depositBtn then f.depositBtn:Show() end
        bankTabTxt:SetText(VB.C_DIM .. "Bank|r")
        warbandTabTxt:SetText(VB.C_CYAN .. "Warband|r")
        title:SetText(VB.C_CYAN .. "VoidBags — Warband Bank|r")
        activeBankBagFilter = nil
        if C_Bank and C_Bank.FetchPurchasedBankTabData then
            pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType and Enum.BankType.Account or 2)
        end
        if f.BuildBagBar then f.BuildBagBar(WARBAND_BAG_IDS, "Warband") end
        LayoutBank(WARBAND_BAG_IDS)
        if f.UpdateBuyTabButton then f.UpdateBuyTabButton() end
        if f.RefreshWarbandGold then f.RefreshWarbandGold() end
    end)

    -- Search box
    local bankSearchBox = CreateFrame("EditBox", "VoidBagsBankSearch", f, "SearchBoxTemplate")
    bankSearchBox:SetSize(200, 20)
    bankSearchBox:SetPoint("TOPLEFT", 8, -30)
    bankSearchBox:SetAutoFocus(false)
    bankSearchBox:SetScript("OnTextChanged", function(self)
        -- Template handler first: hides the grey "Search" placeholder, shows the clear X.
        if SearchBoxTemplate_OnTextChanged then SearchBoxTemplate_OnTextChanged(self) end
        -- Search and the bag-bar filter are mutually exclusive: any search edit
        -- drops the bag filter (a bag click clears the search first, then sets it).
        activeBankBagFilter = nil
        ApplyBankSearch(self:GetText())
    end)
    bankSearchBox:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    f.searchBox = bankSearchBox

    -- Scroll frame
    local scrollFrame = CreateFrame("ScrollFrame", "VoidBagsBankScroll", f, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 8, -54)
    scrollFrame:SetPoint("BOTTOMRIGHT", -28, 42)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(1, 1)
    scrollFrame:SetScrollChild(content)
    f.content = content
    f.scroll = scrollFrame

    -- Bank bag bar
    local bankBagBar = CreateFrame("Frame", nil, f)
    bankBagBar:SetHeight(32)
    bankBagBar:SetPoint("BOTTOMLEFT", 8, 8)
    bankBagBar:SetPoint("BOTTOMRIGHT", -8, 8)
    f.bankBagBar = bankBagBar
    f.bankBagBtns = {}

    local bagBtnPool = {}  -- reused across rebuilds (frames can't be freed)

    local function BuildBagBar(bagList, label)
        -- Hide old buttons
        for _, btn in ipairs(f.bankBagBtns) do btn:Hide() end
        wipe(f.bankBagBtns)

        for i, bag in ipairs(bagList) do
            local numSlots = C_Container.GetContainerNumSlots(bag) or 0
            if numSlots > 0 then
                local n = #f.bankBagBtns + 1
                local bagBtn = bagBtnPool[n]
                if not bagBtn then
                    bagBtn = CreateFrame("Button", nil, bankBagBar, "BackdropTemplate")
                    bagBtn:SetSize(30, 30)
                    bagBtn:SetPoint("LEFT", (n - 1) * 34, 0)
                    VB:CreateBackdrop(bagBtn, "section")
                    bagBtn.icon = bagBtn:CreateTexture(nil, "ARTWORK")
                    bagBtn.icon:SetPoint("TOPLEFT", 2, -2)
                    bagBtn.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                    bagBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    bagBtnPool[n] = bagBtn
                end
                bagBtn._bagID = bag
                local bagIcon = bagBtn.icon

                if bag <= 4 then
                    local invID = C_Container.ContainerIDToInventoryID(bag)
                    local texID = GetInventoryItemTexture("player", invID)
                    bagIcon:SetTexture(texID or "Interface\\Icons\\INV_Misc_Bag_07")
                else
                    bagIcon:SetTexture("Interface\\Icons\\INV_Misc_Bag_07")
                end

                bagBtn:RegisterForClicks("LeftButtonUp")
                bagBtn:SetScript("OnClick", function()
                    local newFilter = (activeBankBagFilter ~= bag) and bag or nil  -- same bag again = reset
                    -- Mutually exclusive with search: clear it first (its OnTextChanged
                    -- resets the filter, so set the filter after).
                    if (bankSearchBox:GetText() or "") ~= "" then bankSearchBox:SetText("") end
                    activeBankBagFilter = newFilter
                    ApplyBankBagFilter(activeBankBagFilter)
                end)

                bagBtn:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(label .. " Tab " .. i, P.accent[1], P.accent[2], P.accent[3])
                    local slots = C_Container.GetContainerNumSlots(bag) or 0
                    local free = C_Container.GetContainerNumFreeSlots(bag) or 0
                    GameTooltip:AddLine((slots - free) .. "/" .. slots .. " used", P.textDim[1], P.textDim[2], P.textDim[3])
                    GameTooltip:AddLine("Click to filter this tab", P.textDim[1], P.textDim[2], P.textDim[3])
                    GameTooltip:Show()
                end)
                bagBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

                f.bankBagBtns[#f.bankBagBtns + 1] = bagBtn
                bagBtn:Show()
            end
        end
    end

    f.BuildBagBar = BuildBagBar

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
        VoidBagsDB.config.bankSize = { w = f:GetWidth(), h = f:GetHeight() }
        -- sizing re-anchors the window: keep where it is now, or a restart puts it back
        local point, _, relPoint, x, y = f:GetPoint(1)
        if point then VoidBagsDB.config.bankPosition = { point = point, relPoint = relPoint, x = x, y = y } end
        if f.activeTab == "bank" then
            LayoutBank(BANK_BAG_IDS)
        end
    end)

    -- Click-swallowing overlay for an in-combat close (see CombatCloseBank). A plain
    -- Frame with no secure children, so Show/Hide on it is allowed in combat.
    local block = CreateFrame("Frame", nil, f)
    block:SetAllPoints(f)
    block:SetFrameLevel((f:GetFrameLevel() or 1) + 1000)
    block:EnableMouse(true)
    block:EnableMouseWheel(true)
    block:SetScript("OnMouseDown", function() end)  -- swallow clicks
    block:SetScript("OnMouseWheel", function() end) -- swallow scroll
    block:Hide()
    f._mouseBlocker = block

    f:Hide()
    bankFrame = f
    return f
end

-- For the gear set tabs (GearTabs.lua: Take from bank / Put in bank): whether you're at the bank now, and the
-- character bank's containers (the tabs you own; never the Warband bank: set pieces are soulbound)
function VB.BankIsOpen() return bankIsOpen end
function VB.CharacterBankBags()
    RefreshBankBagIDs()
    return BANK_BAG_IDS
end

----------------------------------------------------------------------
-- Bank open/close hooks
----------------------------------------------------------------------
local function OnBankOpened()
    if not bankFrame then CreateBankFrame() end
    VB:UpdateProfessions()

    -- Fetch bank tab data
    if C_Bank and C_Bank.FetchPurchasedBankTabData then
        pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType and Enum.BankType.Character or 0)
        pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType and Enum.BankType.Account or 2)
    end

    bankFrame.activeTab = "bank"
    activeBankBagFilter = nil
    if bankFrame.ApplyTabChrome then bankFrame.ApplyTabChrome() end
    bankHidePending = false
    bankFrame:SetAlpha(1)
    if bankFrame._mouseBlocker then bankFrame._mouseBlocker:Hide() end
    -- Shown out of combat; a frame with secure children can't be shown in it (regen handler does).
    if not (InCombatLockdown() and bankFrame:IsProtected()) then bankFrame:Show(); VB.FitToScreen(bankFrame) end   -- (fits the screen: CF 12-07)
    bankIsOpen = true
    blizzBankRevealed = false  -- fresh session: keep Blizzard's bank parked until Buy Tab

    -- Delay slightly to let bank data load
    C_Timer.After(0.3, function()
        if bankIsOpen then
            RefreshBankBagIDs()
            -- The player may have picked the Warband tab during the delay.
            local wb = bankFrame.activeTab == "warband"
            local bags = wb and WARBAND_BAG_IDS or BANK_BAG_IDS
            if bankFrame.BuildBagBar then
                bankFrame.BuildBagBar(bags, wb and "Warband" or "Bank")
            end
            LayoutBank(bags)
            if bankFrame.UpdateBuyTabButton then bankFrame.UpdateBuyTabButton() end
        end
    end)

    -- Also open bags
    VB:OpenBags()
end

-- While the bank is open, a plain right-click in the bags puts the item in the bank tab you're on, like Blizzard's
-- bags (ContainerFrame.lua passes BankFrame:GetActiveBankType() to UseContainerItem). VoidBags' secure "/use bag slot"
-- has no bank type, so it EQUIPPED gear at the bank (the user, 2026-11-28: "with bank and warband, rt click should
-- not equip an item"). Returns the bank type to deposit into, or nil when no bank is open.
function VB.BankDepositType()
    if not (bankIsOpen and bankFrame) then return nil end
    if bankFrame.activeTab == "warband" then
        return (Enum and Enum.BankType and Enum.BankType.Account) or 2
    end
    return (Enum and Enum.BankType and Enum.BankType.Character) or 0
end
function VB.IsWarbandBankType(bankType)
    return bankType == ((Enum and Enum.BankType and Enum.BankType.Account) or 2)
end

local function OnBankClosed()
    if bankFrame then
        if InCombatLockdown() and bankFrame:IsProtected() then
            CombatCloseBank(bankFrame)   -- real Hide after combat
        else
            bankFrame:Hide()
        end
    end
    bankIsOpen = false
    blizzBankRevealed = false
end

----------------------------------------------------------------------
-- Warband bank snapshot (for cross-char viewing)
----------------------------------------------------------------------
local function SnapshotWarbandBank()
    if not VoidBagsDB then return end
    VoidBagsDB.warband = VoidBagsDB.warband or {}
    VoidBagsDB.warband.items = {}
    VoidBagsDB.warband.timestamp = time()

    local warbandBags = WARBAND_BAG_IDS

    for _, bag in ipairs(warbandBags) do
        local numSlots = C_Container.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                local link = C_Container.GetContainerItemLink(bag, slot)
                VoidBagsDB.warband.items[#VoidBagsDB.warband.items + 1] = {
                    id = info.itemID,
                    count = info.stackCount,
                    link = link,
                    name = C_Item.GetItemNameByID(info.itemID),
                    quality = info.quality,
                }
            end
        end
    end
end

-- This character's bank, saved on its own record (VoidBagsDB.characters[key].bank,
-- same shape as .bags) so other characters and other Void addons can see it --
-- VoidGear's Spares tab judges spare gear in every bank (the user asked, 2026-11-03).
local function SnapshotCharacterBank()
    if not VoidBagsDB then return end
    -- a warband-only banker can't show the character bank: reading it there
    -- would save an empty bank over the real one (Codex Sol, 2026-11-03)
    if C_Bank and C_Bank.CanViewBank then
        local ok, can = pcall(C_Bank.CanViewBank, (Enum.BankType and Enum.BankType.Character) or 0)
        if ok and not can then return end
    end
    local key = VB:GetPlayerKey()
    VoidBagsDB.characters = VoidBagsDB.characters or {}
    if key and not VoidBagsDB.characters[key] and VB.SnapshotInventory then VB:SnapshotInventory() end
    local rec = key and VoidBagsDB.characters[key]
    if not rec then return end
    local items = {}
    for _, bag in ipairs(BANK_BAG_IDS) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not VoidLib.Secrets.IsSecret(info.itemID) then
                items[#items + 1] = {
                    id = info.itemID,
                    count = info.stackCount,
                    link = C_Container.GetContainerItemLink(bag, slot),
                    name = C_Item.GetItemNameByID(info.itemID),
                    quality = info.quality,
                    wb = VB.WarbandOK(bag, slot, info.itemID),
                    bag = bag,
                    slot = slot,
                }
            end
        end
    end
    rec.bank, rec.bankTime = items, time()
end

----------------------------------------------------------------------
-- Bank events
----------------------------------------------------------------------
local bankEf = CreateFrame("Frame")
bankEf:RegisterEvent("BANKFRAME_OPENED")
bankEf:RegisterEvent("BANKFRAME_CLOSED")
bankEf:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
bankEf:RegisterEvent("BAG_UPDATE")
bankEf:RegisterEvent("BAG_UPDATE_DELAYED")
pcall(function() bankEf:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED") end)
pcall(function() bankEf:RegisterEvent("BANK_BAG_SLOT_FLAGS_UPDATED") end)
pcall(function() bankEf:RegisterEvent("PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED") end)
bankEf:RegisterEvent("PLAYER_MONEY")
pcall(function() bankEf:RegisterEvent("BANK_TABS_CHANGED") end)
bankEf:RegisterEvent("PLAYER_REGEN_ENABLED")

local function RefreshBank()
    if not bankIsOpen or not bankFrame then return end
    if bankRefreshTimer then bankRefreshTimer:Cancel() end
    bankRefreshTimer = C_Timer.NewTimer(0.15, function()
        if bankIsOpen and bankFrame then
            RefreshBankBagIDs()
            LayoutBank(bankFrame.activeTab == "warband" and WARBAND_BAG_IDS or BANK_BAG_IDS)
            if bankFrame.UpdateBuyTabButton then bankFrame.UpdateBuyTabButton() end
            SnapshotWarbandBank()  -- keep the cross-char snapshot current after deposits/withdrawals
            SnapshotCharacterBank()
        end
    end)
end

bankEf:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        -- Finish what combat blocked: the real Hide on close, or Show + layout while open.
        if bankFrame then
            if bankIsOpen then
                if not bankFrame:IsShown() then bankFrame:Show(); VB.FitToScreen(bankFrame) end
                if bankLayoutPending then bankLayoutPending = false; RefreshBank() end
            elseif bankHidePending then
                bankFrame:Hide()
                bankFrame:SetAlpha(1)
                if bankFrame._mouseBlocker then bankFrame._mouseBlocker:Hide() end
            end
        end
        bankHidePending = false
        bankLayoutPending = false
        return
    end

    if event == "BANKFRAME_OPENED" then
        OnBankOpened()
        SnapshotWarbandBank()
        SnapshotCharacterBank()
        return
    end

    if event == "BANKFRAME_CLOSED" then
        OnBankClosed()
        return
    end

    -- Any bag/bank change while bank is open — refresh
    if bankIsOpen then
        RefreshBank()
    end
end)

----------------------------------------------------------------------
-- Hide Blizzard bank frame (move off-screen, don't actually Hide()
-- because hiding it tells the game the bank is closed)
----------------------------------------------------------------------
local function HideBlizzardBank()
    if not BankFrame then return end
    if blizzBankRevealed then return end  -- player asked to see it (buying a tab)
    hidingBlizzBank = true
    BankFrame:SetAlpha(0)
    BankFrame:ClearAllPoints()
    BankFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -5000, 0)
    BankFrame:EnableMouse(false)
    hidingBlizzBank = false
end

-- Keep Blizzard's bank PARKED. It re-anchors itself back on-screen (default
-- lower-center) whenever the tabbed bank updates -- e.g. after you move an item --
-- and VoidBags previously only re-hid it on BANKFRAME_OPENED, so it popped into
-- view mid-session ("bank jumps to the bottom"). This hook shoves it back off
-- screen any time something repositions it, except while blizzBankRevealed (the
-- Buy Tab flow). The hidingBlizzBank guard stops our own SetPoint from recursing.
if BankFrame then
    hooksecurefunc(BankFrame, "SetPoint", function()
        if hidingBlizzBank or blizzBankRevealed or not bankIsOpen then return end
        HideBlizzardBank()
    end)
end

local bankHideHooked = false
local bankHideEf = CreateFrame("Frame")
bankHideEf:RegisterEvent("BANKFRAME_OPENED")
bankHideEf:SetScript("OnEvent", function()
    if not bankHideHooked then
        C_Timer.After(0.05, HideBlizzardBank)
        bankHideHooked = true
    else
        HideBlizzardBank()
    end
end)

----------------------------------------------------------------------
-- The bank anywhere (the user, 2026-11-09: "I bought some recipes and I put them in the bank
-- but I can't remember which ones they are"): away from a banker, the Bank button shows your
-- bank and the warband bank as they were the last time you had them open, read-only, from
-- the snapshots above (VoidBagsDB.characters[key].bank, VoidBagsDB.warband). Grouped by item
-- type, so Recipes have their own section; search; your other characters' banks too.
----------------------------------------------------------------------
do
    local view, rows, which, filter
    local ICON, PER_ROW = 34, 10

    local function ago(t)
        if not t or t <= 0 then return "never" end
        local s = time() - t
        if s < 3600 then return math.max(1, math.floor(s / 60)) .. " min ago" end
        if s < 86400 then return math.floor(s / 3600) .. " h ago" end
        return math.floor(s / 86400) .. " days ago"
    end

    -- what to show: { items = {...}, time = t, label = "..." }
    local function source()
        if which == "warband" then
            local w = VoidBagsDB and VoidBagsDB.warband
            return { items = w and w.items or {}, time = w and w.timestamp, label = "Warband bank" }
        end
        local key = which or VB:GetPlayerKey()
        local rec = VoidBagsDB and VoidBagsDB.characters and VoidBagsDB.characters[key]
        local name = rec and VB:CharacterLabel(key, rec) or "?"
        return { items = rec and rec.bank or {}, time = rec and rec.bankTime, label = (name:match("^[^-]+") or name) .. "'s bank" }
    end

    local function classOf(id)
        local classID = select(6, C_Item.GetItemInfoInstant(id))
        local name = classID and C_Item.GetItemClassInfo(classID)
        return classID or 99, name or "Other"
    end

    -- recipes first: that's what this was asked for
    local ORDER = { [9] = 1, [7] = 2, [0] = 3, [5] = 4, [3] = 5, [4] = 6, [2] = 7, [1] = 8, [12] = 9, [15] = 10 }

    local function render()
        local src = source()
        view.title:SetText(VB.C_CYAN .. src.label .. "|r  " .. VB.C_DIM .. "as of " .. ago(src.time) .. "|r")
        -- merge stacks of the same item, then group by item type
        local q = filter and filter:GetText():lower() or ""
        local IF = VB.ItemFind
        local terms = IF and q ~= "" and IF.Terms(q)
        local merged, order = {}, {}
        for _, it in ipairs(src.items) do
            if it.id then
                local name = it.name or C_Item.GetItemNameByID(it.id) or ""
                if q == "" or name:lower():find(q, 1, true) or (terms and IF.Match(terms, q, name, it.id, it.link, true)) then
                    local m = merged[it.id]
                    if not m then
                        m = { id = it.id, link = it.link, name = name, quality = it.quality, count = 0 }
                        merged[it.id] = m
                        order[#order + 1] = m
                    end
                    m.count = m.count + (it.count or 1)
                end
            end
        end
        local groups, gorder = {}, {}
        for _, m in ipairs(order) do
            local cid, cname = classOf(m.id)
            local g = groups[cid]
            if not g then
                g = { id = cid, name = cname, list = {} }
                groups[cid] = g
                gorder[#gorder + 1] = g
            end
            table.insert(g.list, m)
        end
        table.sort(gorder, function(a, b) return (ORDER[a.id] or 50) < (ORDER[b.id] or 50) end)

        for _, r in ipairs(rows) do r:Hide() end
        local child, y, n = view.child, 0, 0
        local function row(i)
            local r = rows[i]
            if not r then
                r = CreateFrame("Button", nil, child)
                r:SetSize(ICON, ICON)
                r.icon = r:CreateTexture(nil, "ARTWORK")
                r.icon:SetAllPoints()
                r.count = r:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
                r.count:SetPoint("BOTTOMRIGHT", -2, 2)
                r.border = r:CreateTexture(nil, "BACKGROUND")
                r.border:SetPoint("TOPLEFT", -1, 1)
                r.border:SetPoint("BOTTOMRIGHT", 1, -1)
                r.border:SetColorTexture(0, 0, 0, 0)
                r:SetScript("OnEnter", function(self)
                    if not self.d then return end
                    VoidTip.Place(self)
                    if self.d.link then GameTooltip:SetHyperlink(self.d.link) else GameTooltip:SetItemByID(self.d.id) end
                    GameTooltip:Show()
                end)
                r:SetScript("OnLeave", function() GameTooltip:Hide() end)
                r:SetScript("OnClick", function(self)
                    if self.d and self.d.link and IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(self.d.link) end
                end)
                rows[i] = r
            end
            return r
        end
        local headers = view.headers
        for _, h in ipairs(headers) do h:Hide() end
        for gi, g in ipairs(gorder) do
            local h = headers[gi]
            if not h then
                h = child:CreateFontString(nil, "OVERLAY")
                VB:SetFont(h, 11, "")
                headers[gi] = h
            end
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 2, -y)
            h:SetText(VB.C_CYAN .. g.name .. "|r " .. VB.C_DIM .. "(" .. #g.list .. ")|r")
            h:Show()
            y = y + 18
            table.sort(g.list, function(a, b) return a.name < b.name end)
            for k, m in ipairs(g.list) do
                n = n + 1
                local r = row(n)
                r.d = m
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", ((k - 1) % PER_ROW) * (ICON + 4), -(y + math.floor((k - 1) / PER_ROW) * (ICON + 4)))
                r.icon:SetTexture(C_Item.GetItemIconByID(m.id))
                r.count:SetText(m.count > 1 and m.count or "")
                local c = m.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[m.quality]
                if c and m.quality >= 2 then r.border:SetColorTexture(c.r, c.g, c.b, 0.7) else r.border:SetColorTexture(0, 0, 0, 0) end
                r:Show()
            end
            y = y + math.ceil(#g.list / PER_ROW) * (ICON + 4) + 6
        end
        if #gorder == 0 then
            view.empty:SetText(src.time and (q ~= "" and "Nothing matches." or "Empty.")
                or "Not seen yet: open this bank once at a banker and VoidBags remembers it.")
            view.empty:Show()
        else
            view.empty:Hide()
        end
        child:SetHeight(math.max(10, y))
    end

    local function charMenu(owner)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        MenuUtil.CreateContextMenu(owner, function(_, root)
            local me = VB:GetPlayerKey()
            local any = false
            for key, data in pairs(VoidBagsDB and VoidBagsDB.characters or {}) do
                if key ~= me and data.bank and #data.bank > 0 then
                    any = true
                    root:CreateButton(VB:CharacterLabel(key, data), function() which = key; render() end)
                end
            end
            if not any then root:CreateTitle("No other character's bank seen yet") end
        end)
    end

    local function create()
        view = CreateFrame("Frame", "VoidBagsBankView", UIParent, "BackdropTemplate")
        view:SetSize(PER_ROW * (ICON + 4) + 44, 470)
        view:SetPoint("CENTER", 0, 40)
        view:SetFrameStrata("HIGH")
        view:SetClampedToScreen(true)
        view:SetMovable(true)
        view:EnableMouse(true)
        view:RegisterForDrag("LeftButton")
        view:SetScript("OnDragStart", view.StartMoving)
        view:SetScript("OnDragStop", view.StopMovingOrSizing)
        ns.Move(view, { db = function() return VoidBagsDB end, key = "bankView" })   -- drag + kept after a restart (VoidMove.lua)
        VB:CreateBackdrop(view, "transparent")
        view:SetBackdropColor(0.04, 0.04, 0.06, 0.96)
        tinsert(UISpecialFrames, "VoidBagsBankView")   -- Esc closes it
        view.title = view:CreateFontString(nil, "OVERLAY")
        VB:SetFont(view.title, 13, "")
        view.title:SetPoint("TOPLEFT", 12, -10)
        local close = CreateFrame("Button", nil, view, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)

        local function tab(label, x, onClick)
            local b = CreateFrame("Button", nil, view, "BackdropTemplate")
            b:SetSize(100, 18)
            b:SetPoint("TOPLEFT", x, -34)
            VB:CreateBackdrop(b, "section")
            b.text = b:CreateFontString(nil, "OVERLAY")
            VB:SetFont(b.text, 10, "")
            b.text:SetPoint("CENTER")
            b.text:SetText(label)
            b:SetScript("OnClick", onClick)
            return b
        end
        tab("Your bank", 12, function() which = nil; render() end)
        tab("Warband bank", 116, function() which = "warband"; render() end)
        tab("Other characters", 220, function(self) charMenu(self) end)

        filter = CreateFrame("EditBox", nil, view, "InputBoxTemplate")
        filter:SetSize(80, 18)
        filter:SetPoint("TOPRIGHT", -16, -34)
        filter:SetAutoFocus(false)
        filter:SetScript("OnTextChanged", function() render() end)
        filter:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local hint = filter:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("LEFT", 4, 0)
        hint:SetText("Search")
        filter:HookScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)

        local sf = CreateFrame("ScrollFrame", nil, view, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 12, -62)
        sf:SetPoint("BOTTOMRIGHT", -30, 26)
        view.child = CreateFrame("Frame", nil, sf)
        view.child:SetSize(PER_ROW * (ICON + 4), 10)
        sf:SetScrollChild(view.child)
        view.headers = {}
        rows = {}
        view.empty = view:CreateFontString(nil, "OVERLAY")
        VB:SetFont(view.empty, 11, "")
        view.empty:SetPoint("TOP", 0, -90)
        view.empty:SetWidth(PER_ROW * (ICON + 4) - 20)
        view.empty:SetTextColor(0.6, 0.6, 0.65)
        local foot = view:CreateFontString(nil, "OVERLAY")
        VB:SetFont(foot, 10, "")
        foot:SetPoint("BOTTOMLEFT", 12, 8)
        foot:SetText(VB.C_DIM .. "Read-only, as it was the last time you opened it. Shift-click links an item.|r")
        view:SetScript("OnShow", function() render() end)
        view:Hide()
    end

    -- the Bank button (VoidBags.lua's title bar): at a banker the real bank is already up
    function VB:ToggleBankView()
        if bankIsOpen then return end
        if not view then create() end
        view:SetShown(not view:IsShown())
    end
end
