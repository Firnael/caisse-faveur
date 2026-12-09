-- The window, with two tabs. "Commissions": every Craftsman's Writ Auctionator has a price for,
-- with what it costs (the writ plus the items its quest asks for) and the reputation it gives per
-- gold. "Caisses": the Waylaid Crates, built by BuyCrates.lua in ns.CratesBody.
-- Opens by itself next to the Auction House (and closes with it), or anywhere with /commissions
-- or /caisses.

local ADDON, ns = ...

local VISIBLE_ROWS = 16
local ROW_HEIGHT = 20
local WIDTH = 720
local RANK_NAMES = { "Compagnon", "Expert", "Artisan" }
local RANK_COLORS = { "ff1eff00", "ff0070dd", "ffa335ee" }

ns.LAYOUT = { width = WIDTH, rows = VISIBLE_ROWS, rowHeight = ROW_HEIGHT }

local L = {
    title = "Caisse Faveur",
    tabWrits = "Commissions",
    tabCrates = "Caisses",
    rankAll = "Rang : tous",
    rank = "Rang : %s",
    all = "Tous",
    continentAll = "Continent : tous",
    continent = "Continent : %s",
    hideNone = "Masquer : rien",
    hideCount = "Masquer (%d)",
    hideDone = "Faites aujourd'hui",
    hideHigh = "Zones trop hautes",
    hideOwned = "Déjà en sac",
    hideUnlisted = "Pas en vente à l'HV",
    hideUnlistedTip = "Masque une commission quand elle, ou l'objet qu'elle demande, n'est plus en vente : la dernière recherche à l'HV ne l'a pas trouvé, ou Auctionator ne l'a pas vu aujourd'hui. Un objet que tu as déjà en sac compte comme disponible.",
    writGone = "Commission plus en vente à l'HV",
    itemGone = "Objet demandé plus en vente à l'HV",
    zoneUnknown = "remise inconnue",
    zonePlaceholder = "Zone ou PNJ…",
    minRepPerGold = "Rép/po ≥",
    price = "Prix",
    repPerGold = "Rép/po",
    hint = "Prix = la commission + les objets qu'elle demande. Clic : chercher à l'HV.",
    count = "%d commissions en vente",
    countRange = "%d–%d sur %d commissions en vente",
    empty = "Aucune commission en vente : ouvre l'hôtel des ventes pour qu'Auctionator relève les prix.",
    noAuctionator = "Auctionator n'est pas chargé : il fournit les prix de cette fenêtre.",
    itemUnknown = "objets ?",
    needAH = "Ouvre l'hôtel des ventes pour lancer la recherche.",
    autoOn = "s'ouvre maintenant avec l'hôtel des ventes.",
    autoOff = "ne s'ouvre plus avec l'hôtel des ventes.",
    debugOn = "affiche maintenant ce que chaque recherche à l'HV dit de ce qui est en vente (/commissions debug pour arrêter).",
    debugOff = "n'affiche plus le détail des recherches à l'HV.",
    usage = "/commissions ou /caisses : ouvrir ou fermer cet onglet · /commissions auto : ouverture avec l'HV · /commissions reset : recentrer",
}

local db -- CaisseFaveurDB, set on ADDON_LOADED
local zoneFilter = "" -- lowercase Lua pattern typed in the Zone box; "" shows every zone

-- Whether the writ's turn-in zone (French or English name) or NPC matches the Zone box.
-- A broken pattern ("[" half typed) is matched as plain text.
local function matchesZone(writID, zone)
    if zoneFilter == "" then return true end
    local turnIn = ns.WRIT_TURNINS[writID]
    if not (zone and turnIn) then return false end
    for _, text in ipairs({ zone, ns.ZONES[turnIn[1]][1], turnIn[2] or "" }) do
        text = text:lower()
        local ok, found = pcall(string.find, text, zoneFilter)
        if not ok then found = text:find(zoneFilter, 1, true) end
        if found then return true end
    end
    return false
end

local attached = false -- opened by the Auction House, anchored to it

-- The Auction House window shown right now: the modern one or the classic one.
local function auctionFrame()
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() then return AuctionHouseFrame end
    if AuctionFrame and AuctionFrame:IsShown() then return AuctionFrame end
end

