-- Snatching: the "Snatch chain / watch / bracelet" target options and Grip, the minigame. The server
-- moves the piece; this side holds the player in place, plays this player's grip (shared/grip.lua)
-- and reports holding the key, stamped with when. The server plays the same presses at the same
-- stamps, so it gets the same grip and the same slips without ever having to correct this side: ping
-- only delays the chain, never the player's own meter. The page (web/) draws the game at full frame
-- rate: it runs the same tension and sweet spot itself and smooths the chain between server updates,
-- so this side only messages it on changes.

local t = TR.locale.t
local cfg = Config.snatch
local game = cfg.game

-- Both missing means the server still runs an older fxmanifest of this resource.
if not Grip or not GetResourceMetadata(GetCurrentResourceName(), 'ui_page', 0) then
    return TR.log.error('tr_chains: shared/grip.lua or the minigame page is not loaded, snatching is off. The server needs "refresh" then "ensure tr_chains".')
end

-- Controls left on while playing: looking around, chat, push to talk, pause.
local ALLOWED = { 1, 2, 199, 200, 245, 249 }
local ANIM_CHECK = 500 -- ms between checks that the struggle animation is still playing

local active ---@type table? the match being played

local function notify(description, kind)
    TR.notify.send({ description = description, type = kind or 'info' })
end

local function serverIdOf(ped)
    local player = NetworkGetPlayerIndexFromPed(ped)
    return player ~= -1 and GetPlayerServerId(player) or nil
end

---Dead or in last stand (Config.snatch.downStates / downAnims).
local function isDown(ped, serverId)
    if IsEntityDead(ped) or IsPedDeadOrDying(ped, true) then return true end

    local state = Player(serverId).state
    for _, key in ipairs(cfg.downStates or {}) do
        if state[key] then return true end
    end

    for _, anim in ipairs(cfg.downAnims or {}) do
        if IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then return true end
    end
    return false
end

local function handsUp(ped, serverId)
    local state = Player(serverId).state
    for _, key in ipairs(cfg.handsUpStates or {}) do
        if state[key] then return true end
    end

    for _, anim in ipairs(cfg.handsUpAnims or {}) do
        if IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then return true end
    end
    return false
end

local function hasWeapon()
    local weapon = TR.cache.weapon
    if not weapon then return false end
    if not cfg.weapons then return true end

    for _, name in ipairs(cfg.weapons) do
        if joaat(name) & 0xFFFFFFFF == weapon & 0xFFFFFFFF then return true end
    end
    return false
end

-- The server asks the owner's game, which knows best whether they have their hands up or are down.
TR.callback.register('tr_chains:status', function()
    local ped = PlayerPedId()
    return {
        handsUp = handsUp(ped, GetPlayerServerId(PlayerId())),
        dead = isDown(ped, GetPlayerServerId(PlayerId())),
    }
end)

---------------------------------------------------------------------------------------------------
-- Target option
---------------------------------------------------------------------------------------------------

---@param slot string
local function snatchOption(slot)
    return {
        name = ('tr_chains:snatch:%s'):format(slot),
        label = t(('target.%s'):format(slot)),
        icon = 'fa-solid fa-hand-fist',
        distance = cfg.distance,
        canInteract = function(entity)
            if not cfg.enabled or not Config.slots[slot].snatch then return false end
            if active or LocalPlayer.state[Chains.BUSY] or TR.cache.vehicle then return false end

            local serverId = serverIdOf(entity)
            if not serverId then return false end
            if Chains.safeZone(GetEntityCoords(entity)) or Chains.safeZone(GetEntityCoords(PlayerPedId())) then return false end

            local state = Player(serverId).state
            local pieces = state[Chains.WORN]
            return type(pieces) == 'table' and pieces[slot] ~= nil and not state[Chains.BUSY]
        end,
        onSelect = function(data)
            local serverId = serverIdOf(data.entity)
            if not serverId then return end

            -- Quick answers for what this game can see; the server checks everything again.
            if cfg.requireWeapon and not hasWeapon() then return notify(t('snatch.fail.no_weapon'), 'error') end
            if cfg.requireHandsUp and not handsUp(data.entity, serverId) and not isDown(data.entity, serverId) then
                return notify(t('snatch.fail.hands_up'), 'error')
            end

            CreateThread(function()
                local ok, reason = TR.callback.await('tr_chains:snatch:start', serverId, slot)
                if not ok then
                    notify(t(('snatch.fail.%s'):format(reason or 'try_again'), { thing = t(('slot.%s'):format(slot)) }), 'error')
                end
            end)
        end,
    }
