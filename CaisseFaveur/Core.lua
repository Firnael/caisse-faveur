-- Caisse Faveur: adds to a Waylaid Crate's tooltip ("Caisse détournée") the Trader's Favor
-- ("Faveur marchande", currency 3402) it gives once sealed and turned in.

local CURRENCY_ID = 3402

-- Grid from the Mamytwink guide: raw-material crates give half of processed-material ones.
-- Artisan amounts are not known yet.
local GRID = {
    apprentice = { raw = 5,  processed = 10 },
    journeyman = { raw = 10, processed = 20 },
    expert     = { raw = 15, processed = 30 },
}

-- Exact amounts by item ID. "source" ones are quoted by the guide; the others follow its grid
-- from the crate's rank and material (names checked on Wowhead).
local AMOUNTS = {
    [248682] = 5,  -- Apprentice Herbs            (source)
    [248683] = 5,  -- Apprentice Ore
    [248684] = 5,  -- Apprentice Textiles
    [248685] = 5,  -- Apprentice Curiosities
    [248686] = 10, -- Journeyman Herbs            (source)
    [248687] = 10, -- Journeyman Ore
    [248688] = 10, -- Journeyman Textiles
    [248689] = 10, -- Journeyman Curiosities
    [248690] = 15, -- Earthly Expert Herbs        (source)
    [248691] = 15, -- Flowering Expert Herbs
    [248692] = 15, -- Expert Ore
    [248693] = 15, -- Expert Textiles
    [248703] = 10, -- Apprentice Bars             (source)
    [248706] = 20, -- Journeyman Bars             (source)
    [248709] = 30, -- Expert Bars                 (source)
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

local function addLine(tooltip, itemID)
    if type(itemID) ~= "number" or isSecret(itemID) then return end

    local amount, guessed = AMOUNTS[itemID], false
    if not amount then
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
            or GetItemInfo(itemID)
        if type(name) ~= "string" or isSecret(name) then return end
        amount = guessFromName(name)
        if not amount then return end
        guessed = amount ~= "?"
    end

    local name, icon = currencyLabel()
    tooltip:AddDoubleLine(name, (guessed and "~" or "") .. amount .. icon, 1, 0.82, 0, 1, 1, 1)
    tooltip:Show()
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
