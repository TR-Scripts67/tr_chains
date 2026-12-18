-- The server runs every snatch: it checks the requirements, places both players, plays Grip for
-- both sides (shared/grip.lua) from nothing but when each holds and lets go of the key, moves the
-- piece (chain, watch or bracelet) and hands it over. Clients only show the game and report holding
-- the key, stamped with when they did it: the server plays each side from those stamps, so its grip
-- is exactly the one the player sees, however laggy their connection.

local t = TR.locale.t
local cfg = Config.snatch
local game = cfg.game

-- shared/grip.lua missing means the server still runs an older fxmanifest of this resource.
if not Grip then
    return TR.log.error('tr_chains: shared/grip.lua is not loaded, snatching is off. Run "refresh" then "ensure tr_chains" in the server console.')
end

local TICK = 50 -- ms between steps of the game
local SYNC = 2 -- steps between updates sent to the players
local MAX_LAG = 1000 -- ms: presses stamped longer ago than this count from this long ago
local UNARMED = `WEAPON_UNARMED` & 0xFFFFFFFF

local matches = {} ---@type table<integer, table>
local playing = {} ---@type table<integer, integer> src -> match id
local nextId = 0

local cooldowns = {} ---@type table<string, integer> robber -> os.time() they can try again
local protected = {} ---@type table<string, integer> owner -> os.time() they can be targeted again

TR.callback.setTimeout(5000)

local function who(src)
    return TR.player.getIdentifier(src) or ('src:%d'):format(src)
end

local function connected(src)
    return GetPlayerName(src) ~= nil
end

local function distance(a, b)
    return #(GetEntityCoords(GetPlayerPed(a)) - GetEntityCoords(GetPlayerPed(b)))
end

local function setBusy(src, busy)
    if connected(src) then Player(src).state:set(Chains.BUSY, busy or nil, true) end
end

local function hasWeapon(src)
    local weapon = GetSelectedPedWeapon(GetPlayerPed(src)) & 0xFFFFFFFF
    if weapon == 0 or weapon == UNARMED then return false end
    if not cfg.weapons then return true end

    for _, name in ipairs(cfg.weapons) do
        if joaat(name) & 0xFFFFFFFF == weapon then return true end
    end
    return false
end

local QBCore

---Whether the framework has them dead or in last stand (QBCore / Qbox metadata), or one of
---Config.snatch.downStates is set on them.
local function isDown(src)
    local state = Player(src).state
    for _, key in ipairs(cfg.downStates or {}) do
        if state[key] then return true end
    end

    local framework = TR.system('framework')
    local ok, player = pcall(function()
        if framework == 'qbx' then return exports.qbx_core:GetPlayer(src) end
        if framework == 'qb' then
            QBCore = QBCore or exports['qb-core']:GetCoreObject()
            return QBCore.Functions.GetPlayer(src)
        end
    end)

    local metadata = ok and player and player.PlayerData and player.PlayerData.metadata
    return type(metadata) == 'table' and (metadata.isdead == true or metadata.inlaststand == true)
end

local function policeOnDuty()
    local count = 0
    for _, src in ipairs(TR.player.getPlayers()) do
        if TR.player.hasJob(src, cfg.policeJobs, true) then count = count + 1 end
    end
    return count
end

---Random phases for a side's sweet spot, so the two sides' spots wander differently.
local function phase()
    return { math.random() * math.pi * 2, math.random() * math.pi * 2 }
end

---Where the two players stand while they struggle: facing each other `spacing` apart, around the
---middle of where they were. GTA headings: 0 is north, counter-clockwise.
local function scene(robber, victim)
    local a, b = GetEntityCoords(GetPlayerPed(robber)), GetEntityCoords(GetPlayerPed(victim))
    local dx, dy = b.x - a.x, b.y - a.y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then dx, dy, length = 0.0, 1.0, 1.0 end
    dx, dy = dx / length, dy / length

    local mx, my, half = (a.x + b.x) / 2, (a.y + b.y) / 2, game.spacing / 2
    local heading = math.deg(math.atan(-dx, dy)) % 360

    return {
        robber = { x = mx - dx * half, y = my - dy * half, z = a.z, heading = heading },
        victim = { x = mx + dx * half, y = my + dy * half, z = b.z, heading = (heading + 180) % 360 },
    }
end

local function noun(slot)
    return t(('slot.%s'):format(slot))
end