end

-- Every kind gets its option; canInteract hides the ones switched off in Config.slots.
local options = {}
for _, slot in ipairs(Chains.SLOTS) do options[#options + 1] = snatchOption(slot) end
TR.target.addGlobalPlayer(options)

---------------------------------------------------------------------------------------------------
-- Grip
---------------------------------------------------------------------------------------------------

local function page(action, data)
    SendNUIMessage({ action = action, data = data })
end

local function sound(name, set)
    PlaySoundFrontend(-1, name, set, true)
end

---The first animation of the list that exists in the game, loaded.
local function pickAnim(list)
    for _, anim in ipairs(list or {}) do
        if Chains.loadDict(anim.dict) and GetAnimDuration(anim.dict, anim.clip) > 0 then return anim end
    end
end

local function playAnim(ped, anim)
    TaskPlayAnim(ped, anim.dict, anim.clip, 4.0, -4.0, -1, 1, 0, false, false, false)
end

---Puts the ped on its spot facing the other player and holds it there, so neither the animation nor
---the other player can move it.
local function hold(ped, spot)
    ClearPedTasksImmediately(ped)
    if game.holster then SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true) end

    local z = GetEntityCoords(ped).z
    SetEntityCoordsNoOffset(ped, spot.x, spot.y, z, false, false, false)
    SetEntityHeading(ped, spot.heading)
    FreezeEntityPosition(ped, true)
    SetPedCanRagdoll(ped, false)
end

local function release(ped, anim)
    FreezeEntityPosition(ped, false)
    SetPedCanRagdoll(ped, true)
    if anim then
        StopAnimTask(ped, anim.dict, anim.clip, 2.0)
        RemoveAnimDict(anim.dict)
    end
end

local function texts(role, slot)
    local thing = { thing = t(('slot.%s'):format(slot)) }
    return {
        title = t(role == 'robber' and 'game.robber' or 'game.victim', thing),
        ready = t('game.ready'),
        hold = t('game.hold'),
        go = t('game.go'),
        you = t('game.you'),
        them = t(role == 'robber' and 'game.owner' or 'game.thief'),
        grip = t('game.grip'),
        won = t('game.won'),
        lost = t('game.lost'),
        states = {
            pull = t('game.state.pull'),
            loose = t('game.state.loose'),
            tight = t('game.state.tight'),
            slip = t('game.state.slip'),
        },
    }
end