local function print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Caisse Faveur|r " .. msg)
end
ns.AuctionFrame = auctionFrame
ns.Print = print

local function writName(writID)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(writID)
    if type(name) ~= "string" then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(writID) end
        return "…"
    end
    -- "Commission d’artisan : élixir de sagesse" -> "élixir de sagesse"
    return ns.Capitalize(name:match("^[^:]+:%s*(.+)$") or name)
end

-- Whether a copy of the writ is already in the bags (the bank doesn't count).
local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local function inBags(writID)
    return (GetCount(writID) or 0) > 0
end

-- Continents by uiMapID, in the order the Continent button cycles through them; names as the
-- game gives them, the French ones until it does.
local CONTINENTS = { 1414, 1415 }
local CONTINENT_NAMES = { [1414] = "Kalimdor", [1415] = "Royaumes de l'Est" }
local function continentName(mapID)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    local name = info and info.name
    if type(name) == "string" and name ~= "" then return name end
    return CONTINENT_NAMES[mapID]
end

-- Continent of the writ's turn-in zone, or nil when the turn-in is unknown.
local function continentOf(writID)
    local turnIn = ns.WRIT_TURNINS[writID]
    local zone = turnIn and ns.ZONES[turnIn[1]]
    return zone and zone[4]
end

-- Writs for sale, filtered and sorted. Writs whose wanted item has no price go last.
local function buildList()
    local list = {}
    for writID, writ in pairs(ns.WRITS) do
        local rep, rank = ns.WritReputation(writID)
        local writPrice = rep and ns.AuctionPrice(writID)
        local done = writPrice and ns.WritDoneToday(writID)
        local zone, minLevel = ns.WritTurnIn(writID)
        -- Too high: a zone whose quests would show red (5+ levels above you). Unknown turn-ins stay.
        local tooHigh = minLevel and minLevel >= UnitLevel("player") + 5
        if writPrice and (not db.rank or db.rank == rank) and not (done and db.hideDone)
            and not (db.hideOwned and inBags(writID))
            -- A zone typed in the box is shown even if it's too high: that's a trip being planned.
            and not (tooHigh and db.hideHigh and zoneFilter == "") and matchesZone(writID, zone) then
            local e = { writID = writID, rank = rank, rep = rep, writPrice = writPrice, done = done,
                zone = zone, minLevel = minLevel }
            local unit = ns.AuctionPrice(writ[2])
            if unit then
                e.cost = writPrice + unit * writ[3]
                e.repPerGold = rep / (e.cost / 10000)
            end
            -- Not for sale: the last AH search didn't find the writ, or the item it asks for, or
            -- Auctionator hasn't seen it today (Market.lua). Enough of the item in the bags makes
            -- the AH listing unnecessary.
            e.writGone = not ns.ForSale(writID)
            e.itemGone = not ns.ForSale(writ[2]) and (GetCount(writ[2]) or 0) < writ[3]
            -- With a minimum set, writs whose ratio is unknown (item without a price) go too;
            -- with a continent chosen, so do writs whose turn-in is unknown.
            if (not db.minRepPerGold or (e.repPerGold and e.repPerGold >= db.minRepPerGold))
                and (not db.continent or continentOf(writID) == CONTINENTS[db.continent])
                and not (db.hideUnlisted and (e.writGone or e.itemGone)) then
                list[#list + 1] = e
            end
        end
    end
    local byPrice = db.sort == "price"
    table.sort(list, function(a, b)
        if (a.cost ~= nil) ~= (b.cost ~= nil) then return a.cost ~= nil end
        if a.cost and a.cost ~= b.cost then
            if byPrice then return a.cost < b.cost end
            if a.repPerGold ~= b.repPerGold then return a.repPerGold > b.repPerGold end
        end
        if a.writPrice ~= b.writPrice then return a.writPrice < b.writPrice end
        return a.writID < b.writID
    end)
    return list
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local frame = CreateFrame("Frame", "CaisseFaveurWritsFrame", UIParent, "BackdropTemplate")
local FULL_HEIGHT, FOLDED_SIZE = 112 + VISIBLE_ROWS * ROW_HEIGHT, 36
frame:SetSize(WIDTH, FULL_HEIGHT)
frame:SetFrameStrata("DIALOG")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:EnableMouseWheel(true)
frame:RegisterForDrag("LeftButton")
local BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}
frame:Hide()
tinsert(UISpecialFrames, "CaisseFaveurWritsFrame") -- Escape closes it

-- The Auction House's look: gold metal border, dark rock background, a darker inset under the
-- rows and a bar at the bottom for the hint (the game's ButtonFrameTemplate, as Auctionator's own
-- windows, without its portrait). A frame of its own, behind everything, so that folding just
-- hides it. Without the template, the plain dark backdrop.
local skin
do
    local ok, f = pcall(CreateFrame, "Frame", nil, frame, "ButtonFrameTemplate")
    if ok and f then skin = f end
end
if skin then
    skin:SetAllPoints()
    skin:SetFrameLevel(frame:GetFrameLevel())
    skin:EnableMouse(false)
    if ButtonFrameTemplate_HidePortrait then pcall(ButtonFrameTemplate_HidePortrait, skin) end
    if skin.TitleText then skin.TitleText:SetText("") end -- the tabs are the title
    if skin.Inset then
        skin.Inset:ClearAllPoints()
        skin.Inset:SetPoint("TOPLEFT", 6, -60)
        skin.Inset:SetPoint("BOTTOMRIGHT", -6, 26)
    end
else
    frame:SetBackdrop(BACKDROP)
end

-- Above the skin's border (drawn over the content at the edges, at a high level of its own).
local TOP_LEVEL = math.max(frame:GetFrameLevel() + 10,
    skin and skin.NineSlice and skin.NineSlice:GetFrameLevel() + 2 or 0,
    skin and skin.CloseButton and skin.CloseButton:GetFrameLevel() or 0)

local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
close:SetFrameLevel(TOP_LEVEL)
if skin and skin.CloseButton and skin.CloseButton:GetPoint(1) then
    -- The template's own button closes the template only: ours goes where it was.
    local point, _, relPoint, x, y = skin.CloseButton:GetPoint(1)
    close:SetPoint(point, frame, relPoint, x, y)
    skin.CloseButton:Hide()
else
    close:SetPoint("TOPRIGHT", 2, 2)
end

-- One body per tab, each with its own filters and rows; both hidden when the window is folded.
local body = CreateFrame("Frame", nil, frame) -- Commissions
body:SetAllPoints()
body:SetFrameLevel(frame:GetFrameLevel() + 5)
local cratesBody = CreateFrame("Frame", nil, frame)
cratesBody:SetAllPoints()
cratesBody:SetFrameLevel(frame:GetFrameLevel() + 5)
ns.CratesBody = cratesBody

local Refresh
local offset = 0

-- Tabs, in the title bar: the active one in gold and underlined. Remembered across sessions.
local TAB_HEIGHT = skin and 20 or 24 -- the template's title bar is about 21 px high
local title = CreateFrame("Frame", nil, frame)
title:SetFrameLevel(TOP_LEVEL)
title:SetPoint("TOPLEFT", 8, skin and -1 or -4)
title:SetSize(220, TAB_HEIGHT)
local tabs = {}
local function tab(key, text, anchor)
    local b = CreateFrame("Button", nil, title)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("CENTER")
    b.text:SetText(text)
    b:SetSize(b.text:GetStringWidth() + 16, TAB_HEIGHT)
    if anchor then b:SetPoint("LEFT", anchor, "RIGHT", 4, 0) else b:SetPoint("LEFT") end
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetColorTexture(1, 0.82, 0, 0.8)
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT", 4, 1)
    b.line:SetPoint("BOTTOMRIGHT", -4, 1)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.key = key
    tabs[#tabs + 1] = b
    return b
end
local tabWrits = tab("writs", L.tabWrits)
tab("crates", L.tabCrates, tabWrits)

local function cratesTab()
    return db.tab == "crates"
end

-- Folding: the window shrinks to a single button with the Trader's Favor icon, in the same
-- spot (next to the AH when it's attached). Remembered across sessions.
local collapse = CreateFrame("Button", nil, frame)
collapse:SetFrameLevel(TOP_LEVEL)
-- The world map's "smaller" button: same size as the close button, overlapping its padding.
collapse:SetSize(32, 32)
collapse:SetPoint("RIGHT", close, "LEFT", 8, 0)
collapse:SetNormalTexture("Interface\\Buttons\\UI-Panel-SmallerButton-Up")
collapse:SetPushedTexture("Interface\\Buttons\\UI-Panel-SmallerButton-Down")
collapse:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")

local unfold = CreateFrame("Button", nil, frame)
unfold:SetSize(FOLDED_SIZE, FOLDED_SIZE)
unfold:SetPoint("TOPLEFT")
unfold:Hide()
unfold.icon = unfold:CreateTexture(nil, "ARTWORK")
unfold.icon:SetAllPoints()
unfold:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
unfold:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

local function currencyIcon()
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
        and C_CurrencyInfo.GetCurrencyInfo(ns.CURRENCY_ID)
    return info and info.iconFileID or "Interface\\Icons\\INV_Misc_Note_01"
end

local function ApplyCollapsed()
    local folded = db.collapsed
    body:SetShown(not folded and not cratesTab())
    cratesBody:SetShown(not folded and cratesTab())
    title:SetShown(not folded)
    close:SetShown(not folded)
    collapse:SetShown(not folded)
    unfold:SetShown(folded)
    if skin then skin:SetShown(not folded) else frame:SetBackdrop(not folded and BACKDROP or nil) end
    if folded then
        unfold.icon:SetTexture(currencyIcon())
        frame:SetSize(FOLDED_SIZE, FOLDED_SIZE)
    else
        frame:SetSize(WIDTH, FULL_HEIGHT)
    end
end

local function SetFolded(folded)
    db.collapsed = folded
    GameTooltip:Hide()
    ApplyCollapsed()
    Refresh()
end

for _, b in ipairs(tabs) do
    b:SetScript("OnClick", function(self)
        db.tab = self.key
        GameTooltip:Hide()
        ApplyCollapsed()
        Refresh()
    end)
end

collapse:SetScript("OnClick", function() SetFolded(true) end)
collapse:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Replier")
    GameTooltip:Show()
end)
collapse:SetScript("OnLeave", GameTooltip_Hide)

unfold:SetScript("OnClick", function() SetFolded(false) end)
unfold:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.title)
    GameTooltip:AddLine("Clic : déplier", 1, 1, 1)
    GameTooltip:Show()
end)
unfold:SetScript("OnLeave", GameTooltip_Hide)
-- The button covers the whole folded window: dragging it moves the window.
unfold:RegisterForDrag("LeftButton")
unfold:SetScript("OnDragStart", function() frame:StartMoving() end)
unfold:SetScript("OnDragStop", function() frame:GetScript("OnDragStop")(frame) end)

frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if attached then return end -- moved away from the AH for now; the saved spot is for /commissions
    local point, _, relPoint, x, y = self:GetPoint(1)
    db.pos = { point, relPoint, x, y }
end)

-- Filter bar: three dropdowns on the left (rank, continent, what to hide), the two text filters
-- on the right (minimum rep/po, zone). Every choice is remembered across sessions, except the zone.
local function changed()
    offset = 0
    Refresh()
end

local rankDropdown = ns.CreateDropdown(body, 120, function()
    return db.rank and L.rank:format(RANK_NAMES[db.rank]) or L.rankAll
end, function()
    local items = { { text = L.all, choice = true, checked = not db.rank, onClick = function() db.rank = nil end } }
    for i, name in ipairs(RANK_NAMES) do
        items[#items + 1] = { text = ("|c%s%s|r"):format(RANK_COLORS[i], name), choice = true,
            checked = db.rank == i, onClick = function() db.rank = i end }
    end
    return items
end, changed)
rankDropdown:SetPoint("TOPLEFT", 10, -32)

-- Continent of the turn-in: all, Kalimdor, Eastern Kingdoms.
local continentDropdown = ns.CreateDropdown(body, 150, function()
    return db.continent and L.continent:format(continentName(CONTINENTS[db.continent])) or L.continentAll
end, function()
    local items = { { text = L.all, choice = true, checked = not db.continent,
        onClick = function() db.continent = nil end } }
    for i, mapID in ipairs(CONTINENTS) do
        items[#items + 1] = { text = continentName(mapID), choice = true, checked = db.continent == i,
            onClick = function() db.continent = i end }
    end
    return items
end, changed)
continentDropdown:SetPoint("LEFT", rankDropdown, "RIGHT", 6, 0)

