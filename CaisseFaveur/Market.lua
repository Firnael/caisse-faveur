-- What is for sale at the Auction House right now, as far as the searches made there show.
-- Auctionator only records what it sees: a search that finds nothing changes nothing in its
-- data, so an item bought out since the morning's scan still looks "seen today". Here every
-- search of the AH (C_AuctionHouse.SendBrowseQuery, whoever sends it: Auctionator, the AH window,
-- another addon) is watched, and once all its results are in:
--   * an item in the results is present, unless its quantity is 0 (sold out, still listed);
--   * a followed item the search would have listed but didn't is absent: every one whose name
--     contains the text (the server matches on part of the name; Auctionator's "exact" searches
--     send the plain name and filter on their side), only the one with exactly that name when
--     the search asks the server for an exact match. "Lentille verte" with no lens for sale lists
--     "Commission d'artisan : lentille verte" all the same: the lens is absent;
--   * a search with no text, a full browse, makes absent every followed item it didn't list.
-- A search narrowed by level, quality, usability or category says nothing about what it missed.
-- Followed items: the writs, the items they ask for, the crates and what fills them.
-- Times are kept per realm across sessions, for a week.

local ADDON, ns = ...

local KEEP = 7 * 24 * 3600

-- CaisseFaveurDB.market[realm] = { tick = n, items = { [itemID] = { p, pt, a, at } } }:
-- p and a order the last time the item was found (present) and missed (absent), pt and at say
-- when. The tick goes up with every result, so two results in the same second keep their order.
local db
-- The search being received: { text = normalized text, exact, narrowed }
local query

local function market()
    if db then return db end
    if not CaisseFaveurDB then return nil end
    CaisseFaveurDB.market = CaisseFaveurDB.market or {}
    local realm = GetRealmName() or "?"
    local m = CaisseFaveurDB.market[realm]
    if not (m and m.items) then m = { tick = 0, items = {} } end -- also drops an older layout
    CaisseFaveurDB.market[realm] = m
    local oldest = time() - KEEP
    for id, item in pairs(m.items) do
        if math.max(item.pt or 0, item.at or 0) < oldest then m.items[id] = nil end
    end
    db = m
    return db
end

local function mark(m, id, present, now)
    local item = m.items[id] or {}
    m.items[id] = item
    if present then item.p, item.pt = m.tick, now else item.a, item.at = m.tick, now end
end

-- Followed items and their names, built once the names are known (they load on demand).
local followed -- { [itemID] = normalized name }
local missingNames = 0
local function followedItems()
    if followed and missingNames == 0 then return followed end
    followed, missingNames = {}, 0
    local function add(id)
        local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
        if type(name) == "string" then
            followed[id] = ns.Normalize(name)
        else
            missingNames = missingNames + 1
            if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    for writID, writ in pairs(ns.WRITS) do
        add(writID)
        add(writ[2])
    end
    for crateID, crate in pairs(ns.CRATES) do
        add(crateID)
        for _, fill in ipairs(crate.fills) do add(fill[1]) end
    end
    return followed
end

local changed -- set by ns.OnMarketChange

local function debugOn()
    return CaisseFaveurDB and CaisseFaveurDB.debug
end

local function say(text)
    if debugOn() and ns.Print then ns.Print("|cff808080" .. text .. "|r") end
end

local AH = C_AuctionHouse