-- Runs every frame while playing, so it does as little as it can: no new tables, and the page and
-- server only hear about holding the key when it changes. `g.grip` is the grip as of the last press
-- or release (the server keeps the very same one); `live` is it played on to this frame.
local function play(g, ped, anim)
    local control = game.key.control
    local grip, live = g.grip, Grip.new()
    local count, nextCheck, slipShown = nil, 0, nil
    local myId = GetPlayerServerId(PlayerId())

    while active == g do
        DisableAllControlActions(0)
        for i = 1, #ALLOWED do EnableControlAction(0, ALLOWED[i], true) end

        local now = GetGameTimer()

        if now < g.startsAt then
            local left = (g.startsAt - now + 999) // 1000
            if left ~= count then
                count = left
                sound('3_2_1', 'HUD_MINI_GAME_SOUNDSET')
            end
        else
            if count ~= 0 then
                count = 0
                sound('GO', 'HUD_MINI_GAME_SOUNDSET')
            end

            local at = now - g.startsAt
            Grip.copy(live, grip)
            if Grip.advance(live, at) and slipShown ~= live.slipUntil then
                slipShown = live.slipUntil
                page('slip', { ms = live.slipUntil - at })
                sound('Pin_Bad', 'DLC_HEIST_BIOLAB_PREP_HACKING_SOUNDS')
            end

            -- A slip lets go by itself; holding on through it counts as a new press once it's over.
            local pressed = IsDisabledControlPressed(0, control)
            if pressed ~= live.holding and (not pressed or at >= live.slipUntil) then
                Grip.press(grip, at, pressed)
                TriggerServerEvent('tr_chains:snatch:grip', g.id, pressed, at)
                page('hold', { on = pressed, tension = grip.tension })
            end
        end

        if now >= nextCheck then
            nextCheck = now + ANIM_CHECK

            -- Going down mid-snatch: someone who's down can't hold on, the server hands it over.
            if g.role == 'victim' and cfg.allowDead and not g.down and isDown(ped, myId) then
                g.down = true
                TriggerServerEvent('tr_chains:snatch:down', g.id)
            end

            if anim and not g.down and not IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then playAnim(ped, anim) end
        end

        Wait(0)
    end
end

local function run(g)
    local ped = PlayerPedId()
    hold(ped, g.spot)

    local anim = pickAnim(game.anims[g.role])
    if anim then playAnim(ped, anim) end

    -- Everything the page needs to play the game along: the rules and when pulling starts.
    page('open', {
        role = g.role,
        key = game.key.label,
        text = texts(g.role, g.slot),
        phase = g.phase,
        startsIn = g.startsAt - GetGameTimer(),
        duration = game.duration * 1000,
        rise = game.tension.rise,
        fall = game.tension.fall,
        sweetSpot = game.sweetSpot,
    })

    -- Whatever goes wrong, the player is let go and the server calls the snatch off.
    local ok, err = pcall(play, g, ped, anim)
    if not ok then
        TR.log.error('snatch minigame failed: %s', err)
        if active == g then active = nil end
        TriggerServerEvent('tr_chains:snatch:abort', g.id)
        page('close')
    end

    release(ped, anim)
end

RegisterNetEvent('tr_chains:snatch:begin', function(data)
    if active then return end

    local now = GetGameTimer()
    local g = {
        id = data.id,
        role = data.role,
        slot = data.slot,
        opponent = data.opponent,
        phase = data.phase,
        spot = data.spot,
        grip = Grip.new(),
        startsAt = now + data.countdown,
        endsAt = now + data.countdown + data.duration,
    }

    active = g
    CreateThread(function() run(g) end)
end)

RegisterNetEvent('tr_chains:snatch:sync', function(id, rope, speed)
    local g = active
    if not g or g.id ~= id then return end

    -- About 10 a second: the page carries the chain on at `speed` and smooths it between them.
    local mine = g.role == 'robber' and 1 or -1
    page('sync', { rope = rope * mine, speed = (speed or 0) * mine })
end)

RegisterNetEvent('tr_chains:snatch:ended', function(id, won, calledOff)
    if not active or active.id ~= id then return end
    active = nil

    if calledOff then return page('close') end

    page('result', { won = won })
    if won then
        sound('CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET')
    else
        sound('LOSER', 'HUD_AWARDS')
    end

    SetTimeout(2500, function()
        if not active then page('close') end
    end)
end)

-- Taking a chain from someone who's down.
RegisterNetEvent('tr_chains:snatch:grab', function()
    local ped = PlayerPedId()
    if Chains.loadDict('pickup_object') then
        TaskPlayAnim(ped, 'pickup_object', 'pickup_low', 4.0, -4.0, 1200, 0, 0, false, false, false)
    end
end)

-- Stopping mid-game mustn't leave the player stuck in place.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() or not active then return end
    active = nil

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetPedCanRagdoll(ped, true)
    ClearPedTasks(ped)
end)