local HIDE_OPTIONS = {
    { key = "hideDone", text = L.hideDone },
    { key = "hideHigh", text = L.hideHigh },
    { key = "hideOwned", text = L.hideOwned },
    { key = "hideUnlisted", text = L.hideUnlisted, tooltip = L.hideUnlistedTip },
}
local hideDropdown = ns.CreateDropdown(body, 120, function()
    local n = 0
    for _, option in ipairs(HIDE_OPTIONS) do if db[option.key] then n = n + 1 end end
    return n > 0 and L.hideCount:format(n) or L.hideNone
end, function()
    local items = {}
    for _, option in ipairs(HIDE_OPTIONS) do
        items[#items + 1] = { text = option.text, tooltip = option.tooltip, checked = db[option.key],
            onClick = function() db[option.key] = not db[option.key] end }
    end
    return items
end, changed)
hideDropdown:SetPoint("LEFT", continentDropdown, "RIGHT", 6, 0)
local dropdowns = { rankDropdown, continentDropdown, hideDropdown }

-- Zone filter, to plan a trip: "strangl" keeps the Stranglethorn Vale writs. Also matches NPCs.
local zoneBox = ns.CreateInputBox(body, 160, L.zonePlaceholder, function(text)
    zoneFilter = text:lower():match("^%s*(.-)%s*$")
    if db then changed() end
end)
zoneBox:SetPoint("TOPRIGHT", -12, -32)