---The item's metadata, marked stolen from the owner (Config.stolen).
local function stolen(metadata, owner)
    local out = {}
    for key, value in pairs(type(metadata) == 'table' and metadata or {}) do out[key] = value end

    local name = (Config.stolen or {}).showOwner and TR.player.getName(owner) or nil
    out.stolen = true
    out.stolenFrom = name
    out.description = name and t('stolen.from', { name = name }) or t('stolen.description')
    return out
end

---Moves one item (with its metadata, marked stolen) from the owner to the robber and takes the piece
---off the owner.
---@return boolean ok
---@return string? reason
local function transfer(owner, robber, slot, item)
    local stack = TR.inventory.getSlots(owner, item)[1]
    if not stack then return false, 'gone' end

    local metadata = stolen(stack.metadata, owner)
    if not TR.inventory.canCarry(robber, item, 1, metadata) then return false, 'full' end
    if not TR.inventory.removeItem(owner, item, 1, nil, stack.slot) then return false, 'gone' end

    if not TR.inventory.addItem(robber, item, 1, metadata) then
        TR.inventory.addItem(owner, item, 1, stack.metadata)
        return false, 'full'
    end

    Chains.remove(owner, slot, 'snatched')
    return true
end

local function log(robber, owner, item, result)
    TR.log.info('%s (%d) tried to snatch %s from %s (%d): %s', GetPlayerName(robber) or '?', robber, item,
        GetPlayerName(owner) or '?', owner, result)

    Chains.discord({
        title = 'Jewelry snatch',
        description = result,
        color = result == 'snatched' and 0xE67E22 or 0x95A5A6,
        fields = {
            { name = 'Robber', value = ('%s (%d)'):format(GetPlayerName(robber) or '?', robber), inline = true },
            { name = 'Owner', value = ('%s (%d)'):format(GetPlayerName(owner) or '?', owner), inline = true },
            { name = 'Item', value = item, inline = true },
        },
    })
end

---Ends a match. winner: 'robber', 'victim' or nil (called off, nobody wins).
local function finish(m, winner, reason)
    if m.done then return end
    m.done = true
    matches[m.id] = nil

    for src in pairs(m.sides) do
        playing[src] = nil
        setBusy(src, false)
    end

    protected[m.victimKey] = os.time() + cfg.protection

    local robber, victim = m.robber, m.victim
    local vars = { item = Chains.label(m.item), thing = noun(m.slot) }
    local result = winner == 'robber' and 'snatched' or winner == 'victim' and 'fought_off' or reason

    if winner == 'robber' then
        local ok, why = transfer(victim, robber, m.slot, m.item)
        if not ok then
            result = why == 'full' and 'robber_full' or 'chain_gone'
            winner = nil
        end
    end

    if winner == 'robber' then
        TR.notify.send(robber, { description = t('snatch.robber_won', vars), type = 'success' })
        TR.notify.send(victim, { description = t('snatch.victim_lost', vars), type = 'error' })
    elseif winner == 'victim' then
        local key = reason == 'escaped' and 'snatch.robber_escaped' or 'snatch.robber_lost'
        TR.notify.send(robber, { description = t(key, vars), type = 'error' })
        TR.notify.send(victim, { description = t(reason == 'escaped' and 'snatch.victim_escaped' or 'snatch.victim_won', vars), type = 'success' })
    else
        local key = result == 'robber_full' and 'snatch.robber_full' or 'snatch.called_off'
        if connected(robber) then TR.notify.send(robber, { description = t(key, vars), type = 'warning' }) end
        if connected(victim) then TR.notify.send(victim, { description = t('snatch.called_off'), type = 'info' }) end
    end

    for src, side in pairs(m.sides) do
        if connected(src) then
            TriggerClientEvent('tr_chains:snatch:ended', src, m.id, winner == side.role, winner == nil)
        end
    end

    log(robber, victim, m.item, result)

    -- For other scripts: TriggerEvent('tr_chains:snatched', robber, owner, item, result) on the server.
    TriggerEvent('tr_chains:snatched', robber, victim, m.item, result)
end

---Sends each player the chain's position and how fast it's moving, so they can draw it in between.
local function sync(m)
    for src in pairs(m.sides) do
        TriggerClientEvent('tr_chains:snatch:sync', src, m.id, m.rope, m.speed)
    end
end

