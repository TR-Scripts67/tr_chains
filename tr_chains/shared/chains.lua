-- What client and server both need to know about the pieces: chains, watches and bracelets.

Chains = {}

-- Player state bags. Set by the server only, replicated to every client.
Chains.WORN = 'tr_chains' -- what the player wears: { chain = item, watch = item, bracelet = item }, or nil
Chains.BUSY = 'tr_chains_busy' -- true while the player is in a snatch

-- Every kind of piece.
Chains.SLOTS = { 'chain', 'watch', 'bracelet' }

-- Masked: some natives give hashes signed, others unsigned.
local FEMALE = `mp_f_freemode_01` & 0xFFFFFFFF

-- Where each kind's pieces are configured.
Chains.LISTS = { chain = 'chains', watch = 'watches', bracelet = 'bracelets' }

local items = {} ---@type table<string, { slot: string, def: table }>

for _, slot in ipairs(Chains.SLOTS) do
    for item, def in pairs(Config[Chains.LISTS[slot]] or {}) do
        if items[item] then
            print(('^3[tr_chains] %s is set up as both a %s and a %s; using it as a %s^7'):format(item, items[item].slot, slot, items[item].slot))
        else
            items[item] = { slot = slot, def = def }
        end
    end
end

---Which kind of piece an item is ('chain', 'watch' or 'bracelet'), or nil when it isn't one.
---@param item string
---@return string?
function Chains.slotOf(item)
    local entry = type(item) == 'string' and items[item]
    return entry and entry.slot or nil
end

---Every configured piece: item -> slot.
---@return table<string, string>
function Chains.all()
    local out = {}
    for item, entry in pairs(items) do out[item] = entry.slot end
    return out
end

---What a piece looks like on a ped model: its slot, drawable and texture. Nil when the piece has no
---version for that model (e.g. only `male` and a female ped).
---@param item string
---@param model integer
---@return string? slot
---@return integer? drawable
---@return integer? texture
function Chains.variant(item, model)
    local entry = type(item) == 'string' and items[item]
    if not entry then return end

    local slot, def = entry.slot, entry.def
    local sex = def[model & 0xFFFFFFFF == FEMALE and 'female' or 'male']
    local drawable = sex and sex[slot] or def[slot]
    if not drawable then return end

    return slot, drawable, sex and sex.texture or def.texture or 0
end

---The item's label from the inventory, or the item name.
---@param item string
---@return string
function Chains.label(item)
    local def = TR.inventory.getItem(item)
    return def and def.label or item
end

---The no-snatch zone (Config.snatch.safeZones) these coords are in, or nil.
---@param coords vector3
---@return table?
function Chains.safeZone(coords)
    for _, zone in ipairs(Config.snatch.safeZones or {}) do
        if #(coords - zone.coords) <= zone.radius then return zone end
    end
end