-- Minimum reputation per gold: "100" keeps the writs at 100 rep/po or more. Empty shows them all.
local minBox = ns.CreateInputBox(body, 48, "", function(text)
    if not db then return end
    local value = tonumber(text)
    db.minRepPerGold = value and value > 0 and value or nil
    changed()
end)
minBox:SetNumeric(true)
minBox:SetMaxLetters(4)
minBox:SetPoint("RIGHT", zoneBox, "LEFT", -12, 0)
local minLabel = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
minLabel:SetPoint("RIGHT", minBox, "LEFT", -6, 0)
minLabel:SetText(L.minRepPerGold)

-- Column headers: clicking Prix or Rép/po sorts by it. Placed over their column once the rows exist.
local REP_X, PRICE_X = -8, -70
local function header(text, column, sortKey)
    local b = CreateFrame("Button", nil, body)
    b:SetSize(80, 16)
    b.column = column
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.text:SetPoint("RIGHT")
    b.text:SetText(text)
    b:SetScript("OnClick", function()
        db.sort = sortKey
        offset = 0
        Refresh()
    end)
    b.sortKey = sortKey
    return b
end
local headers = { header(L.repPerGold, "rep", "rep"), header(L.price, "price", "price") }

local status = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

local hint = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hint:SetPoint("BOTTOMLEFT", 12, 8)
hint:SetPoint("BOTTOMRIGHT", -12, 8)
hint:SetJustifyH("LEFT")
hint:SetText(L.hint)

local emptyText = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
emptyText:SetPoint("TOPLEFT", 16, -100)
emptyText:SetPoint("TOPRIGHT", -16, -100)
emptyText:SetJustifyH("CENTER")