---Why src can't snatch what target wears in a slot right now, or nil when they can.
---@return string? reason locale key under snatch.fail
local function blocked(src, target, slot)
    local where = Config.slots[slot]
    if not cfg.enabled or not where or not where.snatch then return 'disabled' end
    if src == target then return 'self' end
    if not TR.player.isLoaded(target) then return 'nothing' end
    if playing[src] or Player(src).state[Chains.BUSY] then return 'busy' end
    if playing[target] or Player(target).state[Chains.BUSY] then return 'target_busy' end

    if not Chains.worn(target, slot) then return 'nothing' end

    if distance(src, target) > cfg.distance + 1.0 then return 'too_far' end
    if Chains.safeZone(GetEntityCoords(GetPlayerPed(src))) or Chains.safeZone(GetEntityCoords(GetPlayerPed(target))) then
        return 'safe_zone'
    end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 or GetVehiclePedIsIn(GetPlayerPed(target), false) ~= 0 then
        return 'in_vehicle'
    end

    if cfg.blockedJobs and TR.player.hasJob(src, cfg.blockedJobs) then return 'blocked_job' end
    if cfg.protectedJobs and TR.player.hasJob(target, cfg.protectedJobs, true) then return 'protected_job' end

    local now = os.time()
    if (cooldowns[who(src)] or 0) > now then return 'cooldown' end
    if (protected[who(target)] or 0) > now then return 'protected' end

    if cfg.requireWeapon and not hasWeapon(src) then return 'no_weapon' end
    if cfg.minPolice > 0 and policeOnDuty() < cfg.minPolice then return 'police' end
end

TR.callback.register('tr_chains:snatch:start', function(src, target, slot)
    local reason = blocked(src, target, slot)
    if reason then return false, reason end

    -- Hands up and being dead are only known to the owner's game.
    local status = TR.callback.await('tr_chains:status', target)
    if type(status) ~= 'table' then return false, 'try_again' end

    local down = status.dead == true or isDown(target)
    if down and not cfg.allowDead then return false, 'dead' end
    if cfg.requireHandsUp and not status.handsUp and not down then return false, 'hands_up' end

    -- The await yielded: check again that nothing changed meanwhile.
    reason = blocked(src, target, slot)
    if reason then return false, reason end

    local item = Chains.worn(target, slot)

    -- Nobody fights back from the ground: no minigame, the robber just takes it.
    if down then
        local ok, why = transfer(target, src, slot, item)
        cooldowns[who(src)] = os.time() + cfg.cooldown
        protected[who(target)] = os.time() + cfg.protection
        log(src, target, item, ok and 'snatched' or why)

        if not ok then return false, why == 'full' and 'full' or 'nothing' end

        local vars = { item = Chains.label(item), thing = noun(slot) }
        TriggerClientEvent('tr_chains:snatch:grab', src)
        TR.notify.send(src, { description = t('snatch.robber_won', vars), type = 'success' })
        TR.notify.send(target, { description = t('snatch.victim_lost', vars), type = 'error' })
        TriggerEvent('tr_chains:snatched', src, target, item, 'snatched')
        return true
    end

    if not TR.inventory.canCarry(src, item, 1) then return false, 'full' end
    cooldowns[who(src)] = os.time() + cfg.cooldown

    nextId = nextId + 1
    local now = GetGameTimer()
    local countdown, duration = game.countdown * 1000, game.duration * 1000

    local m = {
        id = nextId,
        robber = src,
        victim = target,
        victimKey = who(target),
        slot = slot,
        item = item,
        rope = 0.0, -- -1 owner's side .. 1 robber's side
        speed = 0.0, -- how fast the rope moves, per second
        startsAt = now + countdown,
        endsAt = now + countdown + duration,
        steps = 0,
        sides = {
            [src] = { role = 'robber', dir = 1, phase = phase(), grip = Grip.new(), live = Grip.new(), lag = 0 },
            [target] = { role = 'victim', dir = -1, phase = phase(), grip = Grip.new(), live = Grip.new(), lag = 0 },
        },
    }

    matches[m.id] = m
    playing[src], playing[target] = m.id, m.id
    setBusy(src, true)
    setBusy(target, true)

    local spots = scene(src, target)
    for player, side in pairs(m.sides) do
        TriggerClientEvent('tr_chains:snatch:begin', player, {
            id = m.id,
            role = side.role,
            slot = slot,
            opponent = side.role == 'robber' and target or src,
            phase = side.phase,
            spot = spots[side.role],
            countdown = countdown,
            duration = duration,
        })
    end

    TR.notify.send(target, { description = t('snatch.victim_alert', { thing = noun(slot) }), type = 'warning' })

    local alert = cfg.dispatch
    if alert and math.random() < alert.chance then
        TR.dispatch.alert({
            coords = GetEntityCoords(GetPlayerPed(target)),
            title = t('dispatch.title'),
            message = t('dispatch.message', { thing = noun(slot) }),
            code = alert.code,
            name = 'tr_chains_snatch',
            jobs = alert.jobs,
            source = target,
            blip = alert.blip,
        })
    end

    return true
end, {
    schema = { { type = 'integer', min = 1, max = 65535 }, { type = 'string', enum = Chains.SLOTS } },
    rateLimit = { max = 1, window = 2000 },
})

