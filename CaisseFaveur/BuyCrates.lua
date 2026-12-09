-- "Caisses" tab of the window: every Waylaid Crate Auctionator has a price for, with the cheapest
-- bundle that fills it and the Trader's Favor it gives per gold. Also names the cheapest crate of
-- all, the one to buy for a Forged Delivery Receipt (any empty crate takes one).

local ADDON, ns = ...

local body = ns.CratesBody
local WIDTH, VISIBLE_ROWS, ROW_HEIGHT = ns.LAYOUT.width, ns.LAYOUT.rows, ns.LAYOUT.rowHeight
local RANK_NAMES = { "Apprenti", "Compagnon", "Expert", "Artisan" }
local RANK_COLORS = { "ffffffff", "ff1eff00", "ff0070dd", "ffa335ee" }

local L = {
    rankAll = "Rang : tous",
    rank = "Rang : %s",
    all = "Tous",
    hideNone = "Masquer : rien",
    hideCount = "Masquer (%d)",
    hideHigh = "Niveau requis trop haut",
    hideHighTip = "Masque les caisses dont le rang demande un niveau que tu n'as pas encore (10, 10, 20 et 35).",
    favor = "Faveur",
    fill = "Remplissage le moins cher",
    price = "Prix",
    favorPerGold = "Fav/po",
    hint = "Prix = la caisse + le remplissage le moins cher. Clic : chercher les deux à l'HV.",
    count = "%d caisses en vente",
    countRange = "%d–%d sur %d caisses en vente",
    empty = "Aucune caisse en vente : ouvre l'hôtel des ventes pour qu'Auctionator relève les prix.",
    noAuctionator = "Auctionator n'est pas chargé : il fournit les prix de cette fenêtre.",
    fillUnknown = "pas de prix",
    receipt = "Pour un reçu : %s  %s",
    receiptTip = "Caisse vide la moins chère, pour un Reçu de livraison falsifié (n'importe quelle caisse vide le prend). Clic : la chercher à l'HV.",
}

local offset = 0
local list = {}
local cheapest -- { crateID, price } of the cheapest crate of all, whatever the filters

local function db() return CaisseFaveurDB end

-- "Caisse détournée : plantes de compagnon" -> "plantes de compagnon"
local function shortName(itemID)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    if type(name) ~= "string" then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
        return nil
    end
    return ns.Capitalize(name:match("^[^:]+:%s*(.+)$") or name)
end

local function fullName(itemID)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    if type(name) == "string" then return name end
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
end

-- Search these items in Auctionator's Shopping tab.
local function search(ids)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.MultiSearchExact) then return end
    if not ns.AuctionFrame() then
        ns.Print("Ouvre l'hôtel des ventes pour lancer la recherche.")
        return
    end
    local terms = {}
    for _, id in ipairs(ids) do
        local name = fullName(id)
        if name then terms[#terms + 1] = name end
    end
    if #terms > 0 then pcall(api.MultiSearchExact, ADDON, terms) end
end

-- Crates for sale, filtered and sorted. Crates none of whose fills has a price go last.
local function buildList()
    local d = db()
    local result = {}
    cheapest = nil
    local level = UnitLevel("player")
    for crateID, crate in pairs(ns.CRATES) do
        local cratePrice = ns.AuctionPrice(crateID)
        if cratePrice then
            if not cheapest or cratePrice < cheapest[2] then cheapest = { crateID, cratePrice } end
            local tooHigh = ns.CRATE_LEVELS[crate.rank] > level
            if (not d.crateRank or d.crateRank == crate.rank) and not (tooHigh and not d.showHighCrates) then
                local e = { crateID = crateID, crate = crate, cratePrice = cratePrice, tooHigh = tooHigh }
                local best, fillCost = ns.CrateBestFill(crate)
                if best then
                    e.fill = crate.fills[best]
                    e.cost = cratePrice + fillCost
                    e.favorPerGold = crate.favor / (e.cost / 10000)
                end
                result[#result + 1] = e
            end
        end
    end
    local byPrice = d.crateSort == "price"
    table.sort(result, function(a, b)
        if (a.cost ~= nil) ~= (b.cost ~= nil) then return a.cost ~= nil end
        if a.cost and a.cost ~= b.cost then
            if byPrice then return a.cost < b.cost end
            if a.favorPerGold ~= b.favorPerGold then return a.favorPerGold > b.favorPerGold end
        end
        if a.cratePrice ~= b.cratePrice then return a.cratePrice < b.cratePrice end
        return a.crateID < b.crateID
    end)
    return result
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------
local Refresh

local function changed()
    offset = 0
    Refresh()
end

-- Filter bar, like the Commissions tab: rank and what to hide, remembered across sessions.
local rankDropdown = ns.CreateDropdown(body, 120, function()
    local rank = db().crateRank
    return rank and L.rank:format(RANK_NAMES[rank]) or L.rankAll
end, function()
    local d = db()
    local items = { { text = L.all, choice = true, checked = not d.crateRank,
        onClick = function() d.crateRank = nil end } }
    for i, name in ipairs(RANK_NAMES) do
        items[#items + 1] = { text = ("|c%s%s|r"):format(RANK_COLORS[i], name), choice = true,
            checked = d.crateRank == i, onClick = function() d.crateRank = i end }
    end
    return items
end, changed)
rankDropdown:SetPoint("TOPLEFT", 10, -32)

-- Hidden by default: showHighCrates is only set once the option is unchecked.
local hideDropdown = ns.CreateDropdown(body, 120, function()
    return db().showHighCrates and L.hideNone or L.hideCount:format(1)
end, function()
    local d = db()
    return { { text = L.hideHigh, tooltip = L.hideHighTip, checked = not d.showHighCrates,
        onClick = function() d.showHighCrates = not d.showHighCrates or nil end } }
end, changed)
hideDropdown:SetPoint("LEFT", rankDropdown, "RIGHT", 6, 0)

-- The cheapest crate for a Forged Delivery Receipt, on the right of the filter row.
local receipt = CreateFrame("Button", nil, body)
receipt:SetSize(300, 22)
receipt:SetPoint("TOPRIGHT", -12, -32)
receipt.text = receipt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
receipt.text:SetPoint("RIGHT")
receipt.text:SetJustifyH("RIGHT")
receipt:SetScript("OnEnter", function(self)
    if not cheapest then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetItemByID(cheapest[1])
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.receiptTip, 1, 1, 1, true)
    GameTooltip:Show()
end)
receipt:SetScript("OnLeave", GameTooltip_Hide)
receipt:SetScript("OnClick", function()
    if cheapest then search({ cheapest[1] }) end
end)

-- Column headers: clicking Prix or Fav/po sorts by it. Placed over their column once the rows exist.
local RATIO_X, PRICE_X = -8, -70
local function header(text, column, sortKey)
    local b = CreateFrame("Button", nil, body)
    b:SetSize(80, 16)
    b.column = column
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.text:SetPoint("RIGHT")
    b.text:SetText(text)
    b:SetScript("OnClick", function()
        db().crateSort = sortKey
        offset = 0
        Refresh()
    end)
    b.sortKey = sortKey
    return b
end
local headers = { header(L.favorPerGold, "ratio", "favor"), header(L.price, "price", "price") }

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

local rows = {}
for i = 1, VISIBLE_ROWS do
    local row = CreateFrame("Button", nil, body)
    row:SetSize(WIDTH - 20, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 10, -80 - (i - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_HEIGHT - 2, ROW_HEIGHT - 2)
    row.icon:SetPoint("LEFT", 2, 0)

    row.ratio = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.ratio:SetPoint("RIGHT", 2 + RATIO_X, 0)
    row.ratio:SetWidth(56)
    row.ratio:SetJustifyH("RIGHT")

    row.price = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.price:SetPoint("RIGHT", 2 + PRICE_X, 0)
    row.price:SetWidth(105)
    row.price:SetWordWrap(false)
    row.price:SetJustifyH("RIGHT")

    row.fill = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.fill:SetPoint("RIGHT", row.price, "LEFT", -10, 0)
    row.fill:SetWidth(190)
    row.fill:SetJustifyH("LEFT")
    row.fill:SetWordWrap(false)

    row.favor = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.favor:SetPoint("RIGHT", row.fill, "LEFT", -10, 0)
    row.favor:SetWidth(40)
    row.favor:SetJustifyH("RIGHT")

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.favor, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        if not self.entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.entry.crateID) -- Core.lua adds the favor and the fills
        GameTooltip:AddDoubleLine("Prix de la caisse", ns.CoinText(self.entry.cratePrice), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self)
        local e = self.entry
        if not e then return end
        if IsModifiedClick("CHATLINK") then
            local _, link = GetItemInfo(e.crateID)
            if link then ChatEdit_InsertLink(link) end
            return
        end
        search({ e.crateID, e.fill and e.fill[1] })
    end)

    rows[i] = row
