-- Caisse Faveur: adds to a Waylaid Crate's tooltip ("Caisse détournée") the Trader's Favor
-- ("Faveur marchande", currency 3402) it gives once sealed and turned in, the same to a sealed
-- crate's, and to a Craftsman's Writ's tooltip ("Commission d'artisan") the reputation its quest
-- gives.

local ADDON, ns = ...

local CURRENCY_ID = 3402
ns.CURRENCY_ID = CURRENCY_ID

-- WoW Forever has no global GetItemInfo, only the C_Item one. Same precaution for the icon and
-- the chat link.
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local InsertLink = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink

function ns.ItemIcon(itemID)
    return GetIcon and GetIcon(itemID) or 134400 -- question mark
end

-- Puts the item's link in the open chat box, if the item is cached.
function ns.LinkInChat(itemID)
    local _, link = GetItemInfo(itemID)
    if link and InsertLink then InsertLink(link) end
end

-- Grid from the Mamytwink guide, for crates missing from Crates.lua: raw-material crates give
-- half of processed-material ones.
local GRID = {
    apprentice = { raw = 5,  processed = 10 },
    journeyman = { raw = 10, processed = 20 },
    expert     = { raw = 15, processed = 30 },
    artisan    = { raw = 20, processed = 40 },
}

-- Crates missing from the table: guess from the name, shown with a "~".
local CRATE_PREFIXES = { "^Caisse détournée", "^Waylaid Crate" }
local RANKS = {
    { "apprenti", "apprentice" }, { "compagnon", "journeyman" },
    { "expert", "expert" }, { "artisan", "artisan" },
}
local RANK_KEYS = { "apprentice", "journeyman", "expert", "artisan" }
local RAW_WORDS = { "plante", "minerai", "textile", "curiosit", "herb", "ore", "curio" }

local function guessFromName(name)
    local isCrate = false
    for _, prefix in ipairs(CRATE_PREFIXES) do
        if name:find(prefix) then isCrate = true break end
    end
    -- The plain "Waylaid Crate" has no rank: its cargo is only known once its label is read.
    if not isCrate or not name:find(":") then return nil end

    local lower = name:lower()
    local rank
    for i, words in ipairs(RANKS) do
        if lower:find(words[1], 1, true) or lower:find(words[2], 1, true) then
            rank = RANK_KEYS[i]
            break
        end
    end
    if not rank then return nil end

    local raw = false
    for _, word in ipairs(RAW_WORDS) do
        if lower:find(word, 1, true) then raw = true break end
    end
    local amounts = GRID[rank]
    return amounts and amounts[raw and "raw" or "processed"] or "?"
end

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function currencyLabel()
    local name, icon = "Faveur marchande", nil
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(CURRENCY_ID)
    if info then
        name = info.name or name
        icon = info.iconFileID
    end
    return name, icon and (" |T" .. icon .. ":0|t") or ""
end

-- Craftsman's Writs ("Commission d'artisan : ..."): each starts a daily quest whose reputation
-- goes to the Azeroth Commerce Authority (Alliance) or Durotar Supply & Logistics (Horde).
-- Amounts by rank from the Wowhead guide "Craftsman's Writs" (patch 1.60.1); the quest and the
-- item it asks for come from Writs.lua.
local WRIT_RANGES = {
    { first = 264011, last = 264055, rep = 75 },  -- Journeyman
    { first = 264056, last = 264115, rep = 125 }, -- Expert
    { first = 264116, last = 264160, rep = 200 }, -- Artisan
}
local WRIT_FACTIONS = {
    Alliance = { id = 2586, name = "Administration commerciale d’Azeroth" },
    Horde    = { id = 2587, name = "Transports logistiques Durotar" },
}

-- Reputation and rank index (1 Journeyman, 2 Expert, 3 Artisan) of a writ, or nil.
local function writReputation(itemID)
    for rank, range in ipairs(WRIT_RANGES) do
        if itemID >= range.first and itemID <= range.last then return range.rep, rank end
    end
end
ns.WritReputation = writReputation

-- Whether the writ's daily quest was already turned in since the daily reset.
local function writDoneToday(itemID)
    local writ = ns.WRITS and ns.WRITS[itemID]
    return writ ~= nil and C_QuestLog ~= nil and C_QuestLog.IsQuestFlaggedCompleted ~= nil
        and C_QuestLog.IsQuestFlaggedCompleted(writ[1]) == true
end
ns.WritDoneToday = writDoneToday