-- The search's results, once the server has sent them all.
local function onResults()
    local m = market()
    if not (m and query and AH.HasFullBrowseResults and AH.HasFullBrowseResults()) then return end
    local results = AH.GetBrowseResults and AH.GetBrowseResults() or {}
    local now = time()
    m.tick = m.tick + 1
    -- The server keeps an item in the results after its last auction is gone, with a quantity
    -- of 0 (Auctionator's scan skips those too): it is not for sale.
    local seen, forSale = {}, 0
    for _, result in ipairs(results) do
        local id = result.itemKey and result.itemKey.itemID
        if id and (result.totalQuantity or 1) > 0 then
            seen[id] = true
            forSale = forSale + 1
            mark(m, id, true, now)
        end
    end
    local gone = {}
    if not query.narrowed then
        for id, name in pairs(followedItems()) do
            local listed
            if query.text == "" then listed = true
            elseif query.exact then listed = name == query.text
            else listed = name:find(query.text, 1, true) ~= nil end
            if listed and not seen[id] then
                mark(m, id, false, now)
                gone[#gone + 1] = id
            end
        end
    end
    if debugOn() then
        local summary = ("recherche « %s »%s%s : %d objet(s) en vente"):format(query.text,
            query.exact and " (exacte)" or "", query.narrowed and " (filtrée, sans conclusion)" or "", forSale)
        if #results > forSale then summary = summary .. (" (+%d épuisé(s))"):format(#results - forSale) end
        if query.text == "" then
            summary = summary .. (", %d objets suivis absents"):format(#gone)
        elseif #gone > 0 then
            local names = {}
            for _, id in ipairs(gone) do names[#names + 1] = C_Item.GetItemNameByID(id) or tostring(id) end
            summary = summary .. ", plus en vente : " .. table.concat(names, ", ")
        end
        if summary ~= query.reported then
            query.reported = summary
            say(summary)
        end
    end
    if changed then changed() end
end

-- Filters that keep some items out: usable only, upgrades, uncollected... or some qualities only
-- (the AH window sends every quality by default; Auctionator one when the search asks for it).
local function readFilters(filters)
    local exact, narrowed, qualities = false, false, {}
    local names = {}
    for name, value in pairs(Enum and Enum.AuctionHouseFilter or {}) do names[value] = name end
    for _, value in ipairs(type(filters) == "table" and filters or {}) do
        local name = names[value] or ""
        if name == "ExactMatch" then exact = true
        elseif name:match("Quality$") then qualities[name] = true
        else narrowed = true end
    end
    if next(qualities) then
        for _, q in ipairs({ "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality" }) do
            if not qualities[q] then narrowed = true end
        end
    end
    return exact, narrowed
end

local function onQuery(q)
    if type(q) ~= "table" then return end
    local exact, narrowed = readFilters(q.filters)
    narrowed = narrowed or (tonumber(q.minLevel) or 0) > 0 or (tonumber(q.maxLevel) or 0) > 0
        or (type(q.itemClassFilters) == "table" and next(q.itemClassFilters) ~= nil)
    query = { text = ns.Normalize(q.searchString or ""), exact = exact, narrowed = narrowed }
end

-- Another addon may put its own function in place of SendBrowseQuery after ours is hooked, which
-- drops our hook: hook again whenever the function changed. Only the latest hook acts, the older
-- ones stay in the chain but say nothing.
local hookedFn, hookGen = nil, 0
local function installHook()
    if not (AH and type(AH.SendBrowseQuery) == "function") or AH.SendBrowseQuery == hookedFn then return end
    hookGen = hookGen + 1
    local gen = hookGen
    hooksecurefunc(AH, "SendBrowseQuery", function(q)
        if gen == hookGen then onQuery(q) end
    end)
    hookedFn = AH.SendBrowseQuery
    say("recherches de l'HV suivies")
end
pcall(installHook)

local events = CreateFrame("Frame")
-- An event this client doesn't know is an error: each one is tried on its own.
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_CLOSED" then
        query = nil -- the results are gone; later updates don't belong to any search
    elseif event == "AUCTION_HOUSE_SHOW" then
        pcall(installHook)
        if C_Timer then C_Timer.After(1, function() pcall(installHook) end) end
    elseif not query then
        pcall(installHook) -- too late for this search, in time for the next
        say("résultats reçus d'une recherche non suivie")
    else
        onResults()
    end
end)

-- Called whenever what is known for sale changes.
function ns.OnMarketChange(callback)
    changed = callback
end

-- Whether the item can be bought at the AH: the last search to say anything about it found it,
-- or, when no search since says it's gone, Auctionator saw it today.
function ns.ForSale(itemID)
    local item = market() and db.items[itemID]
    if item then
        if item.a and item.a > (item.p or 0) then return false end
        if item.p and date("%x", item.pt) == date("%x") then return true end
    end
    return ns.AuctionSeenToday(itemID)
end
