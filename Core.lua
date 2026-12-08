-- VoidSpy hook: enable with /vspy enable VoidBags  (no-op if VoidSpy missing/disabled)
-- Borders are one screen pixel (tools/cmd/pixelfix, 2026-11-09). WoW snaps each border
-- piece to the pixel grid, and a thin line on a fractional position can snap to 0 px: a side
-- of a box vanishes. VoidPX() asks for one real pixel, and the hook below (installed once, by
-- the first Void addon loaded) turns snapping off on the edges of flat WHITE8X8 borders, like
-- Blizzard's NineSliceUtil.DisableSharpening, so a 1 px line always covers a pixel. It also
-- moves the border 1/8 px up-left: a side sitting exactly on a pixel's middle (a box centred
-- in an odd-width window) covered no pixel and vanished (2026-11-12).
local function VoidPX()
    local s = UIParent and UIParent:GetEffectiveScale()
    if s and s > 0 and PixelUtil and PixelUtil.GetPixelToUIUnitFactor then return PixelUtil.GetPixelToUIUnitFactor() / s end
    return 1
end
if not _G.__VoidBorderHook2 and hooksecurefunc and NineSliceUtil and NineSliceUtil.ApplyLayout then
    _G.__VoidBorderHook2 = true
    local EDGES = { "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
                    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner" }
    hooksecurefunc(NineSliceUtil, "ApplyLayout", function(c)
        local i = type(c) == "table" and c.backdropInfo
        local e = i and i.edgeFile
        if type(e) ~= "string" or not e:lower():find("white8x8", 1, true) or (tonumber(i.edgeSize) or 0) > 3 then return end
        for _, k in ipairs(EDGES) do
            local t = c[k]
            if t and t.SetSnapToPixelGrid then
                t:SetSnapToPixelGrid(false)
                t:SetTexelSnappingBias(0)
            end
        end
        -- the corners hold the box's own points; the edges and the background hang off them
        local sc = c.GetEffectiveScale and c:GetEffectiveScale()
        if not (sc and sc > 0 and PixelUtil and PixelUtil.GetPixelToUIUnitFactor) then return end
        local d = PixelUtil.GetPixelToUIUnitFactor() / sc / 8
        for n = 5, 8 do
            local t = c[EDGES[n]]
            if t and t.GetNumPoints and t:GetNumPoints() == 1 then
                local p, rel, rp, x, y = t:GetPoint(1)
                if rel == c then
                    t:ClearAllPoints()
                    t:SetPoint(p, c, rp, (x or 0) - d, (y or 0) + d)
                end
            end
        end
    end)
end
local function dbg(fmt, ...) if VoidSpy and VoidSpy.Log then VoidSpy:Log("VoidBags", fmt, ...) end end

----------------------------------------------------------------------
-- VoidBags: Core — palette, utilities, config, saved variables
----------------------------------------------------------------------
local ADDON_NAME, VB = ...
_G.VoidBags = VB

-- Settings and protected items are per character (CharSettings.lua); window
-- positions and sizes stay shared. Alt inventories, warband and guild bank
-- snapshots, and manual category choices stay account-wide.
VB.CharSettings.Register(ADDON_NAME, "VoidBagsDB", { "config", "protected" },
    { "config.position", "config.size", "config.bankPosition", "config.bankSize", "config.guildPosition" })

----------------------------------------------------------------------
-- Palette (matches VoidUI)
----------------------------------------------------------------------
VB.palette = {
    accent    = { 0.00, 0.78, 1.00 },     -- cyan
    accentDim = { 0.00, 0.78, 1.00, 0.3 },
    text      = { 0.92, 0.92, 0.95 },      -- off-white
    textDim   = { 0.55, 0.55, 0.62 },      -- purple-grey
    textDark  = { 0.40, 0.40, 0.45 },
    green     = { 0.10, 0.80, 0.35 },
    red       = { 1.00, 0.30, 0.30 },
    yellow    = { 1.00, 0.84, 0.00 },
    orange    = { 1.00, 0.50, 0.00 },
    purple    = { 0.64, 0.21, 0.93 },
    bg        = { 0.05, 0.05, 0.05, 0.92 },
    bgLight   = { 0.08, 0.08, 0.10, 0.92 },
    border    = { 0.15, 0.15, 0.15, 1 },
    borderAccent = { 0.00, 0.78, 1.00, 0.5 },
}

VB.QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62 }, -- Poor (grey)
    [1] = { 1.00, 1.00, 1.00 }, -- Common (white)
    [2] = { 0.12, 1.00, 0.00 }, -- Uncommon (green)
    [3] = { 0.00, 0.44, 0.87 }, -- Rare (blue)
    [4] = { 0.64, 0.21, 0.93 }, -- Epic (purple)
    [5] = { 1.00, 0.50, 0.00 }, -- Legendary (orange)
    [6] = { 0.90, 0.80, 0.50 }, -- Artifact
    [7] = { 0.00, 0.80, 1.00 }, -- Heirloom
    [8] = { 0.00, 0.80, 1.00 }, -- WoW Token
}