-- The player started (true) or stopped (false) holding the pull key, `at` ms into the game on their
-- own clock. Stamps can't be in the future, go back before the last one, or be more than MAX_LAG old.
TR.net.on('tr_chains:snatch:grip', function(src, id, holding, at)
    local m = matches[id]
    local side = m and m.sides[src]
    if not side then return end

    local grip = side.grip
    local elapsed = GetGameTimer() - m.startsAt
    local from = math.max(grip.at, elapsed - MAX_LAG)
    at = math.min(math.max(at, from), math.max(from, elapsed))

    -- How far behind this player's presses arrive: their side is played that far back, so the
    -- server has heard of every press by the time it counts it.
    local behind = math.max(0, elapsed - at)
    side.lag = behind > side.lag and behind or side.lag + (behind - side.lag) * 0.2

    Grip.press(grip, at, holding)
end, {
    schema = { 'integer', 'boolean', 'integer' },
    rateLimit = { max = 40, window = 1000 },
})

-- The owner's game saw them go down mid-snatch (only with allowDead: it can only cost them the piece).
TR.net.on('tr_chains:snatch:down', function(src, id)
    local m = matches[id]
    if not cfg.allowDead or not m or m.victim ~= src then return end
    finish(m, 'robber', 'down')
end, {
    schema = { 'integer' },
    rateLimit = { max = 2, window = 1000 },
})

-- The player's game couldn't run the minigame: call the snatch off.
TR.net.on('tr_chains:snatch:abort', function(src, id)
    local m = matches[id]
    if m and m.sides[src] then finish(m, nil, 'client_error') end
end, {
    schema = { 'integer' },
    rateLimit = { max = 2, window = 1000 },
})

---One step of a match: tension, slips, the chain, and how it ends.
local function step(m, now, dt)
    if not connected(m.robber) or not connected(m.victim) then return finish(m, nil, 'left') end
    if now < m.startsAt then return end

    if now >= m.endsAt then
        -- A dead even chain stays with the owner.
        return finish(m, m.rope > 0 and 'robber' or 'victim', 'time')
    end

    m.steps = m.steps + 1
    if m.steps % 5 == 0 then
        -- An owner who goes down can't hold on.
        if cfg.allowDead and isDown(m.victim) then return finish(m, 'robber', 'down') end
        if distance(m.robber, m.victim) > game.breakDistance then return finish(m, 'victim', 'escaped') end
    end

    local elapsed = now - m.startsAt
    local force = 0.0

    -- Each side pulls with the grip they had `lag` ms ago: what they saw on their screen then.
    -- Slipping (or not started yet on their clock) doesn't pull at all.
    for _, side in pairs(m.sides) do
        local at = elapsed - side.lag
        local live = Grip.copy(side.live, side.grip)
        Grip.advance(live, at)

        if at >= 0 and at >= live.slipUntil then
            local effort = Grip.effort(live.tension, Grip.sweetSpot(side.phase, at / 1000))
            force = force + side.dir * effort * (game.strength[side.role] or 1.0)
        end
    end

    m.speed = force * Grip.speed(elapsed / 1000)
    m.rope = TR.utils.clamp(m.rope + m.speed * dt, -1.0, 1.0)

    if m.rope >= 1.0 then return finish(m, 'robber', 'pulled') end
    if m.rope <= -1.0 then return finish(m, 'victim', 'pulled') end

    if m.steps % SYNC == 0 then sync(m) end
end

CreateThread(function()
    local last = GetGameTimer()

    while true do
        Wait(TICK)
        local now = GetGameTimer()
        local dt = math.min(0.25, (now - last) / 1000)
        last = now

        for _, m in pairs(matches) do
            -- An error ends that match (nobody wins) instead of leaving both players stuck in it.
            local ok, err = pcall(step, m, now, dt)
            if not ok then
                TR.log.error('snatch %d failed: %s', m.id, err)
                pcall(finish, m, nil, 'error')
            end
        end
    end
end)

-- Leaving mid-snatch calls it off: the owner's inventory may already be gone.
AddEventHandler('playerDropped', function()
    local src = source
    local m = matches[playing[src]]
    if not m then return end

    finish(m, nil, src == m.victim and 'owner_left' or 'robber_left')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(playing) do setBusy(src, false) end
end)
