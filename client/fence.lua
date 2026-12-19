-- The fence (Config.fence): spawns him when the player is near where the server put him, with a
-- "Sell stolen jewelry" target option. The server checks and pays (server/fence.lua).

local cfg = Config.fence
if not cfg or not cfg.enabled then return end

local t = TR.locale.t

local KEY = 'tr_chains:fence'
local SPAWN = 60.0 -- metres: closer than this and he's there
local DESPAWN = 80.0 -- metres: further than this and he's gone
local HANDOFF = { dict = 'mp_common', clip = 'givetake1_a', duration = 1500 }

local peds = {} ---@type table<integer, integer> location index -> ped
local blips = {} ---@type integer[]
local selling = false

local function notify(description, kind)
    TR.notify.send({ description = description, type = kind or 'info' })
end

local function spots()
    local value = GlobalState[KEY]
    return type(value) == 'table' and value or {}
end

local function sell()
    if selling then return end
    selling = true

    local ped = PlayerPedId()
    if Chains.loadDict(HANDOFF.dict) then
        TaskPlayAnim(ped, HANDOFF.dict, HANDOFF.clip, 4.0, -4.0, HANDOFF.duration, 49, 0, false, false, false)
        Wait(HANDOFF.duration)
        StopAnimTask(ped, HANDOFF.dict, HANDOFF.clip, 1.0)
        RemoveAnimDict(HANDOFF.dict)
    end

    local ok, data = TR.callback.await('tr_chains:fence:sell')
    selling = false

    if ok then
        return notify(t('fence.sold', { count = data.count, total = TR.utils.formatMoney(data.total) }), 'success')
    end

    -- The server answers with a locale key; a failed call with 'timeout' or the like.
    local key = type(data) == 'string' and (data:find('^fence%.') or data:find('^error%.')) and data or 'error.try_again'
    notify(t(key), 'error')
end

local function spawn(i)
    local spot = cfg.locations[i]
    local model = joaat(cfg.model)
    if not IsModelInCdimage(model) then return TR.log.error('tr_chains: fence model %s does not exist', cfg.model) end

    RequestModel(model)
    if not TR.utils.waitFor(function() return HasModelLoaded(model) end, 5000) then return end
    if peds[i] then return SetModelAsNoLongerNeeded(model) end -- spawned while this one loaded

    local ped = CreatePed(4, model, spot.x, spot.y, spot.z - 1.0, spot.w, false, true)
    SetModelAsNoLongerNeeded(model)
    if ped == 0 then return end

    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    SetPedDiesWhenInjured(ped, false)
    SetEntityAsMissionEntity(ped, true, true)
    FreezeEntityPosition(ped, true)
    if cfg.scenario and cfg.scenario ~= '' then TaskStartScenarioInPlace(ped, cfg.scenario, 0, true) end

    TR.target.addLocalEntity(ped, {
        {
            name = 'tr_chains:fence',
            label = t('fence.target'),
            icon = 'fa-solid fa-gem',
            distance = 2.5,
            canInteract = function() return not selling and not LocalPlayer.state[Chains.BUSY] end,
            onSelect = function() CreateThread(sell) end,
        },
    })

    peds[i] = ped
end

local function despawn(i)
    local ped = peds[i]
    peds[i] = nil
    if ped and DoesEntityExist(ped) then DeleteEntity(ped) end
end

local function placeBlips()
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    blips = {}
    if not cfg.blip then return end

    for _, i in ipairs(spots()) do
        local spot = cfg.locations[i]
        local blip = AddBlipForCoord(spot.x, spot.y, spot.z)
        SetBlipSprite(blip, cfg.blip.sprite or 500)
        SetBlipColour(blip, cfg.blip.color or 1)
        SetBlipScale(blip, cfg.blip.scale or 0.8)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(cfg.blip.label or t('fence.blip'))
        EndTextCommandSetBlipName(blip)
        blips[#blips + 1] = blip
    end
end

placeBlips()
AddStateBagChangeHandler(KEY, 'global', function()
    -- The handler runs before GlobalState has the new value.
    SetTimeout(0, placeBlips)
end)

-- Spawn and despawn by distance.
CreateThread(function()
    while true do
        local at = GetEntityCoords(PlayerPedId())
        local active = {}

        for _, i in ipairs(spots()) do
            local spot = cfg.locations[i]
            if spot then
                active[i] = true
                local away = #(at - vector3(spot.x, spot.y, spot.z))
                if away < SPAWN and not peds[i] then
                    spawn(i)
                elseif away > DESPAWN and peds[i] then
                    despawn(i)
                end
            end
        end

        for i in pairs(peds) do
            if not active[i] then despawn(i) end
        end

        Wait(1000)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for i in pairs(peds) do despawn(i) end
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
end)