-- Rows
local rows = {}
for i = 1, VISIBLE_ROWS do
    local row = CreateFrame("Button", nil, body)
    row:SetSize(WIDTH - 20, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 10, -80 - (i - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_HEIGHT - 2, ROW_HEIGHT - 2)
    row.icon:SetPoint("LEFT", 2, 0)

    row.rep = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.rep:SetPoint("RIGHT", 2 + REP_X, 0)
    row.rep:SetWidth(56)
    row.rep:SetJustifyH("RIGHT")

    row.price = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.price:SetPoint("RIGHT", 2 + PRICE_X, 0)
    row.price:SetWidth(105)
    row.price:SetWordWrap(false)
    row.price:SetJustifyH("RIGHT")

    row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.zone:SetPoint("RIGHT", row.price, "LEFT", -12, 0)
    row.zone:SetWidth(165)
    row.zone:SetJustifyH("LEFT")
    row.zone:SetWordWrap(false)

    row.rank = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.rank:SetPoint("RIGHT", row.zone, "LEFT", -6, 0)
    row.rank:SetWidth(70)
    row.rank:SetJustifyH("LEFT")

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.rank, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        if not self.entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.entry.writID) -- Core.lua adds the reputation lines
        if self.entry.writGone then GameTooltip:AddLine(L.writGone, 1, 0.5, 0.25) end
        if self.entry.itemGone then GameTooltip:AddLine(L.itemGone, 1, 0.5, 0.25) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self)
        local e = self.entry
        if not e then return end
        if IsModifiedClick("CHATLINK") then
            local _, link = GetItemInfo(e.writID)
            if link then ChatEdit_InsertLink(link) end
            return
        end
        -- Search the writ and the item its quest asks for, in Auctionator's Shopping tab.
        local api = Auctionator and Auctionator.API and Auctionator.API.v1
        if not (api and api.MultiSearchExact) then return end
        if not auctionFrame() then
            print(L.needAH)
            return
        end
        local terms = {}
        for _, id in ipairs({ e.writID, ns.WRITS[e.writID][2] }) do
            local name = C_Item.GetItemNameByID(id)
            if type(name) == "string" then terms[#terms + 1] = name end
        end
        if #terms > 0 then pcall(api.MultiSearchExact, ADDON, terms) end
    end)

    rows[i] = row
end

-- Every header sits on the same line, just above its column: the count over the names, plain
-- headers left-aligned, the sorting ones right-aligned like their numbers.
status:SetPoint("BOTTOMLEFT", rows[1].icon, "TOPLEFT", 0, 6)
for _, col in ipairs({ { "rank", "Rang" }, { "zone", "Remise (niveau)" } }) do
    local h = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("BOTTOMLEFT", rows[1][col[1]], "TOPLEFT", 0, 6)
    h:SetTextColor(0.6, 0.6, 0.6)
    h:SetText(col[2])
end
for _, h in ipairs(headers) do
    h:SetPoint("BOTTOMRIGHT", rows[1][h.column], "TOPRIGHT", 0, 2)
end

local list = {}