----------------------------------------------------------------------
-- Color strings
----------------------------------------------------------------------
VB.C_CYAN   = "|cff00c7ff"
VB.C_WHITE  = "|cffebebf2"
VB.C_DIM    = "|cff8c8c9e"
VB.C_GREEN  = "|cff19cc59"
VB.C_RED    = "|cffff4d4d"
VB.C_GOLD   = "|cffffd700"
VB.C_SILVER = "|cffc0c0c0"
VB.C_COPPER = "|cffeda55f"
VB.C_ORANGE = "|cffff8000"
VB.C_PURPLE = "|cffa335ee"

----------------------------------------------------------------------
-- Font
----------------------------------------------------------------------
VB.FONT = "Fonts\\FRIZQT__.TTF"
VB.FONT_BOLD = "Fonts\\ARIALN.TTF"

function VB:SetFont(fs, size, flags)
    fs:SetFont(self.FONT, size or 11, flags or "")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
end

----------------------------------------------------------------------
-- Backdrop
----------------------------------------------------------------------
local BACKDROP_INFO = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = VoidPX(),
}

function VB:CreateBackdrop(frame, style)
    frame:SetBackdrop(BACKDROP_INFO)
    if style == "transparent" then
        frame:SetBackdropColor(0.05, 0.05, 0.07, 0.85)
        frame:SetBackdropBorderColor(VB.palette.accent[1], VB.palette.accent[2], VB.palette.accent[3], 0.5)
    elseif style == "section" then
        frame:SetBackdropColor(0.06, 0.06, 0.08, 0.6)
        frame:SetBackdropBorderColor(0.12, 0.12, 0.14, 0.8)
    else
        frame:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
        frame:SetBackdropBorderColor(0.15, 0.15, 0.15, 1)
    end
end

----------------------------------------------------------------------
-- Utility
----------------------------------------------------------------------
function VB:FormatMoney(copper)
    if not copper or copper == 0 then return "0" end
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    if gold > 0 then
        return VB.C_GOLD .. gold .. "g|r"
    elseif silver > 0 then
        return VB.C_SILVER .. silver .. "s|r"
    else
        return VB.C_COPPER .. copper .. "c|r"
    end
end

