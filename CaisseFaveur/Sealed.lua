-- Sealed crates ("Caisse d'apprenti scellée", ...): what a Waylaid Crate becomes once filled, and
-- what is turned in for Trader's Favor. Each rank has three item IDs (azeroth.wiki, 2026-12-11),
-- and nothing documents which crate turns into which, so the favor of each is learned in game:
-- - a Waylaid Crate leaves the bags and a sealed one shows up: the favor of that Waylaid Crate;
-- - a sealed crate leaves the bags and favor comes in: the favor actually received, which wins.
-- Until then the tooltip shows the range of the rank. Learned values go in CaisseFaveurDB.sealed
-- (account-wide: item IDs are the same for every character).
local _, ns = ...

-- 248765 + 5 * variant + rank - 1, ranks 1 to 4 like Crates.lua, 5 for Elite.
local FIRST, LAST = 248765, 248779

local function sealedRank(itemID)
    if itemID < FIRST or itemID > LAST then return nil end
    return (itemID - FIRST) % 5 + 1
end

-- Lowest and highest favor of the crates of each rank, from Crates.lua.
local ranges = {}
for _, crate in pairs(ns.CRATES) do
    local r = ranges[crate.rank] or { crate.favor, crate.favor }
    r[1], r[2] = math.min(r[1], crate.favor), math.max(r[2], crate.favor)
    ranges[crate.rank] = r
end

local function learned()
    if not CaisseFaveurDB then return nil end
    CaisseFaveurDB.sealed = CaisseFaveurDB.sealed or {}
    return CaisseFaveurDB.sealed
end

-- For a sealed crate: the favor it gives when known, else the lowest and highest of its rank
-- (nil for Elite, which no Waylaid Crate in Crates.lua gives). nil when it isn't a sealed crate.
function ns.SealedFavor(itemID)
    local rank = sealedRank(itemID)
    if not rank then return nil end
    local known = learned()
    known = known and known[itemID]
    if known then return known.favor end
    local r = ranges[rank]
    return false, r and r[1], r and r[2]
end

local function itemName(itemID)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    return type(name) == "string" and name or ("objet " .. itemID)
end

-- fromTurnIn: favor actually received, which overrides what the fill suggested.
local function learn(itemID, favor, fromTurnIn)
    local known = learned()
    if not known or type(favor) ~= "number" then return end
    local old = known[itemID]
    if old and old.turnIn and not fromTurnIn then return end
    if old and old.favor == favor then
        old.turnIn = old.turnIn or fromTurnIn or nil
        return
    end
    known[itemID] = { favor = favor, turnIn = fromTurnIn or nil }
    ns.Print(("|cffffd100Caisse Faveur|r : %s = %d Faveur%s"):format(itemName(itemID), favor,
        old and (" (avant : " .. old.favor .. ")") or ""))
end

-- What changed lately, kept 3 seconds: the bags and the currency don't update in the same event.
local recent = {}
local function fresh(kind)
    local r = recent[kind]
    return r and GetTime() - r[2] <= 3 and r[1] or nil
end

local function note(kind, value)
    recent[kind] = { value, GetTime() }
    local got, used = fresh("sealedGot"), fresh("crateUsed")
    if got and used then
        learn(got, ns.CRATES[used].favor, false)
        recent.sealedGot, recent.crateUsed = nil, nil
    end
    local given, favor = fresh("sealedGiven"), fresh("favor")
    if given and favor then
        learn(given, favor, true)
        recent.sealedGiven, recent.favor = nil, nil
    end
end

local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local WATCHED = {}
for id in pairs(ns.CRATES) do WATCHED[#WATCHED + 1] = id end
for id = FIRST, LAST do WATCHED[#WATCHED + 1] = id end

local counts -- item counts in the bags at the last update
local favorHeld

local function favorQuantity()
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(ns.CURRENCY_ID)
    return info and info.quantity
end

-- Only a single crate of a single kind counts: anything else is ambiguous, and skipped.
local function onBags()
    local now = {}
    for _, id in ipairs(WATCHED) do now[id] = GetCount(id) or 0 end
    if counts then
        local crateUsed, sealedGot, sealedGiven, crateMoves, sealedMoves = nil, nil, nil, 0, 0
        for id, n in pairs(now) do
            local diff = n - counts[id]
            if diff ~= 0 then
                if sealedRank(id) then
                    sealedMoves = sealedMoves + 1
                    if diff == 1 then sealedGot = id elseif diff == -1 then sealedGiven = id end
                else
                    crateMoves = crateMoves + 1
                    if diff == -1 then crateUsed = id end
                end
            end
        end
        if crateMoves == 1 and crateUsed then note("crateUsed", crateUsed) end
        if sealedMoves == 1 and sealedGot then note("sealedGot", sealedGot) end
        if sealedMoves == 1 and sealedGiven then note("sealedGiven", sealedGiven) end
    end
    counts = now
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
events:SetScript("OnEvent", function(_, event)
    if event == "CURRENCY_DISPLAY_UPDATE" then
        local quantity = favorQuantity()
        if quantity and favorHeld and quantity > favorHeld then note("favor", quantity - favorHeld) end
        favorHeld = quantity or favorHeld
    else
        if event == "PLAYER_ENTERING_WORLD" then favorHeld = favorQuantity() end
        onBags()
    end
end)