-- Where a writ is turned in: zone name (localized when the game knows the map), its level
-- range, and the NPC's name when known. nil when the turn-in isn't known yet.
local zoneNames = {}
local function writTurnIn(itemID)
    local turnIn = ns.WRIT_TURNINS and ns.WRIT_TURNINS[itemID]
    local zone = turnIn and ns.ZONES[turnIn[1]]
    if not zone then return nil end
    local mapID = turnIn[1]
    if not zoneNames[mapID] then
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
        zoneNames[mapID] = info and type(info.name) == "string" and info.name ~= "" and info.name or zone[1]
    end
    return zoneNames[mapID], zone[2], zone[3], turnIn[2]
end
ns.WritTurnIn = writTurnIn

-- Color of a zone's level for this character, like quest titles: red when far too high.
local function zoneLevelColor(minLevel)
    if GetQuestDifficultyColor then
        local c = GetQuestDifficultyColor(minLevel)
        if c then return c.r, c.g, c.b end
    end
    local diff = minLevel - UnitLevel("player")
    if diff >= 5 then return 1, 0.1, 0.1 elseif diff >= 3 then return 1, 0.5, 0.25 end
    return 1, 1, 1
end
ns.ZoneLevelColor = zoneLevelColor

local function writFactionName()
    local faction = WRIT_FACTIONS[UnitFactionGroup("player")] or WRIT_FACTIONS.Alliance
    local name
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(faction.id)
        name = data and data.name
    elseif GetFactionInfoByID then
        name = GetFactionInfoByID(faction.id)
    end
    if type(name) == "string" and name ~= "" and not isSecret(name) then return name end
    return faction.name
end

-- Unit price at the Auction House from Auctionator's public API, or nil.
local function auctionPrice(itemID)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.GetAuctionPriceByItemID) then return nil end
    local ok, price = pcall(api.GetAuctionPriceByItemID, ADDON, itemID)
    if ok and type(price) == "number" and price > 0 then return price end
end
ns.AuctionPrice = auctionPrice

-- Whether Auctionator saw the item at the Auction House today. Its price stays known for weeks
-- after the last listing is gone, so a price alone doesn't mean it's for sale. True when the
-- installed Auctionator can't tell, so that nothing is hidden by mistake. Market.lua refines it
-- with what the searches made since show.
function ns.AuctionSeenToday(itemID)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.GetAuctionAgeByItemID) then return true end
    local ok, age = pcall(api.GetAuctionAgeByItemID, ADDON, itemID)
    if not ok then return true end
    return age == 0
end

