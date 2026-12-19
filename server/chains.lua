-- The server decides who wears what (the player's Chains.WORN state bag); clients only draw it.
-- A piece stays on while its item is in the player's inventory and comes off as soon as it isn't.
-- Each player wears at most one piece per slot: a chain, a watch and a bracelet.

local t = TR.locale.t

local worn = {} ---@type table<integer, table<string, string>> src -> slot -> item

local function kvpKey(src)
    local identifier = TR.player.getIdentifier(src)
    return identifier and ('worn:%s'):format(identifier)
end

local function connected(src)
    return GetPlayerName(src) ~= nil
end

local function noun(slot)
    return t(('slot.%s'):format(slot))
end

---Sends what the player wears to every client and remembers it for next time.
local function publish(src)
    local pieces = worn[src]
    if pieces and next(pieces) == nil then
        pieces = nil
        worn[src] = nil
    end

    if connected(src) then Player(src).state:set(Chains.WORN, pieces, true) end

    if Config.remember then
        local key = kvpKey(src)
        if not key then return end
        if pieces then SetResourceKvp(key, json.encode(pieces)) else DeleteResourceKvp(key) end
    end
end

---What the player wears in a slot, or every slot (slot -> item) without one.
---@param src integer
---@param slot? string
---@return string | table<string, string> | nil
function Chains.worn(src, slot)
    local pieces = worn[src]
    if slot then return pieces and pieces[slot] end
    return pieces
end

---Puts a piece on a player who has its item, replacing what they wore in that slot.
---Returns false and a reason when they can't wear it.
---@param src integer
---@param item string
---@return boolean ok
---@return string? reason locale key
function Chains.wear(src, item)
    local slot = Chains.slotOf(item)
    if not slot then return false, 'error.not_wearable' end
    if not TR.inventory.hasItem(src, item) then return false, 'error.no_item' end
    if not Chains.variant(item, GetEntityModel(GetPlayerPed(src))) then return false, 'error.wrong_model' end

    worn[src] = worn[src] or {}
    worn[src][slot] = item
    publish(src)
    return true
end

---Takes off what a player wears in a slot. reason 'lost' tells them it came off because the item is gone.
---@param src integer
---@param slot string
---@param reason? 'lost' | 'removed' | 'snatched'
function Chains.remove(src, slot, reason)
    local item = worn[src] and worn[src][slot]
    if not item then return end

    worn[src][slot] = nil
    publish(src)

    if reason == 'lost' then
        TR.notify.send(src, { description = t('wear.lost', { item = Chains.label(item) }), type = 'warning' })
    end
end

---Takes off every piece whose item is no longer in the player's inventory.
local function check(src)
    local pieces = worn[src]
    if not pieces or not TR.player.isLoaded(src) then return end

    for slot, item in pairs(pieces) do
        if not TR.inventory.hasItem(src, item) then Chains.remove(src, slot, 'lost') end
    end
end

CreateThread(function()
    while true do
        Wait(Config.checkInterval)
        for src in pairs(worn) do check(src) end
    end
end)

-- With ox_inventory, check right after a piece's item moves (dropped, given, stored, taken in a search)
-- instead of waiting for the next round. The hook runs before the move, so check a moment later.
if TR.system('inventory') == 'ox_inventory' then
    local filter = {}
    for item in pairs(Chains.all()) do filter[item] = true end

    exports.ox_inventory:registerHook('swapItems', function(payload)
        for _, inv in ipairs({ payload.source, payload.fromInventory, payload.toInventory }) do
            local src = tonumber(inv)
            if src and worn[src] then SetTimeout(250, function() check(src) end) end
        end
    end, { itemFilter = filter })
end

---------------------------------------------------------------------------------------------------
-- Using the item
---------------------------------------------------------------------------------------------------

-- Using an item puts it on, or takes it off when it's the one being worn. The item stays.
-- The client plays the animation first, then asks for the change with tr_chains:set.
for item, slot in pairs(Chains.all()) do
    TR.inventory.onUse(item, function(src)
        if Player(src).state[Chains.BUSY] then
            return TR.notify.send(src, { description = t('error.busy'), type = 'error' })
        end

        TriggerClientEvent('tr_chains:use', src, item, Chains.worn(src, slot) ~= item)
    end)
end

TR.callback.register('tr_chains:set', function(src, item, on)
    local slot = Chains.slotOf(item)
    if not slot then return false, 'error.not_wearable' end
    if Player(src).state[Chains.BUSY] then return false, 'error.busy' end

    if on then return Chains.wear(src, item) end

    if Chains.worn(src, slot) == item then Chains.remove(src, slot, 'removed') end
    return true
end, {
    schema = { { type = 'string', max = 64 }, 'boolean' },
    rateLimit = { max = 2, window = 1000 },
})

---------------------------------------------------------------------------------------------------
-- Joining and leaving
---------------------------------------------------------------------------------------------------

---What was remembered for a player: slot -> item. Older versions remembered one chain item as text.
local function remembered(raw)
    if not raw then return {} end

    local ok, pieces = pcall(json.decode, raw)
    if not ok or type(pieces) ~= 'table' then
        local slot = Chains.slotOf(raw)
        return slot and { [slot] = raw } or {}
    end

    local out = {}
    for slot, item in pairs(pieces) do
        if Chains.slotOf(item) == slot then out[slot] = item end
    end
    return out
end

-- Put the remembered pieces back on once the player's inventory has loaded.
TR.player.onLoaded(function(src)
    if not Config.remember then return end

    local key = kvpKey(src)
    if not key then return end

    local pending = remembered(GetResourceKvpString(key))
    if next(pending) == nil then return DeleteResourceKvp(key) end

    -- The inventory and the character's ped model can take a few seconds to load after the character.
    for _ = 1, 20 do
        if not connected(src) then return end

        for slot, item in pairs(pending) do
            if Chains.worn(src, slot) or Chains.wear(src, item) then pending[slot] = nil end
        end

        if next(pending) == nil then return end
        Wait(1000)
    end

    -- Forget the pieces they lost while they were away; keep the rest for next time.
    for slot, item in pairs(pending) do
        if not TR.inventory.hasItem(src, item) then pending[slot] = nil end
    end
    if not worn[src] and next(pending) == nil then DeleteResourceKvp(key) end
end)

-- Logging out or leaving keeps what's remembered; only this session forgets it.
TR.player.onUnloaded(function(src)
    if not worn[src] then return end

    worn[src] = nil
    if connected(src) then Player(src).state:set(Chains.WORN, nil, true) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for src in pairs(worn) do
        if connected(src) then Player(src).state:set(Chains.WORN, nil, true) end
    end
end)

-- For other scripts --------------------------------------------------------------------------------

exports('getWorn', function(src, slot) return Chains.worn(src, slot) end)
exports('wear', function(src, item) return Chains.wear(src, item) end)
exports('remove', function(src, slot) return Chains.remove(src, slot, 'removed') end)
