-- Draws what the server says this player wears (their Chains.WORN state bag): the chain in its
-- clothing component, the watch and bracelet in their ped prop slots. When a piece comes off, what
-- was there before goes back. Other players see it all through the ped's synced clothing.

local t = TR.locale.t

local wearing = {} ---@type table<string, string> slot -> item on the ped
local previous = {} ---@type table<string, table> slot -> what was there before
local using = false

local function notify(description, kind)
    TR.notify.send({ description = description, type = kind or 'info' })
end

-- Reading and setting a slot, whether it's a clothing component or a ped prop ----------------------

---What the ped has in a slot now. Props: drawable -1 means nothing.
local function read(ped, slot)
    local where = Config.slots[slot]
    if where.component then
        return {
            drawable = GetPedDrawableVariation(ped, where.component),
            texture = GetPedTextureVariation(ped, where.component),
            palette = GetPedPaletteVariation(ped, where.component),
        }
    end
    return { drawable = GetPedPropIndex(ped, where.prop), texture = GetPedPropTextureIndex(ped, where.prop) }
end

local function write(ped, slot, look)
    local where = Config.slots[slot]
    if where.component then
        SetPedComponentVariation(ped, where.component, look.drawable, look.texture, look.palette or 0)
    elseif look.drawable < 0 then
        ClearPedProp(ped, where.prop)
    else
        SetPedPropIndex(ped, where.prop, look.drawable, look.texture, true)
    end
end

local function shows(ped, slot, drawable, texture)
    local now = read(ped, slot)
    return now.drawable == drawable and now.texture == texture
end

---Empties a slot: nothing for props, drawable 0 (none on the MP peds) for components.
local function empty(ped, slot)
    write(ped, slot, { drawable = Config.slots[slot].component and 0 or -1, texture = 0 })
end

---Loads an animation dictionary. False if it doesn't exist or takes too long.
---@param dict string
---@return boolean
function Chains.loadDict(dict)
    if not DoesAnimDictExist(dict) then return false end
    RequestAnimDict(dict)
    return TR.utils.waitFor(function() return HasAnimDictLoaded(dict) end, 3000) == true
end

-- Putting pieces on the ped -------------------------------------------------------------------------

local function restore(slot)
    if previous[slot] then write(PlayerPedId(), slot, previous[slot]) end
    previous[slot], wearing[slot] = nil, nil
end

local function apply(item)
    local ped = PlayerPedId()
    local slot, drawable, texture = Chains.variant(item, GetEntityModel(ped))
    if not slot then
        slot = Chains.slotOf(item)
        return slot and restore(slot)
    end

    previous[slot] = previous[slot] or read(ped, slot)
    write(ped, slot, { drawable = drawable, texture = texture })
    wearing[slot] = item
end

local function sync(pieces)
    pieces = type(pieces) == 'table' and pieces or {}
    for _, slot in ipairs(Chains.SLOTS) do
        local item = pieces[slot]
        if item ~= wearing[slot] then
            if item then apply(item) else restore(slot) end
        end
    end
end

AddStateBagChangeHandler(Chains.WORN, ('player:%d'):format(GetPlayerServerId(PlayerId())), function(_, _, value)
    sync(value)
end)

sync(LocalPlayer.state[Chains.WORN])

TR.cache.on('ped', function()
    previous = {}
    for _, item in pairs(wearing) do apply(item) end
end)

-- Every configured look, to spot one on a player who isn't wearing it through an item.
local looks = {}
for item in pairs(Chains.all()) do
    for _, model in ipairs({ `mp_m_freemode_01`, `mp_f_freemode_01` }) do
        local slot, drawable, texture = Chains.variant(item, model)
        if slot then looks[('%s:%d:%d:%d'):format(slot, model & 0xFFFFFFFF, drawable, texture)] = true end
    end
end

-- Clothing scripts, outfits and skin reloads overwrite the pieces: put them back on top of whatever
-- they set (that becomes what's restored later). A piece saved into an outfit without its item comes off.
if Config.keepOn then
    CreateThread(function()
        while true do
            Wait(Config.keepOn)

            if not using and not IsNuiFocused() then
                local ped = PlayerPedId()
                local model = GetEntityModel(ped)

                for _, slot in ipairs(Chains.SLOTS) do
                    local item = wearing[slot]
                    if item then
                        local _, drawable, texture = Chains.variant(item, model)
                        if drawable and not shows(ped, slot, drawable, texture) then
                            previous[slot] = read(ped, slot)
                            write(ped, slot, { drawable = drawable, texture = texture })
                        end
                    elseif Config.stripUnowned then
                        local now = read(ped, slot)
                        if looks[('%s:%d:%d:%d'):format(slot, model & 0xFFFFFFFF, now.drawable, now.texture)] then empty(ped, slot) end
                    end
                end
            end
        end
    end)
end

---------------------------------------------------------------------------------------------------
-- Putting pieces on and taking them off
---------------------------------------------------------------------------------------------------

---Plays the slot's animation, then asks the server to put the piece on (or take it off).
---@param item string
---@param on boolean
local function use(item, on)
    if using then return end
    if LocalPlayer.state[Chains.BUSY] then return notify(t('error.busy'), 'error') end

    using = true
    local ped = PlayerPedId()
    local anim = Config.slots[Chains.slotOf(item)].animation

    if anim and not IsPedRagdoll(ped) and Chains.loadDict(anim.dict) then
        TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, 3.0, anim.duration, 49, 0, false, false, false)
        Wait(anim.duration)
        StopAnimTask(ped, anim.dict, anim.clip, 1.0)
        RemoveAnimDict(anim.dict)
    end

    local ok, reason = TR.callback.await('tr_chains:set', item, on)
    using = false

    local label = Chains.label(item)
    if ok then
        notify(t(on and 'wear.put_on' or 'wear.took_off', { item = label }), 'success')
    else
        -- The server answers with a locale key; a failed call with 'timeout' or the like.
        local key = type(reason) == 'string' and reason:find('^error%.') and reason or 'error.try_again'
        notify(t(key, { item = label }), 'error')
    end
end

RegisterNetEvent('tr_chains:use', function(item, on)
    if Chains.slotOf(item) then use(item, on == true) end
end)

-- Stopping the resource takes everything off, so nothing stays on without anything tracking it.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for _, slot in ipairs(Chains.SLOTS) do restore(slot) end
end)