function Refresh()
    if not frame:IsShown() or db.collapsed then return end
    for _, b in ipairs(tabs) do
        local active = (db.tab or "writs") == b.key
        b.text:SetTextColor(active and 1 or 0.6, active and 0.82 or 0.6, active and 0 or 0.6)
        b.line:SetShown(active)
    end
    if cratesTab() then
        if ns.RefreshCrates then ns.RefreshCrates() end
        return
    end
    for _, d in ipairs(dropdowns) do d:Update() end
    for _, h in ipairs(headers) do
        local active = (db.sort or "rep") == h.sortKey
        h.text:SetTextColor(active and 1 or 0.6, active and 0.82 or 0.6, active and 0 or 0.6)
    end

    local hasAuctionator = Auctionator and Auctionator.API and Auctionator.API.v1
    list = hasAuctionator and buildList() or {}
    offset = math.max(0, math.min(offset, #list - VISIBLE_ROWS))

    if #list > VISIBLE_ROWS then
        status:SetText(L.countRange:format(offset + 1, offset + VISIBLE_ROWS, #list))
    else
        status:SetText(L.count:format(#list))
    end
    emptyText:SetText(hasAuctionator and L.empty or L.noAuctionator)
    emptyText:SetShown(#list == 0)

    for i, row in ipairs(rows) do
        local e = list[offset + i]
        row.entry = e
        if e then
            row.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.writID)
                or GetItemIcon(e.writID))
            row.icon:SetDesaturated(e.done)
            local name = writName(e.writID)
            row.name:SetText(e.done and ("|cff808080" .. name .. "|r") or name)
            row.rank:SetText(("|c%s%s|r"):format(RANK_COLORS[e.rank], RANK_NAMES[e.rank]))
            if e.zone then
                row.zone:SetText(("%s (%d)"):format(e.zone, e.minLevel))
                row.zone:SetTextColor(ns.ZoneLevelColor(e.minLevel))
            else
                row.zone:SetText(L.zoneUnknown)
                row.zone:SetTextColor(0.5, 0.5, 0.5)
            end
            if e.cost then
                row.price:SetText(ns.CoinText(e.cost))
                row.rep:SetText(("|cff20ff20%.1f|r"):format(e.repPerGold))
            else
                row.price:SetText(ns.CoinText(e.writPrice) .. " |cff808080+ " .. L.itemUnknown .. "|r")
                row.rep:SetText("|cff808080—|r")
            end
            -- Shown although not for sale today (filter off): price and ratio faded.
            local gone = e.writGone or e.itemGone
            row.price:SetAlpha(gone and 0.4 or 1)
            row.rep:SetAlpha(gone and 0.4 or 1)
            row:Show()
        else
            row:Hide()
        end
    end
end

frame:SetScript("OnMouseWheel", function(_, delta)
    if cratesTab() then
        if ns.ScrollCrates then ns.ScrollCrates(delta) end
        return
    end
    offset = offset - delta * 3
    Refresh()
end)

-- Item names arrive a moment after they're asked for, and Auctionator updates prices while
-- it scans: refresh once things settle, at most every 0.5 s.
local pending = false
local function ScheduleRefresh()
    if pending or not frame:IsShown() then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        Refresh()
    end)
end
frame:SetScript("OnEvent", ScheduleRefresh)
if ns.OnMarketChange then ns.OnMarketChange(ScheduleRefresh) end -- an AH search just showed what is (no longer) for sale
frame:SetScript("OnShow", function(self)
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    ApplyCollapsed()
    Refresh()
end)
frame:SetScript("OnHide", function(self)
    self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    self:UnregisterEvent("BAG_UPDATE_DELAYED")
end)

local function Place()
    frame:ClearAllPoints()
    local ah = attached and auctionFrame()
    local pos = db.pos
    if ah then
        frame:SetPoint("TOPLEFT", ah, "TOPRIGHT", 4, 0)
    elseif pos then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER")
    end
end

---------------------------------------------------------------------------
-- Saved settings and slash command
---------------------------------------------------------------------------
local function Open(fromAH)
    attached = fromAH
    offset = 0
    if ns.ResetCratesScroll then ns.ResetCratesScroll() end
    Place()
    if frame:IsShown() then
        ApplyCollapsed()
        Refresh()
    else
        frame:Show()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= ADDON then return end
        CaisseFaveurDB = CaisseFaveurDB or {}
        db = CaisseFaveurDB
        if db.hideDone == nil then db.hideDone = true end
        if db.autoOpen == nil then db.autoOpen = true end
        if db.hideHigh == nil then db.hideHigh = true end
        if db.hideOwned == nil then db.hideOwned = true end
        if db.hideUnlisted == nil then db.hideUnlisted = true end
        -- Folded by default: the window opens with every AH visit, so it starts as the small icon.
        if db.collapsed == nil then db.collapsed = true end
        if db.minRepPerGold then minBox:SetText(tostring(db.minRepPerGold)) end
        local api = Auctionator and Auctionator.API and Auctionator.API.v1
        if api and api.RegisterForDBUpdate then pcall(api.RegisterForDBUpdate, ADDON, ScheduleRefresh) end
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "AUCTION_HOUSE_SHOW" then
        -- The AH window is shown just after the event (and loaded on demand): wait a moment to anchor to it.
        if db.autoOpen then
            C_Timer.After(0.1, function()
                if auctionFrame() then Open(true) end
            end)
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if attached then frame:Hide() end
        attached = false
    end
end)

-- /commissions and /caisses open the window on their tab; on the tab already shown, they close it.
local function slash(tabKey, msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "reset" then
        db.pos = nil
        Place()
    elseif msg == "auto" then
        db.autoOpen = not db.autoOpen
        print(db.autoOpen and L.autoOn or L.autoOff)
    elseif msg == "debug" then
        db.debug = not db.debug or nil
        print(db.debug and L.debugOn or L.debugOff)
    elseif msg ~= "" then
        print(L.usage)
    elseif frame:IsShown() and (db.tab or "writs") == tabKey then
        frame:Hide()
    else
        db.tab = tabKey
        Open(auctionFrame() ~= nil)
    end
end

SLASH_CAISSEFAVEUR1 = "/commissions"
SlashCmdList.CAISSEFAVEUR = function(msg) slash("writs", msg) end
SLASH_CAISSEFAVEURCRATES1 = "/caisses"
SlashCmdList.CAISSEFAVEURCRATES = function(msg) slash("crates", msg) end
