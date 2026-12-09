-- Waylaid Crates ("Caisse détournée : ..."), by item ID: rank (1 Apprentice, 2 Journeyman,
-- 3 Expert, 4 Artisan), the Trader's Favor the sealed crate gives, and the bundles that fill it
-- ({ item, count }: any one of them fills the crate).
-- Fills from wowhandbook.com, wow-professions.com and wowforever.ninja (client 1.60.1); favor from
-- wow-professions.com, which matches the Mamytwink grid: herbs, ore, textiles and curiosities give
-- half of fabrics, ingots and parts. Item IDs from azeroth.wiki (2026-12-07).
local _, ns = ...

ns.CRATE_LEVELS = { 10, 10, 20, 35 } -- level a crate of each rank requires

ns.CRATES = {
    -- Apprentice
    [248682] = { rank = 1, favor = 5, fills = { -- Herbs
        { 2447, 20 }, { 765, 20 }, { 2449, 10 }, { 785, 10 }, { 2450, 10 } } },
    [248683] = { rank = 1, favor = 5, fills = { -- Ore
        { 2770, 20 }, { 2771, 20 } } },
    [248684] = { rank = 1, favor = 5, fills = { -- Textiles
        { 2589, 40 }, { 2318, 20 } } },
    [248685] = { rank = 1, favor = 5, fills = { -- Curiosities
        { 10940, 20 }, { 10939, 4 }, { 10978, 6 }, { 11084, 2 } } },
    [248702] = { rank = 1, favor = 10, fills = { -- Fabrics
        { 4231, 2 }, { 2996, 20 } } },
    [248703] = { rank = 1, favor = 10, fills = { -- Ingots
        { 2840, 20 }, { 3576, 20 }, { 2841, 10 } } },
    [248704] = { rank = 1, favor = 10, fills = { -- Parts
        { 4359, 16 }, { 4361, 16 }, { 4363, 4 } } },

    -- Journeyman
    [248686] = { rank = 2, favor = 10, fills = { -- Herbs
        { 3820, 10 }, { 2453, 10 }, { 3355, 10 }, { 3369, 10 }, { 3356, 10 } } },
    [248687] = { rank = 2, favor = 10, fills = { -- Ore
        { 2775, 10 }, { 2772, 20 } } },
    -- Wool Cloth: 20 in two guides, 40 in the third.
    [248688] = { rank = 2, favor = 10, fills = { -- Textiles
        { 2592, 20 }, { 4306, 40 }, { 2319, 20 } } },
    [248689] = { rank = 2, favor = 10, fills = { -- Curiosities
        { 11083, 20 }, { 11082, 4 }, { 11138, 6 }, { 11139, 2 } } },
    [248705] = { rank = 2, favor = 20, fills = { -- Fabrics
        { 2997, 6 }, { 4305, 10 }, { 4233, 2 } } },
    [248706] = { rank = 2, favor = 20, fills = { -- Ingots
        { 2842, 10 }, { 3575, 20 } } },
    [248707] = { rank = 2, favor = 20, fills = { -- Parts
        { 4371, 8 }, { 4375, 7 }, { 4382, 4 }, { 10558, 45 } } },

    -- Expert
    [248690] = { rank = 3, favor = 15, fills = { -- Earthly Herbs
        { 3357, 20 }, { 3818, 10 }, { 3821, 10 }, { 3358, 10 } } },
    [248691] = { rank = 3, favor = 15, fills = { -- Flowering Herbs
        { 3819, 10 }, { 4625, 10 }, { 8831, 20 }, { 8836, 10 } } },
    [248692] = { rank = 3, favor = 15, fills = { -- Ore
        { 2776, 10 }, { 3858, 20 } } },
    [248693] = { rank = 3, favor = 15, fills = { -- Textiles
        { 4338, 40 }, { 4234, 20 } } },
    [248694] = { rank = 3, favor = 15, fills = { -- Curiosities
        { 11137, 20 }, { 11135, 4 }, { 11177, 6 }, { 11178, 2 } } },
    [248708] = { rank = 3, favor = 30, fills = { -- Fabrics
        { 4339, 8 }, { 4236, 2 } } },
    [248709] = { rank = 3, favor = 30, fills = { -- Ingots
        { 3860, 20 }, { 3859, 15 }, { 3577, 10 } } },
    [248710] = { rank = 3, favor = 30, fills = { -- Parts
        { 4387, 8 }, { 10559, 5 }, { 10560, 12 }, { 10561, 5 } } },

    -- Artisan
    [248695] = { rank = 4, favor = 20, fills = { -- Earthly Herbs
        { 13464, 10 }, { 8838, 20 }, { 8839, 10 }, { 8845, 10 }, { 8846, 10 } } },
    [248696] = { rank = 4, favor = 20, fills = { -- Flowering Herbs
        { 13463, 20 }, { 13465, 20 }, { 13466, 20 }, { 13467, 20 } } },
    [248697] = { rank = 4, favor = 20, fills = { -- Ore
        { 7911, 10 }, { 10620, 20 }, { 11370, 20 } } },
    [248698] = { rank = 4, favor = 20, fills = { -- Textiles
        { 14047, 40 }, { 4304, 20 }, { 8170, 20 } } },
    [248699] = { rank = 4, favor = 20, fills = { -- Curiosities
        { 11176, 20 }, { 11175, 4 }, { 14343, 6 }, { 14344, 2 } } },
    [248711] = { rank = 4, favor = 40, fills = { -- Fabrics
        { 14048, 8 }, { 8172, 2 } } },
    [248712] = { rank = 4, favor = 40, fills = { -- Ingots
        { 11371, 2 }, { 6037, 10 }, { 12359, 20 } } },
    [248713] = { rank = 4, favor = 40, fills = { -- Parts
        { 15994, 5 }, { 18631, 5 }, { 16000, 2 } } },
}

-- Cheapest bundle that fills the crate at Auctionator's prices: its index in crate.fills and its
-- cost in copper, or nil when none of them has a price.
function ns.CrateBestFill(crate)
    local best, bestCost
    for i, fill in ipairs(crate.fills) do
        local unit = ns.AuctionPrice(fill[1])
        if unit and (not bestCost or unit * fill[2] < bestCost) then
            best, bestCost = i, unit * fill[2]
        end
    end
    return best, bestCost
end
