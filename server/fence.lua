-- The fence (Config.fence): an NPC who buys stolen pieces. The server picks where he stands, shares
-- it with every client through a GlobalState key, and on a sale checks the player is at him, takes
-- every stolen piece they carry and pays for them.

local t = TR.locale.t
local cfg = Config.fence

if not cfg or not cfg.enabled then return end

local KEY = 'tr_chains:fence'
local REACH = 4.0 -- metres from the fence to sell
local ACCOUNTS = { cash = true, bank = true, dirty = true }

if not ACCOUNTS[cfg.account] then
    return TR.log.error('tr_chains: Config.fence.account must be "cash", "bank" or "dirty", the fence is off.')
end

-- Which of Config.fence.locations he stands at (indexes).
local spots = {}
if #cfg.locations > 0 then
    if cfg.randomLocation then
        spots[1] = math.random(#cfg.locations)
    else
        for i in ipairs(cfg.locations) do spots[i] = i end
    end
end
GlobalState[KEY] = spots

local function atFence(src)
    local at = GetEntityCoords(GetPlayerPed(src))
    for _, i in ipairs(spots) do
        local spot = cfg.locations[i]
        if #(at - vector3(spot.x, spot.y, spot.z)) <= REACH then return true end
    end
    return false
end

---What he pays for one of these, at random between the item's two prices.
local function price(item)
    local range = cfg.prices[item] or cfg.prices.default
    if type(range) ~= 'table' or not tonumber(range[1]) then return 0 end

    local low, high = math.floor(range[1]), math.floor(tonumber(range[2]) or range[1])
    if high < low then low, high = high, low end
    return math.max(0, math.random(low, high))
end

---The item dirty money is paid in, or nil to pay it into the framework's account (Config.fence.dirtyMoney).
local function dirtyItem()
    local item = (cfg.dirtyMoney or {}).item
    if item == 'auto' then
        if TR.system('framework') == 'esx' then return end
        return TR.system('inventory') == 'qb_inventory' and 'markedbills' or 'black_money'
    end
    return type(item) == 'string' and item ~= '' and item or nil
end

---Pays the player. Returns false and a locale key when it can't.
local function pay(src, total)
    if total == 0 then return true end

    local item = cfg.account == 'dirty' and dirtyItem()
    if not item then
        return TR.player.addMoney(src, cfg.account, total, 'tr_chains fence'), 'error.try_again'
    end

    if not TR.inventory.getItem(item) then
        TR.log.error('tr_chains: Config.fence.dirtyMoney item "%s" does not exist in the inventory', item)
        return false, 'error.try_again'
    end

    local bag = (cfg.dirtyMoney or {}).bag
    if bag == 'auto' then bag = item == 'markedbills' end

    local count, metadata = total, nil
    if bag then count, metadata = 1, { worth = total } end

    if not TR.inventory.canCarry(src, item, count, metadata) then return false, 'fence.full' end
    return TR.inventory.addItem(src, item, count, metadata) == true, 'error.try_again'
end

local function log(src, sold, total)
    local list = table.concat(sold, ', ')
    TR.log.info('%s (%d) sold stolen jewelry to the fence for %d: %s', GetPlayerName(src) or '?', src, total, list)

    Chains.discord({
        title = 'Stolen jewelry sold',
        description = list,
        color = 0x8E44AD,
        fields = {
            { name = 'Seller', value = ('%s (%d)'):format(GetPlayerName(src) or '?', src), inline = true },
            { name = 'Paid', value = ('%d (%s)'):format(total, cfg.account), inline = true },
        },
    })
end

TR.callback.register('tr_chains:fence:sell', function(src)
    if cfg.blockedJobs and TR.player.hasJob(src, cfg.blockedJobs) then return false, 'fence.blocked_job' end
    if Player(src).state[Chains.BUSY] then return false, 'error.busy' end
    if not atFence(src) then return false, 'fence.too_far' end

    -- Take every stolen piece, keeping what was taken to give it back if paying fails.
    local taken, sold, count, total = {}, {}, 0, 0
    for item in pairs(Chains.all()) do
        for _, stack in ipairs(TR.inventory.getSlots(src, item)) do
            local amount = stack.count or 1
            if type(stack.metadata) == 'table' and stack.metadata.stolen and amount > 0
                and TR.inventory.removeItem(src, item, amount, nil, stack.slot) then
                taken[#taken + 1] = { item = item, count = amount, metadata = stack.metadata }
                sold[#sold + 1] = ('%dx %s'):format(amount, item)
                count = count + amount
                for _ = 1, amount do total = total + price(item) end
            end
        end
    end

    if count == 0 then return false, 'fence.nothing' end

    local paid, why = pay(src, total)
    if not paid then
        for _, piece in ipairs(taken) do TR.inventory.addItem(src, piece.item, piece.count, piece.metadata) end
        return false, why
    end

    -- A sold piece they were wearing comes off now (unless they still have another of that item).
    for _, piece in ipairs(taken) do
        local slot = Chains.slotOf(piece.item)
        if Chains.worn(src, slot) == piece.item and not TR.inventory.hasItem(src, piece.item) then
            Chains.remove(src, slot, 'removed')
        end
    end

    log(src, sold, total)

    -- For other scripts: AddEventHandler('tr_chains:fenced', function(src, sold, total) end) on the server.
    TriggerEvent('tr_chains:fenced', src, sold, total)
    return true, { count = count, total = total }
end, {
    schema = {},
    rateLimit = { max = 1, window = 2000 },
})