-- The money you hold, every coin like Blizzard's bags ("1,234g 45s 12c"): the bag footer.
-- FormatMoney above stays short for prices. The user, 2026-11-09: "blizz bags correctly show
-- gold, silver and copper i have, ours does not".
function VB:FormatMoneyFull(copper)
    copper = math.floor(tonumber(copper) or 0)
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    local parts = {}
    if gold > 0 then
        local g = BreakUpLargeNumbers and BreakUpLargeNumbers(gold) or tostring(gold)
        parts[#parts + 1] = VB.C_GOLD .. g .. "g|r"
    end
    if gold > 0 or silver > 0 then parts[#parts + 1] = VB.C_SILVER .. silver .. "s|r" end
    parts[#parts + 1] = VB.C_COPPER .. cop .. "c|r"
    return table.concat(parts, " ")
end

function VB:FormatNumber(n)
    if not n then return "0" end
    if n >= 1000000 then
        return string.format("%.1fM", n / 1000000)
    elseif n >= 1000 then
        return string.format("%.1fK", n / 1000)
    end
    return tostring(math.floor(n))
end

-- Player key: prefer GUID (immune to rename/transfer collisions). Falls back
-- to Name-Realm for displays/UI. GUID may be unavailable very early in login,
-- so cache both forms and migrate-on-first-GUID for legacy data.
function VB:GetPlayerKey()
    local guid = UnitGUID("player")
    if guid then return guid end
    -- Login race: GUID not yet ready. Use display key for this session.
    return self:GetPlayerDisplayKey()
end

function VB:GetPlayerDisplayKey()
    local name = UnitName("player") or "?"
    local realm = GetRealmName() or "?"
    return name .. "-" .. realm
end

----------------------------------------------------------------------
-- Config defaults
----------------------------------------------------------------------
VB.defaults = {
    iconSize = 37,
    columns = 12,
    spacing = 3,
    sectionSpacing = 8,
    showBagBar = true,
    showItemLevel = true,
    showMarkers = true,
    showAHValue = true,
    ahThresholdRatio = 3,
    ahThresholdFloor = 50,  -- gold
    autoSellJunk = true,
    autoRepair = true,
    useGuildRepair = true,
    repairCostCap = 0,            -- 0 = no cap; otherwise max copper to spend per repair (personal funds only)
    showIncome = false,           -- the income box on screen (Income.lua); click the bag window's gold to show it
    openWithCharacter = false,    -- bags open (and close) with the character window (CurseForge comment, 2026-12-07)
    sortOrder = { "Swap", "GearSets", "Equipment", "Tools", "Warband", "Cosmetic", "Flasks", "Potions", "Food", "Camping", "Knowledge", "Consumables", "QuestItems", "Keys", "Delves", "AlchemyMats", "CookingMats", "JewelcraftingMats", "MyProfMats", "Craftable", "SellableReagents", "Junk", "Misc" },
    position = nil,
    bankPosition = nil,
}

----------------------------------------------------------------------
-- Saved variables init
----------------------------------------------------------------------
function VB:InitDB()
    VoidBagsDB = VoidBagsDB or {}
    VoidBagsDB.config = VoidBagsDB.config or {}
    VoidBagsDB.characters = VoidBagsDB.characters or {}
    VoidBagsDB.warband = VoidBagsDB.warband or {}
    VoidBagsDB.protected = VoidBagsDB.protected or {}

    VoidBagsCharDB = VoidBagsCharDB or {}

    for k, v in pairs(self.defaults) do
        if VoidBagsDB.config[k] == nil then
            VoidBagsDB.config[k] = v
        end
    end

    -- Migrate sortOrder: insert any missing default categories so users
    -- with old saved configs see the new Flasks/Potions/Food/per-prof lanes.
    local existing = VoidBagsDB.config.sortOrder or {}
    local existingSet = {}
    for _, c in ipairs(existing) do existingSet[c] = true end
    local migrated = false
    for _, c in ipairs(self.defaults.sortOrder) do
        if not existingSet[c] then
            -- Insert each new category at the position from defaults
            existing[#existing + 1] = c
            migrated = true
        end
    end
    if migrated then
        -- Your order stays; each NEW category goes in right after the one before it in the default order (2026-11-25:
        -- this used to rebuild the whole list in default order and throw any order you had away)
        local ordered = {}
        for _, c in ipairs(existing) do if existingSet[c] then ordered[#ordered + 1] = c end end
        local have = {}
        for _, c in ipairs(ordered) do have[c] = true end
        local prev
        for _, c in ipairs(self.defaults.sortOrder) do
            if not have[c] then
                local at = #ordered + 1
                if prev then
                    for i, x in ipairs(ordered) do if x == prev then at = i + 1 end end
                else
                    at = 1
                end
                table.insert(ordered, at, c)
                have[c] = true
            end
            prev = c
        end
        VoidBagsDB.config.sortOrder = ordered
    end

    self.config = VoidBagsDB.config
    -- "Use Blizzard's bags" (Settings, 2026-11-25): VoidBags stays out of the way from the first moment, so Blizzard's
    -- bags are never hidden (a CurseForge comment: "not being able to ... look at my bags normally")
    self._useBlizzardBags = (self.config.useBlizzardBags or self:InNewPlayerTutorial()) and true or nil
end

-- Blizzard's new-player tutorial (retail, Exile's Reach) is running. It points its arrows at Blizzard's own bag
-- slots ("drag this gear to your character", "sell the grey item") and listens to those bags opening and closing;
-- with VoidBags hiding them, the arrows pointed at nothing and the client FROZE three times on the laptop
-- (2026-12-02: opening the bag twice, then clicking the tutorial vendor Quartermaster Richter; one thread at 100%,
-- no frames drawn; no freeze with VoidBags off). So during the tutorial VoidBags steps aside and Blizzard's bags
-- are used; VB:CheckTutorial() hands the bags back once it's over. WoW Forever has no such tutorial.
function VB:InNewPlayerTutorial()
    if (select(4, GetBuildInfo()) or 0) < 100000 then return false end
    local npe = _G.NewPlayerExperience
    if type(npe) == "table" and type(npe.GetIsActive) == "function" then
        return npe:GetIsActive() and true or false
    end
    -- the tutorial addon isn't loaded yet (early in login): the game's own "new player" restriction decides
    return C_PlayerInfo and C_PlayerInfo.IsPlayerNPERestricted and C_PlayerInfo.IsPlayerNPERestricted() and true or false
end

-- Re-checked on entering the world, level-ups and zone changes: the tutorial ended -> VoidBags again (the player's
-- own "Use Blizzard's bags" setting still wins).
function VB:CheckTutorial()
    local was = self._tutorialBags
    local now = self:InNewPlayerTutorial()
    self._tutorialBags = now or nil
    if now and not self._useBlizzardBags then
        self._useBlizzardBags = true
        if self.CloseBags then self:CloseBags() end
        print(self.C_CYAN .. "[VoidBags]|r The new-player tutorial uses Blizzard's bags: VoidBags steps aside until it's done.")
    elseif was and not now and not (self.config and self.config.useBlizzardBags) then
        self._useBlizzardBags = nil
        if CloseAllBags then CloseAllBags() end
        print(self.C_CYAN .. "[VoidBags]|r The new-player tutorial is done: VoidBags has your bags again (press B).")
    end
end

-- the tutorial ends on a level-up past it, leaving Exile's Reach, or the game turning tutorials off; its own handlers
-- run on the same events, so look a moment later
do
    local tf = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA" }) do pcall(tf.RegisterEvent, tf, e) end
    tf:SetScript("OnEvent", function() C_Timer.After(1, function() VB:CheckTutorial() end) end)
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("TutorialManager.TutorialsDisabled", function()
            C_Timer.After(1, function() VB:CheckTutorial() end)
        end, tf)
    end
end

function VB:GetConfig(key)
    -- Explicit nil check, NOT `or`: a saved value of `false` is valid and must win.
    -- `self.config[key] or self.defaults[key]` turns every unchecked (false) toggle
    -- back on, because `false or <true default>` evaluates to true.
    if self.config and self.config[key] ~= nil then
        return self.config[key]
    end
    return self.defaults[key]
end

----------------------------------------------------------------------
-- External API detection
----------------------------------------------------------------------
function VB:GetGearScore(itemLink)
    if VoidGearScore and VoidGearScore.Calc then
        return VoidGearScore.Calc(itemLink)
    end
    if VoidUI and VoidUI.gearScore and VoidUI.gearScore.calc then
        return VoidUI.gearScore.calc(itemLink)
    end
    return nil
end

function VB:GetGearCeiling(bag, slot)
    if VoidUI and VoidUI.gearCeiling and VoidUI.gearCeiling.forBag then
        return VoidUI.gearCeiling.forBag(bag, slot)
    end
    return nil
end

function VB:GetAHPrice(itemID)
    if VoidUI and VoidUI.AH and VoidUI.AH.GetPrice then
        -- a METHOD call: VoidUI.AH.GetPrice(itemID) passed the item as `self` and no item, so VoidBags never got a
        -- VoidAH price and the $ marker / AH value never showed (found 2026-11-20)
        return VoidUI.AH:GetPrice(itemID)
    end
    if VoidUIAuctionDB and VoidUIAuctionDB.prices then
        return VoidUIAuctionDB.prices[itemID]
    end
    return nil
end

----------------------------------------------------------------------
-- Player profession cache
----------------------------------------------------------------------
VB.playerProfs = {}

function VB:UpdateProfessions()
    wipe(self.playerProfs)
    -- GetProfessions returns sparse positional values: prof1, prof2, archaeology (removed
    -- in 12.0), fishing, cooking, and on WoW Forever First Aid after them.
    -- ipairs stops at the first nil, so index each explicitly.
    local raw = { GetProfessions() }
    for i = 1, 8 do
        local idx = raw[i]
        if idx then
            local name, _, _, _, _, _, skillLine = GetProfessionInfo(idx)
            if name then
                self.playerProfs[name] = true
                if skillLine then
                    self.playerProfs[skillLine] = true
                end
            end
        end
    end

    -- Save professions to cross-char DB for alt detection
    local key = self:GetPlayerKey()
    if VoidBagsDB and VoidBagsDB.characters then
        VoidBagsDB.characters[key] = VoidBagsDB.characters[key] or {}
        VoidBagsDB.characters[key].professions = {}
        for name in pairs(self.playerProfs) do
            VoidBagsDB.characters[key].professions[name] = true
        end
    end
end

-- foreverUsers (optional, WoW Forever): { [profName] = true } from ForeverReagents.lua -- the
-- professions with a Forever recipe that uses the item; checked before the subclass guess.
function VB:AltHasProfessionFor(subClassName, foreverUsers)
    if not VoidBagsDB or not VoidBagsDB.characters then return false, nil end
    local myKey = self:GetPlayerKey()

    for charKey, charData in pairs(VoidBagsDB.characters) do
        if charKey ~= myKey and charData.professions then
            for profName in pairs(charData.professions) do
                if foreverUsers and foreverUsers[profName] then return true, charKey end
                if profName and type(profName) == "string" then
                    local found = false
                    -- Check if this profession uses this reagent subclass
                    local PROF_MAP = {
                        ["Blacksmithing"] = { ["Metal & Stone"] = true, ["Ore"] = true, ["Reagent"] = true, ["Parts"] = true },
                        ["Enchanting"] = { ["Enchanting"] = true },
                        ["Alchemy"] = { ["Herb"] = true, ["Elemental"] = true },
                        ["Herbalism"] = { ["Herb"] = true },
                        ["Mining"] = { ["Metal & Stone"] = true, ["Ore"] = true },
                        ["Skinning"] = { ["Leather"] = true, ["Cloth"] = true },
                        ["Leatherworking"] = { ["Leather"] = true, ["Cloth"] = true },
                        ["Tailoring"] = { ["Cloth"] = true },
                        ["Jewelcrafting"] = { ["Gem"] = true, ["Metal & Stone"] = true, ["Jewelcrafting"] = true },
                        ["Inscription"] = { ["Herb"] = true, ["Inscription"] = true },
                        ["Engineering"] = { ["Parts"] = true, ["Metal & Stone"] = true, ["Engineering"] = true },
                        ["Cooking"] = { ["Cooking"] = true, ["Meat"] = true, ["Fish"] = true },
                    }
                    local profReagents = PROF_MAP[profName]
                    if profReagents and profReagents[subClassName] then
                        return true, charKey
                    end
                end
            end
        end
    end
    return false, nil
end