-- First letter in capitals: "élixir de sagesse" -> "Élixir de sagesse". string.upper only knows
-- ASCII, so the accented lowercase letters French starts words with are mapped by hand.
local UPPER = {
    ["à"] = "À", ["â"] = "Â", ["ç"] = "Ç", ["é"] = "É", ["è"] = "È", ["ê"] = "Ê", ["ë"] = "Ë",
    ["î"] = "Î", ["ï"] = "Ï", ["ô"] = "Ô", ["ù"] = "Ù", ["û"] = "Û", ["œ"] = "Œ",
}
function ns.Capitalize(text)
    if type(text) ~= "string" or text == "" then return text end
    if text:byte(1) < 128 then return text:sub(1, 1):upper() .. text:sub(2) end
    local first = text:match("^[\192-\255][\128-\191]*")
    return (first and UPPER[first] or first or "") .. text:sub(#(first or "") + 1)
end

-- Text for comparing names: lowercase, accented capitals included, and one kind of apostrophe.
local LOWER = {}
for lower, upper in pairs(UPPER) do LOWER[upper] = lower end
function ns.Normalize(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("’", "'"):lower()
    return (text:gsub("[\192-\255][\128-\191]*", LOWER))
end

local CoinText = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
ns.CoinText = CoinText

local function itemName(itemID)
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
        or GetItemInfo(itemID)
    if type(name) == "string" and not isSecret(name) then return name end
    -- Not cached yet: ask for it, the next hover will have it.
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return "objet " .. itemID
end

-- What fills a known crate: one line per bundle, the cheapest at the AH in green, with how many
-- of it are in the bags when some are.
local function addFillLines(tooltip, crate, crateID)
    local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    local best, fillCost = ns.CrateBestFill(crate)
    tooltip:AddLine("Remplissage (un au choix)", 1, 0.82, 0)
    for i, fill in ipairs(crate.fills) do
        local id, count = fill[1], fill[2]
        local have = GetCount(id) or 0
        local left = ("  %d × %s"):format(count, itemName(id))
        if have > 0 then left = left .. (" |cff%s(%d en sac)|r"):format(have >= count and "20ff20" or "a0a0a0", have) end
        local unit = auctionPrice(id)
        local right = unit and CoinText(unit * count) or "|cff808080pas de prix|r"
        local r, g, b = 1, 1, 1
        if i == best then r, g, b = 0.13, 1, 0.13 end
        tooltip:AddDoubleLine(left, right, r, g, b, 1, 1, 1)
    end
    -- Favor per gold with the cheapest fill: for a crate already owned, the fill alone; to compare
    -- with the Caisses tab, the crate bought too.
    if fillCost then
        local cratePrice = crateID and auctionPrice(crateID)
        local right = ("|cff20ff20%.1f|r remplissage seul"):format(crate.favor / math.max(fillCost, 1) * 10000)
        if cratePrice then
            right = right .. ("  ·  %.1f avec la caisse"):format(crate.favor / ((fillCost + cratePrice) / 10000))
        end
        tooltip:AddDoubleLine("Faveur/po", right, 1, 0.82, 0, 1, 1, 1)
    end
end

local function addFavorLine(tooltip, itemID)
    local crate = ns.CRATES[itemID]
    local amount, guessed = crate and crate.favor, false
    if not amount then
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
            or GetItemInfo(itemID)
        if type(name) ~= "string" or isSecret(name) then return false end
        amount = guessFromName(name)
        if not amount then return false end
        guessed = amount ~= "?"
    end

    local name, icon = currencyLabel()
    tooltip:AddDoubleLine(name, (guessed and "~" or "") .. amount .. icon, 1, 0.82, 0, 1, 1, 1)
    if crate then addFillLines(tooltip, crate, itemID) end
    return true
end

-- Sealed crate: the favor it gives once turned in, learned in game (Sealed.lua), else the range
-- of its rank with a "~".
local function addSealedLine(tooltip, itemID)
    local favor, low, high = ns.SealedFavor(itemID)
    if favor == nil then return false end
    local name, icon = currencyLabel()
    if favor then
        tooltip:AddDoubleLine(name, favor .. icon, 1, 0.82, 0, 1, 1, 1)
    else
        local text = not low and "?" or low == high and ("~" .. low) or ("~" .. low .. "-" .. high)
        tooltip:AddDoubleLine(name, text .. icon, 1, 0.82, 0, 1, 1, 1)
        tooltip:AddLine("Montant exact connu après le remplissage ou la remise d'une caisse de ce type.",
            0.5, 0.5, 0.5, true)
    end
    return true
end

local function addWritLines(tooltip, itemID)
    local rep = writReputation(itemID)
    if not rep then return false end
    local writ = ns.WRITS and ns.WRITS[itemID]
    local wantedID, count = writ and writ[2], writ and writ[3] or 1

    if writDoneToday(itemID) then
        tooltip:AddDoubleLine(writFactionName(), "+" .. rep .. " (faite aujourd'hui)", 1, 0.82, 0, 0.5, 0.5, 0.5)
    else
        tooltip:AddDoubleLine(writFactionName(), "+" .. rep .. " réputation", 1, 0.82, 0, 0.3, 1, 0.3)
    end
    if not wantedID then return true end

    local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    local have = math.min(GetCount(wantedID) or 0, count)
    local r, g, b = 1, 0.31, 0.31
    if have >= count then r, g, b = 0.13, 1, 0.13 end
    tooltip:AddDoubleLine("Demande", string.format("%s  %d/%d", itemName(wantedID), have, count),
        1, 0.82, 0, r, g, b)

    local zone, minLevel, maxLevel, npc = writTurnIn(itemID)
    if zone then
        local zr, zg, zb = zoneLevelColor(minLevel)
        tooltip:AddDoubleLine("Remise", string.format("%s%s (%d-%d)", npc and (npc .. ", ") or "", zone,
            minLevel, maxLevel), 1, 0.82, 0, zr, zg, zb)
    else
        tooltip:AddDoubleLine("Remise", "inconnue", 1, 0.82, 0, 0.5, 0.5, 0.5)
    end

    local unit = auctionPrice(wantedID)
    if unit then
        local cost = unit * count
        tooltip:AddDoubleLine("Prix HV", CoinText(cost), 1, 0.82, 0, 1, 1, 1)
    end
    return true
end

local function addLine(tooltip, itemID)
    if type(itemID) ~= "number" or isSecret(itemID) then return end
    if addWritLines(tooltip, itemID) or addSealedLine(tooltip, itemID) or addFavorLine(tooltip, itemID) then
        tooltip:Show()
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType
    and GameTooltip.GetPrimaryTooltipData then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        addLine(tooltip, data and data.id)
    end)
else
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        tooltip:HookScript("OnTooltipSetItem", function(self)
            local _, link = self:GetItem()
            addLine(self, type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil)
        end)
    end
end
