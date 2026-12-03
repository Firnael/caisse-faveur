-- "Acheter des commissions": every Craftsman's Writ Auctionator has a price for, with what it
-- costs (the writ plus the items its quest asks for) and the reputation it gives per gold.
-- Opens by itself next to the Auction House (and closes with it), or anywhere with /commissions.

local ADDON, ns = ...

local VISIBLE_ROWS = 16
local ROW_HEIGHT = 20
local WIDTH = 640
local RANK_NAMES = { "Compagnon", "Expert", "Artisan" }
local RANK_COLORS = { "ff1eff00", "ff0070dd", "ffa335ee" }

local L = {
    title = "Acheter des commissions",
    rankAll = "Rang : tous",
    rank = "Rang : %s",
    hideDone = "Masquer faites aujourd'hui",
    hideHigh = "Masquer zones trop hautes",
    hideOwned = "Masquer en sac",
    zoneUnknown = "remise inconnue",
    zoneFilter = "Zone :",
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
    usage = "/commissions : ouvrir ou fermer · /commissions auto : ouverture avec l'HV · /commissions reset : recentrer",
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

local function writName(writID)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(writID)
    if type(name) ~= "string" then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(writID) end
        return "…"
    end
    -- "Commission d’artisan : élixir de sagesse" -> "élixir de sagesse"
    return name:match("^[^:]+:%s*(.+)$") or name
end

-- Whether a copy of the writ is already in the bags (the bank doesn't count).
local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local function inBags(writID)
    return (GetCount(writID) or 0) > 0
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
            list[#list + 1] = e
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
frame:SetBackdrop(BACKDROP)
frame:Hide()
tinsert(UISpecialFrames, "CaisseFaveurWritsFrame") -- Escape closes it

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", 12, -10)
title:SetText(L.title)

local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)

-- Everything below the title bar: hidden when the window is folded.
local body = CreateFrame("Frame", nil, frame)
body:SetAllPoints()

local Refresh
local offset = 0

-- Folding: the window shrinks to a single button with the Trader's Favor icon, in the same
-- spot (next to the AH when it's attached). Remembered across sessions.
local collapse = CreateFrame("Button", nil, frame)
collapse:SetSize(16, 16)
collapse:SetPoint("RIGHT", close, "LEFT", 0, 0)
collapse:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
collapse:SetPushedTexture("Interface\\Buttons\\UI-MinusButton-Down")
collapse:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")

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
    body:SetShown(not folded)
    title:SetShown(not folded)
    close:SetShown(not folded)
    collapse:SetShown(not folded)
    unfold:SetShown(folded)
    frame:SetBackdrop(not folded and BACKDROP or nil)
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

-- Zone filter, to plan a trip: "strangl" keeps the Stranglethorn Vale writs.
local zoneBox = CreateFrame("EditBox", nil, body, "InputBoxTemplate")
zoneBox:SetSize(150, 20)
zoneBox:SetPoint("TOPRIGHT", -52, -6)
zoneBox:SetAutoFocus(false)
local zoneLabel = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
zoneLabel:SetPoint("RIGHT", zoneBox, "LEFT", -8, 0)
zoneLabel:SetText(L.zoneFilter)
zoneBox:SetScript("OnTextChanged", function(self)
    zoneFilter = (self:GetText() or ""):lower():match("^%s*(.-)%s*$")
    offset = 0
    Refresh()
end)
zoneBox:SetScript("OnEscapePressed", function(self)
    self:SetText("")
    self:ClearFocus()
end)
zoneBox:SetScript("OnEnterPressed", zoneBox.ClearFocus)

frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if attached then return end -- moved away from the AH for now; the saved spot is for /commissions
    local point, _, relPoint, x, y = self:GetPoint(1)
    db.pos = { point, relPoint, x, y }
end)

-- Filters
local rankButton = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
rankButton:SetSize(130, 22)
rankButton:SetPoint("TOPLEFT", 10, -32)
rankButton:SetScript("OnClick", function()
    db.rank = (db.rank or 0) + 1
    if db.rank > #RANK_NAMES then db.rank = nil end
    offset = 0
    Refresh()
end)

local hideDone = CreateFrame("CheckButton", nil, body, "UICheckButtonTemplate")
hideDone:SetSize(24, 24)
hideDone:SetPoint("LEFT", rankButton, "RIGHT", 12, 0)
local hideDoneText = hideDone:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hideDoneText:SetPoint("LEFT", hideDone, "RIGHT", 2, 0)
hideDoneText:SetText(L.hideDone)
hideDone:SetScript("OnClick", function(self)
    db.hideDone = self:GetChecked() and true or false
    offset = 0
    Refresh()
end)

local hideHigh = CreateFrame("CheckButton", nil, body, "UICheckButtonTemplate")
hideHigh:SetSize(24, 24)
hideHigh:SetPoint("LEFT", hideDoneText, "RIGHT", 16, 0)
local hideHighText = hideHigh:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hideHighText:SetPoint("LEFT", hideHigh, "RIGHT", 2, 0)
hideHighText:SetText(L.hideHigh)
hideHigh:SetScript("OnClick", function(self)
    db.hideHigh = self:GetChecked() and true or false
    offset = 0
    Refresh()
end)

local hideOwned = CreateFrame("CheckButton", nil, body, "UICheckButtonTemplate")
hideOwned:SetSize(24, 24)
hideOwned:SetPoint("LEFT", hideHighText, "RIGHT", 16, 0)
local hideOwnedText = hideOwned:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hideOwnedText:SetPoint("LEFT", hideOwned, "RIGHT", 2, 0)
hideOwnedText:SetText(L.hideOwned)
hideOwned:SetScript("OnClick", function(self)
    db.hideOwned = self:GetChecked() and true or false
    offset = 0
    Refresh()
end)

-- Column headers: clicking Prix or Rép/po sorts by it.
local REP_X, PRICE_X = -8, -70
local function header(text, x, sortKey)
    local b = CreateFrame("Button", nil, body)
    b:SetSize(80, 16)
    b:SetPoint("TOPRIGHT", x, -62)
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
local headers = { header(L.repPerGold, REP_X, "rep"), header(L.price, PRICE_X, "price") }

local status = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
status:SetPoint("TOPLEFT", 14, -64)

local hint = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hint:SetPoint("BOTTOMLEFT", 12, 10)
hint:SetPoint("BOTTOMRIGHT", -12, 10)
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
    row.price:SetWidth(140)
    row.price:SetWordWrap(false)
    row.price:SetJustifyH("RIGHT")

    row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.zone:SetPoint("RIGHT", row.price, "LEFT", -8, 0)
    row.zone:SetWidth(170)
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

-- Plain headers for the columns that don't sort.
for _, col in ipairs({ { "rank", "Rang" }, { "zone", "Remise (niveau)" } }) do
    local h = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("BOTTOMLEFT", rows[1][col[1]], "TOPLEFT", 0, 5)
    h:SetTextColor(0.6, 0.6, 0.6)
    h:SetText(col[2])
end

local list = {}

function Refresh()
    if not frame:IsShown() or db.collapsed then return end
    rankButton:SetText(db.rank and L.rank:format(RANK_NAMES[db.rank]) or L.rankAll)
    hideDone:SetChecked(db.hideDone)
    hideHigh:SetChecked(db.hideHigh)
    hideOwned:SetChecked(db.hideOwned)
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
            row:Show()
        else
            row:Hide()
        end
    end
end

frame:SetScript("OnMouseWheel", function(_, delta)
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
    Place()
    if frame:IsShown() then Refresh() else frame:Show() end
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
        -- Folded by default: the window opens with every AH visit, so it starts as the small icon.
        if db.collapsed == nil then db.collapsed = true end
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

SLASH_CAISSEFAVEUR1 = "/commissions"
SlashCmdList.CAISSEFAVEUR = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "reset" then
        db.pos = nil
        Place()
    elseif msg == "auto" then
        db.autoOpen = not db.autoOpen
        print(db.autoOpen and L.autoOn or L.autoOff)
    elseif msg ~= "" then
        print(L.usage)
    elseif frame:IsShown() then
        frame:Hide()
    else
        Open(auctionFrame() ~= nil)
    end
end
