-- Grip's rules, shared so the server (which moves the chain) and the client (which plays the
-- player's own grip and shows it) agree exactly.
-- A side's tension runs from 0 to 1: it rises while they hold the key and falls when they let go.
-- The sweet spot wanders along the meter by itself, the same way on both ends, from `phase`.

Grip = {}

local cfg = Config.snatch.game

---Where the sweet spot is `elapsed` seconds into the game.
---@param phase number[] two random phases dealt by the server, one set per side
---@param elapsed number seconds since pulling started
---@return number from
---@return number to
function Grip.sweetSpot(phase, elapsed)
    local spot = cfg.sweetSpot
    local s = elapsed * spot.speed
    local center = 0.5 + 0.22 * math.sin(s * 0.9 + phase[1]) + 0.1 * math.sin(s * 2.3 + phase[2])
    local progress = math.min(1, math.max(0, elapsed / cfg.duration))
    local half = (spot.start + (spot.finish - spot.start) * progress) / 2

    return center - half, center + half
end

---How well a side pulls with this tension: 1 inside the sweet spot.
---@return number effort 0..1
---@return 'pull' | 'loose' | 'tight'
function Grip.effort(tension, from, to)
    if tension < from then return cfg.tooLoose * tension / from, 'loose' end
    if tension > to then return cfg.tooTight, 'tight' end
    return 1.0, 'pull'
end

-- A side's grip. Times are ms since pulling started, on the player's own game clock: the player's
-- game stamps every press and release with it, so the server plays the exact same presses at the
-- exact same times, whatever their ping.
---@class GripSide
---@field tension number 0..1
---@field holding boolean
---@field at number ms the tension is at
---@field slipUntil number ms the grip is back

---@return GripSide
function Grip.new()
    return { tension = 0.0, holding = false, at = 0, slipUntil = 0 }
end

---Copies a side's grip into another table (no new tables, it runs every frame).
---@return GripSide into
function Grip.copy(into, from)
    into.tension, into.holding, into.at, into.slipUntil = from.tension, from.holding, from.at, from.slipUntil
    return into
end

---Moves a side's tension on to `to` ms. Maxing it out slips: no grip for `tension.slip` ms, and the
---key has to be pressed again after. Exact whatever the step, so both ends agree to the millisecond.
---@param side GripSide
---@param to number ms
---@return boolean slipped
function Grip.advance(side, to)
    local from = side.at
    if to <= from then return false end
    side.at = to

    -- Slipping: no tension, and holding is off (Grip.press keeps it off until the slip is over).
    if to <= side.slipUntil then
        side.tension = 0.0
        return false
    end
    if from < side.slipUntil then from = side.slipUntil end

    local t = cfg.tension
    local dt = (to - from) / 1000

    if not side.holding then
        side.tension = math.max(0.0, side.tension - t.fall * dt)
        return false
    end

    local left = (1.0 - side.tension) / t.rise -- seconds until it maxes out
    if left > dt then
        side.tension = side.tension + t.rise * dt
        return false
    end

    side.tension, side.holding = 0.0, false
    side.slipUntil = from + left * 1000 + t.slip
    return true
end

---The side pressed (true) or let go of (false) the key at `at` ms. Pressing while slipping doesn't
---count. Returns whether it counted.
---@param side GripSide
---@param at number ms
---@param holding boolean
---@return boolean
function Grip.press(side, at, holding)
    Grip.advance(side, at)
    if holding and side.at < side.slipUntil then return false end
    side.holding = holding
    return true
end

---How fast the chain moves `elapsed` seconds in, per unit of effort difference.
function Grip.speed(elapsed)
    return cfg.pull * (1 + cfg.lateBoost * math.min(1, elapsed / cfg.duration))
end