end

-- Every header sits on the same line, just above its column: the count over the names, the
-- others aligned like the values below them.
status:SetPoint("BOTTOMLEFT", rows[1].icon, "TOPLEFT", 0, 6)
for _, col in ipairs({ { "favor", L.favor, "RIGHT" }, { "fill", L.fill, "LEFT" } }) do
    local h = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("BOTTOM" .. col[3], rows[1][col[1]], "TOP" .. col[3], 0, 6)
    h:SetTextColor(0.6, 0.6, 0.6)
    h:SetText(col[2])
end
for _, h in ipairs(headers) do
    h:SetPoint("BOTTOMRIGHT", rows[1][h.column], "TOPRIGHT", 0, 2)
end

function Refresh()
    local d = db()
    rankDropdown:Update()
    hideDropdown:Update()
    for _, h in ipairs(headers) do
        local active = (d.crateSort or "favor") == h.sortKey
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

    if cheapest then
        receipt.text:SetText(L.receipt:format(shortName(cheapest[1]) or "…", ns.CoinText(cheapest[2])))
        receipt:Show()
    else
        receipt:Hide()
    end

    for i, row in ipairs(rows) do
        local e = list[offset + i]
        row.entry = e
        if e then
            row.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.crateID)
                or GetItemIcon(e.crateID))
            row.icon:SetDesaturated(e.tooHigh)
            local name = shortName(e.crateID) or "…"
            local rank = e.crate.rank
            row.name:SetText(e.tooHigh and ("|cff808080" .. name .. "|r")
                or ("|c%s%s|r"):format(RANK_COLORS[rank], name))
            row.favor:SetText("+" .. e.crate.favor)
            if e.cost then
                row.fill:SetText(("%d × %s"):format(e.fill[2], fullName(e.fill[1]) or "…"))
                row.fill:SetTextColor(1, 1, 1)
                row.price:SetText(ns.CoinText(e.cost))
                row.ratio:SetText(("|cff20ff20%.2f|r"):format(e.favorPerGold))
            else
                row.fill:SetText(L.fillUnknown)
                row.fill:SetTextColor(0.5, 0.5, 0.5)
                row.price:SetText(ns.CoinText(e.cratePrice) .. " |cff808080+ ?|r")
                row.ratio:SetText("|cff808080—|r")
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

ns.RefreshCrates = Refresh
ns.ScrollCrates = function(delta)
    offset = offset - delta * 3
    Refresh()
end
ns.ResetCratesScroll = function() offset = 0 end
