--[[
    Runs tr_chains' shared and server files outside the game, in plain Lua 5.4, against small fake
    versions of the FiveM natives and tr_core.

        lua tests/server.lua [path to tr_chains]

    The resource is looked for at the argument, or one folder up from this file.
]]

local HERE = arg[0]:gsub('\\', '/'):match('^(.*)/[^/]*$') or '.'
local ROOT = arg[1] or (HERE .. '/..')
local pass, fail = 0, 0
local function check(name, cond) if cond then pass = pass + 1 else fail = fail + 1; print('FAIL ' .. name) end end

local function hash(s) local h = 0; for i = 1, #s do h = (h * 31 + s:byte(i)) & 0xFFFFFFFF end; return h end
joaat = function(s) return hash(s:upper()) end

local function load_file(path)
  local f = assert(io.open(ROOT .. '/' .. path, 'rb')); local src = f:read('a'); f:close()
  src = src:gsub('`([^`]*)`', function(n) return ('joaat(%q)'):format(n) end)
  local fn = assert(load(src, '@' .. path)); fn()
end

json = dofile(HERE .. '/json.lua')

IsDuplicityVersion = function() return true end
local files = {}
LoadResourceFile = function(_, path) return files[path] end
SaveResourceFile = function(_, path, data) files[path] = data; return true end
GlobalState = {}
local stateHandlers = {}
AddStateBagChangeHandler = function() end

local exported = {}
exports = setmetatable({}, { __call = function(_, name, fn) exported[name] = fn end })

local timer = 0
GetGameTimer = function() return timer end
local ostime = 1000
os.time = function() return ostime end

local vmt = {}
vmt.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, vmt) end
vmt.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
vector3 = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, vmt) end
vec3 = vector3
vec4 = function(x, y, z, w) local v = vector3(x, y, z); v.w = w; return v end

local players = {}
local function addPlayer(src, opts)
  players[src] = { name = 'P' .. src, coords = vector3(0, 0, 0), model = joaat('mp_m_freemode_01'), weapon = joaat('WEAPON_UNARMED'),
    vehicle = 0, inv = {}, state = {}, job = opts and opts.job, identifier = 'char' .. src, dead = false, handsUp = false }
end
GetPlayerName = function(src) return players[src] and players[src].name or nil end
GetPlayerPed = function(src) return players[src] and src * 100 or 0 end
local function byPed(ped) return players[ped // 100] end
GetEntityCoords = function(ped) return byPed(ped).coords end
GetEntityModel = function(ped) return byPed(ped).model end
GetVehiclePedIsIn = function(ped) return byPed(ped).vehicle end
GetSelectedPedWeapon = function(ped) return byPed(ped).weapon end
GetCurrentResourceName = function() return 'tr_chains' end

Player = function(src)
  local p = players[src]
  local state = setmetatable({}, {
    __index = function(_, k)
      if k == 'set' then return function(_, key, value) p.state[key] = value end end
      return p and p.state[k]
    end })
  return { state = state }
end

local kvp = {}
SetResourceKvp = function(k, v) kvp[k] = v end
GetResourceKvpString = function(k) return kvp[k] end
DeleteResourceKvp = function(k) kvp[k] = nil end

local clientEvents = {}
TriggerClientEvent = function(name, src, ...) clientEvents[#clientEvents + 1] = { name = name, src = src, args = table.pack(...) } end
local localHandlers = {}
AddEventHandler = function(name, fn) localHandlers[name] = localHandlers[name] or {}; table.insert(localHandlers[name], fn) end
local fired = {}
TriggerEvent = function(name, ...) fired[#fired + 1] = { name = name, args = table.pack(...) } end
local threads = {}
CreateThread = function(fn) threads[#threads + 1] = fn end
SetTimeout = function() end
Wait = function() end

local notifies, uses, callbacks, nets = {}, {}, {}, {}
local systems = { framework = 'esx' }
local function invCount(src, item) return players[src] and players[src].inv[item] and #players[src].inv[item] or 0 end
TR = {
  locale = { t = function(k) return k end },
  log = { info = function() end, warn = function() end, error = function(...) print('ERROR', ...) end, debug = function() end, discord = function() end },
  notify = { send = function(src, data) notifies[#notifies + 1] = { src = src, text = data.description } end },
  system = function(kind) return kind == 'framework' and systems.framework or 'qb_inventory' end,
  utils = { clamp = function(v, a, b) return v < a and a or v > b and b or v end },
  dispatch = { alert = function(a) fired[#fired + 1] = { name = 'dispatch', args = { a } } end },
  inventory = {
    getItem = function(name) return { label = name:upper() } end,
    hasItem = function(src, item, count) return invCount(src, item) >= (count or 1) end,
    getSlots = function(src, item)
      local out = {}
      for i, md in ipairs(players[src].inv[item] or {}) do out[#out + 1] = { slot = i, count = 1, metadata = md } end
      return out
    end,
    canCarry = function(src) return not players[src].full end,
    removeItem = function(src, item, count, md, slot)
      local list = players[src].inv[item]; if not list or #list < count then return false end
      table.remove(list, slot or 1); return true
    end,
    addItem = function(src, item, count, md)
      if players[src].full then return false end
      players[src].inv[item] = players[src].inv[item] or {}; table.insert(players[src].inv[item], md or {}); return true
    end,
    onUse = function(item, fn) uses[item] = fn end,
  },
  player = {
    isLoaded = function(src) return players[src] ~= nil end,
    getIdentifier = function(src) return players[src] and players[src].identifier end,
    getName = function(src) return players[src] and ('Char %d'):format(src) end,
    addMoney = function(src, account, amount)
      local p = players[src]; p.money = p.money or {}; p.money[account] = (p.money[account] or 0) + amount; return true
    end,
    hasJob = function(src, filter)
      local j = players[src].job; if not j then return false end
      for _, n in ipairs(type(filter) == 'table' and filter or { filter }) do if n == j then return true end end
      return false
    end,
    getPlayers = function() local out = {}; for s in pairs(players) do out[#out + 1] = s end; return out end,
    onLoaded = function(fn) AddEventHandler('tr:playerLoaded', fn) end,
    onUnloaded = function(fn) AddEventHandler('tr:playerUnloaded', fn) end,
  },
  callback = {
    register = function(name, fn) callbacks[name] = fn end,
    setTimeout = function() end,
    await = function(_, src) local p = players[src]; return { handsUp = p.handsUp, dead = p.dead } end,
  },
  net = { on = function(name, fn) nets[name] = fn end },
}

load_file('config.lua')
Config.snatch.dispatch = false
-- The tests' own pieces, whatever config.lua has.
Config.chains = {
  gold_chain = { chain = 16, texture = 0 }, silver_chain = { chain = 16, texture = 2 },
  cuban_link = { male = { chain = 139, texture = 0 }, female = { chain = 11, texture = 0 } },
  diamond_chain = { male = { chain = 151, texture = 0 }, female = { chain = 109, texture = 0 } },
}
Config.watches = {
  gold_watch = { male = { watch = 1, texture = 0 }, female = { watch = 2, texture = 0 } },
  silver_watch = { male = { watch = 1, texture = 1 }, female = { watch = 2, texture = 1 } },
}
Config.bracelets = {
  gold_bracelet = { male = { bracelet = 0, texture = 0 }, female = { bracelet = 0, texture = 0 } },
  silver_bracelet = { male = { bracelet = 0, texture = 1 }, female = { bracelet = 0, texture = 1 } },
}
load_file('shared/chains.lua')
load_file('shared/grip.lua')
load_file('server/config.lua')
load_file('server/discord.lua')
load_file('server/chains.lua')
local pollThread = threads[1]
load_file('server/snatch.lua')
local tickThread = threads[#threads]
load_file('server/fence.lua')

-- Runs one round of an infinite `while true do Wait(x) ... end` loop.
local function oneRound(thread)
  local waits = 0
  local saved = Wait
  Wait = function(ms) waits = waits + 1; if waits > 1 then error('stop', 0) end; timer = timer + (ms or 0) end
  pcall(thread)
  Wait = saved
end

local function lastEvent(name, src)
  for i = #clientEvents, 1, -1 do local e = clientEvents[i]; if e.name == name and (not src or e.src == src) then return e end end
end
local function call(name, src, ...) return callbacks[name](src, ...) end
local function wears(src, slot) local w = players[src].state.tr_chains; return type(w) == 'table' and w[slot or 'chain'] or nil end

-- 1. Wearing ---------------------------------------------------------------
addPlayer(1); addPlayer(2); addPlayer(3, { job = 'police' })
players[1].inv.gold_chain = { { serial = 'A1' } }

uses.gold_chain(1)
local e = lastEvent('tr_chains:use', 1)
check('use asks client to put on', e and e.args[1] == 'gold_chain' and e.args[2] == true)
check('wear ok', call('tr_chains:set', 1, 'gold_chain', true) == true and wears(1) == 'gold_chain')
check('remembered', kvp['worn:char1'] == '{"chain":"gold_chain"}')
uses.gold_chain(1)
check('use again asks to take off', lastEvent('tr_chains:use', 1).args[2] == false)
check('item kept while worn', #players[1].inv.gold_chain == 1)
call('tr_chains:set', 1, 'gold_chain', false)
check('took off', players[1].state.tr_chains == nil and kvp['worn:char1'] == nil)

local ok2, why = call('tr_chains:set', 2, 'gold_chain', true)
check('cant wear without item', ok2 == false and why == 'error.no_item')
local ok3, why3 = call('tr_chains:set', 1, 'weed', true)
check('not a chain', ok3 == false and why3 == 'error.not_wearable')
players[2].inv.cuban_link = { {} }; players[2].model = joaat('mp_f_freemode_01')
check('female variant wear ok', call('tr_chains:set', 2, 'cuban_link', true) == true)
local _, d1 = Chains.variant('cuban_link', joaat('mp_f_freemode_01'))
local _, d2 = Chains.variant('cuban_link', joaat('mp_m_freemode_01'))
check('female/male numbers follow config', d1 == Config.chains.cuban_link.female.chain and d2 == Config.chains.cuban_link.male.chain)
players[2].inv.cuban_link = nil; Chains.remove(2, 'chain')


-- 2. Losing the item -------------------------------------------------------
call('tr_chains:set', 1, 'gold_chain', true)
players[1].inv.gold_chain = {}
oneRound(pollThread)
check('lost item -> chain off', players[1].state.tr_chains == nil)
check('lost item notifies', notifies[#notifies] and notifies[#notifies].text == 'wear.lost')

-- remembered chain comes back on load
players[1].inv.gold_chain = { { serial = 'A1' } }
call('tr_chains:set', 1, 'gold_chain', true)
for _, fn in ipairs(localHandlers['tr:playerUnloaded']) do fn(1) end
check('unload clears state, keeps kvp', players[1].state.tr_chains == nil and kvp['worn:char1'] == '{"chain":"gold_chain"}')
for _, fn in ipairs(localHandlers['tr:playerLoaded']) do fn(1) end
check('load puts it back', wears(1) == 'gold_chain')

-- 3. Snatch: requirements ---------------------------------------------------
local s, r = call('tr_chains:snatch:start', 3, 1, 'chain')
check('police blocked', s == false and r == 'blocked_job')
players[2].coords = vector3(10, 0, 0)
s, r = call('tr_chains:snatch:start', 2, 1, 'chain')
check('too far', s == false and r == 'too_far')
players[2].coords = vector3(1, 0, 0)
Config.snatch.requireWeapon = true
s, r = call('tr_chains:snatch:start', 2, 1, 'chain')
check('needs weapon', s == false and r == 'no_weapon')
players[2].weapon = joaat('WEAPON_PISTOL')
Config.snatch.requireHandsUp = true
s, r = call('tr_chains:snatch:start', 2, 1, 'chain')
check('needs hands up', s == false and r == 'hands_up')
players[1].handsUp = true
s = call('tr_chains:snatch:start', 2, 1, 'chain')
check('starts', s == true)
check('both busy', players[1].state.tr_chains_busy == true and players[2].state.tr_chains_busy == true)
local begin = lastEvent('tr_chains:snatch:begin', 2)
local beginV = lastEvent('tr_chains:snatch:begin', 1)
check('robber begin', begin and begin.args[1].role == 'robber' and begin.args[1].opponent == 1)
check('victim begin', beginV and beginV.args[1].role == 'victim')
check('cant use chain while busy', select(2, call('tr_chains:set', 1, 'gold_chain', false)) == 'error.busy')
s, r = call('tr_chains:snatch:start', 2, 1, 'chain')
check('no second snatch', s == false and r == 'busy')

check('begin has a scene spot', begin.args[1].spot and begin.args[1].spot.heading ~= nil)
local rs, vs = begin.args[1].spot, beginV.args[1].spot
check('spots spacing apart', math.abs(math.sqrt((rs.x - vs.x) ^ 2 + (rs.y - vs.y) ^ 2) - Config.snatch.game.spacing) < 1e-6)
check('facing each other', math.abs(((vs.heading - rs.heading) % 360) - 180) < 1e-6)
-- robber at (1,0) faces the owner at (0,0): west, heading 90
check('heading points at the other player', math.abs(rs.heading - 90) < 1e-6)

-- 4. Playing Grip ----------------------------------------------------------
-- The rules alone: the same presses give the same grip however finely it's stepped.
do
  local a, b = Grip.new(), Grip.new()
  local presses = { { 0, true }, { 430, false }, { 610, true }, { 1900, false }, { 2300, true }, { 2310, false } }
  local i, slipsA = 1, 0
  for ms = 0, 3000 do
    while presses[i] and presses[i][1] == ms do Grip.press(a, ms, presses[i][2]); i = i + 1 end
    if Grip.advance(a, ms) then slipsA = slipsA + 1 end
  end
  for _, p in ipairs(presses) do Grip.press(b, p[1], p[2]) end
  Grip.advance(b, 3000)
  check('grip: stepping makes no difference', math.abs(a.tension - b.tension) < 1e-9 and math.abs(a.slipUntil - b.slipUntil) < 1e-6)
  check('grip: holding too long slips once', slipsA == 1 and a.slipUntil > 0)
  local c = Grip.new()
  Grip.press(c, 0, true); Grip.advance(c, 1000)
  check('grip: no press while slipping', Grip.press(c, c.slipUntil - 1, true) == false and c.holding == false)
  check('grip: press after the slip', Grip.press(c, math.ceil(c.slipUntil), true) == true and c.holding == true)
end

local gripNet = nets['tr_chains:snatch:grip']
-- A player's game: plays its own grip and sends the server each press and release, stamped. `behind`
-- is how far its clock runs behind the server's, `delay` how many ticks its messages take to arrive.
local clients, inbox = {}, {}
local function join(src, id, start, behind, delay)
  clients[src] = { id = id, start = start + (behind or 0), grip = Grip.new(), live = Grip.new(), delay = delay or 0, slips = 0 }
end
local function deliver()
  local keep = {}
  for _, msg in ipairs(inbox) do
    msg.ticks = msg.ticks - 1
    if msg.ticks <= 0 then gripNet(msg.src, msg.id, msg.holding, msg.at) else keep[#keep + 1] = msg end
  end
  inbox = keep
end
local function frame(src, pressed)
  local c = clients[src]
  local at = timer - c.start
  if at < 0 then return end
  Grip.copy(c.live, c.grip)
  if Grip.advance(c.live, at) and c.shown ~= c.live.slipUntil then c.shown = c.live.slipUntil; c.slips = c.slips + 1 end
  if pressed ~= c.live.holding and (not pressed or at >= c.live.slipUntil) then
    Grip.press(c.grip, at, pressed)
    inbox[#inbox + 1] = { src = src, id = c.id, holding = pressed, at = at, ticks = c.delay }
    if c.delay == 0 then deliver() end
  end
end
local function tensionOf(src) return clients[src].live.tension end
-- A perfect player keeps their tension in the middle of the sweet spot; an idle one never holds.
local function play(perfect, idle, maxSteps)
  local steps = 0
  while steps < maxSteps do
    for src, b in pairs(perfect) do
      local at = math.max(0, timer - clients[src].start) / 1000
      local from, to = Grip.sweetSpot(b.args[1].phase, at)
      frame(src, tensionOf(src) < (from + to) / 2)
    end
    for src in pairs(idle) do frame(src, false) end
    deliver()
    oneRound(tickThread)
    steps = steps + 1
    local busy = false
    for src in pairs(perfect) do if players[src].state.tr_chains_busy then busy = true end end
    if not busy then break end
  end
  return steps
end

local id = begin.args[1].id
local startedAt = timer + Config.snatch.game.countdown * 1000
join(2, id, startedAt); join(1, id, startedAt)
gripNet(2, id, true, -500)
oneRound(tickThread)
check('nothing moves during countdown', lastEvent('tr_chains:snatch:sync', 2) == nil)
gripNet(2, id, false, 0)
timer = startedAt
local steps = play({ [2] = begin }, { [1] = beginV }, 2000)
print('perfect vs idle: ' .. (steps * 50 / 1000) .. 's'); check('perfect robber beats idle owner', steps * 50 < 12000 and not players[1].state.tr_chains_busy)
check('robber got chain with metadata', players[2].inv.gold_chain and players[2].inv.gold_chain[1].serial == 'A1')
local loot = players[2].inv.gold_chain[1]
check('snatched chain marked stolen from the owner', loot.stolen == true and loot.stolenFrom == 'Char 1' and loot.description == 'stolen.from')
check('owner lost item', #players[1].inv.gold_chain == 0)
check('chain off owner neck', players[1].state.tr_chains == nil)
check('busy cleared', players[1].state.tr_chains_busy == nil and players[2].state.tr_chains_busy == nil)
check('robber told won', lastEvent('tr_chains:snatch:ended', 2).args[2] == true and lastEvent('tr_chains:snatch:ended', 1).args[2] == false)
local hook; for _, f in ipairs(fired) do if f.name == 'tr_chains:snatched' then hook = f end end
check('snatched event', hook and hook.args[4] == 'snatched')

-- 5. Holding the whole time slips; owner fights off; cooldowns ---------------
call('tr_chains:set', 2, 'gold_chain', true)
addPlayer(4); players[4].coords = vector3(1.5, 0, 0); players[4].weapon = joaat('WEAPON_KNIFE')
players[2].handsUp = true
check('second match starts', call('tr_chains:snatch:start', 4, 2, 'chain') == true)
begin = lastEvent('tr_chains:snatch:begin', 4); beginV = lastEvent('tr_chains:snatch:begin', 2)
startedAt = timer + Config.snatch.game.countdown * 1000
-- a laggy owner: their clock 100 ms behind the server's, their presses 200 ms late
join(4, begin.args[1].id, startedAt); join(2, beginV.args[1].id, startedAt, 100, 4)
timer = startedAt
-- the robber mashes: holds the key the whole time
for _ = 1, 60 do
  frame(4, true)
  oneRound(tickThread)
end
check('holding non stop slips (' .. clients[4].slips .. ')', clients[4].slips >= 1)
steps = play({ [2] = beginV }, { [4] = begin }, 2000); print('laggy owner fights off holding robber: ' .. (steps * 50 / 1000) .. 's after the slips')
check('laggy owner never slipped', clients[2].slips == 0)
check('owner kept chain', #players[2].inv.gold_chain == 1 and wears(2) == 'gold_chain')
check('robber empty', not players[4].inv.gold_chain or #players[4].inv.gold_chain == 0)
check('owner told won', lastEvent('tr_chains:snatch:ended', 2).args[2] == true)
local s, r = call('tr_chains:snatch:start', 4, 2, 'chain')
check('robber cooldown', s == false and r == 'cooldown')
ostime = ostime + 61
s, r = call('tr_chains:snatch:start', 4, 2, 'chain')
check('owner protected', s == false and r == 'protected')

-- Safe zones: no snatching where either player stands in one
local zones = Config.snatch.safeZones
Config.snatch.safeZones = { { label = 'test', coords = vec3(1.5, 0, 0), radius = 2.0 } }
ostime = ostime + 200
s, r = call('tr_chains:snatch:start', 4, 2, 'chain')
check('safe zone blocks snatching', s == false and r == 'safe_zone')
Config.snatch.safeZones = zones

-- 6. Escape by distance, then timeout ---------------------------------------
ostime = ostime + 200
check('third match starts', call('tr_chains:snatch:start', 4, 2, 'chain') == true)
timer = timer + 3000
players[2].coords = vector3(9, 0, 0)
for _ = 1, 6 do oneRound(tickThread) end
check('escape ends match, owner keeps', players[2].state.tr_chains_busy == nil and wears(2) == 'gold_chain')
check('escape tells robber', notifies[#notifies - 1].text == 'snatch.robber_escaped')

players[2].coords = vector3(1, 0, 0)
ostime = ostime + 500
check('timeout match starts', call('tr_chains:snatch:start', 4, 2, 'chain') == true)
begin = lastEvent('tr_chains:snatch:begin', 4)
startedAt = timer + 3000
timer = startedAt
-- the robber pulls a little, then nobody pulls until time runs out
join(4, begin.args[1].id, startedAt)
play({ [4] = begin }, {}, 20)
frame(4, false)
for _ = 1, 30 do oneRound(tickThread) end
timer = timer + 30000
oneRound(tickThread)
check('timeout: leader (robber) wins', players[4].inv.gold_chain and #players[4].inv.gold_chain == 1)

-- 7. Dead owner, allowDead --------------------------------------------------
players[1].inv.gold_chain = { {} }
call('tr_chains:set', 1, 'gold_chain', true)
players[1].coords = vector3(0.5, 0, 0)
players[1].dead = true
ostime = ostime + 500
s, r = call('tr_chains:snatch:start', 4, 1, 'chain')
check('dead blocked', s == false and r == 'dead')
Config.snatch.allowDead = true
s = call('tr_chains:snatch:start', 4, 1, 'chain')
check('dead owner snatched instantly', s == true and #players[4].inv.gold_chain == 2 and players[1].state.tr_chains == nil)
players[1].dead = false

-- 8. Robber full ------------------------------------------------------------
players[1].inv.silver_chain = { {} }
call('tr_chains:set', 1, 'silver_chain', true)
addPlayer(5); players[5].coords = vector3(0.3, 0, 0); players[5].weapon = joaat('WEAPON_PISTOL')
players[5].full = true; ostime = ostime + 500
s, r = call('tr_chains:snatch:start', 5, 1, 'chain')
check('full robber cannot start', s == false and r == 'full')

-- 9. Owner drops mid-match ----------------------------------------------------
players[5].full = false
check('fourth match', call('tr_chains:snatch:start', 5, 1, 'chain') == true)
_G.source = 1
for _, fn in ipairs(localHandlers.playerDropped or {}) do fn() end
check('drop calls it off, item stays', #players[1].inv.silver_chain == 1 and players[5].state.tr_chains_busy == nil)

-- 10. An error mid-match releases both players
ostime = ostime + 1000
players[5].coords = vector3(0.3, 0, 0)
check('error match starts', call('tr_chains:snatch:start', 5, 1, 'chain') == true)
timer = timer + 3000
local realSpeed = Grip.speed
Grip.speed = function() error('boom') end
oneRound(tickThread)
Grip.speed = realSpeed
check('error releases both', players[1].state.tr_chains_busy == nil and players[5].state.tr_chains_busy == nil)
check('error: owner keeps chain', #players[1].inv.silver_chain == 1)
check('error tells clients called off', lastEvent('tr_chains:snatch:ended', 1).args[3] == true)
-- a client whose game broke calls it off too
ostime = ostime + 1000
check('abort match starts', call('tr_chains:snatch:start', 5, 1, 'chain') == true)
nets['tr_chains:snatch:abort'](1, lastEvent('tr_chains:snatch:begin', 1).args[1].id)
check('abort releases both', players[1].state.tr_chains_busy == nil and players[5].state.tr_chains_busy == nil)

-- 10b. Owners who are down, allowDead -------------------------------------------
-- (Config.snatch.allowDead is still true from 7.)
local function snatchAgain() ostime = ostime + 1000; return call('tr_chains:snatch:start', 5, 1, 'chain') end
local function hasSilver(src) return players[src].inv.silver_chain and #players[src].inv.silver_chain or 0 end

players[1].state.inlaststand = true -- an ambulance script's state bag, not dead in GTA
local before5 = hasSilver(5)
check('last stand state: snatched without a minigame', snatchAgain() == true and hasSilver(5) == before5 + 1 and hasSilver(1) == 0)
players[1].state.inlaststand = nil

players[1].inv.silver_chain = { {} }; call('tr_chains:set', 1, 'silver_chain', true)
systems.framework = 'qbx'
local downMeta = { isdead = false, inlaststand = true }
rawset(exports, 'qbx_core', { GetPlayer = function(_, src) return src == 1 and { PlayerData = { metadata = downMeta } } or nil end })
before5 = hasSilver(5)
check('qbx inlaststand: snatched without a minigame', snatchAgain() == true and hasSilver(5) == before5 + 1)

Config.snatch.allowDead = false
players[1].inv.silver_chain = { {} }; call('tr_chains:set', 1, 'silver_chain', true)
check('qbx down, allowDead off: blocked', select(2, snatchAgain()) == 'dead')

-- Going down mid-snatch
downMeta.inlaststand = false
Config.snatch.allowDead = true
check('down mid-match: starts', snatchAgain() == true)
local downId = lastEvent('tr_chains:snatch:begin', 1).args[1].id
nets['tr_chains:snatch:down'](5, downId) -- only the owner can say they're down
check('robber cannot say the owner is down', players[1].state.tr_chains_busy == true)
before5 = hasSilver(5)
nets['tr_chains:snatch:down'](1, downId)
check('owner went down: robber gets it', hasSilver(5) == before5 + 1 and players[1].state.tr_chains_busy == nil
  and lastEvent('tr_chains:snatch:ended', 5).args[2] == true)

players[1].inv.silver_chain = { {} }; call('tr_chains:set', 1, 'silver_chain', true)
check('down mid-match (server sees it): starts', snatchAgain() == true)
downMeta.isdead = true
timer = timer + 3000
for _ = 1, 5 do oneRound(tickThread) end
before5 = hasSilver(5)
check('server sees the owner dead mid-match: robber gets it', players[1].state.tr_chains_busy == nil and hasSilver(1) == 0)
downMeta.isdead = false
systems.framework = 'esx'
rawset(exports, 'qbx_core', nil)
Config.snatch.allowDead = false

-- 11. Watches and bracelets ---------------------------------------------------
addPlayer(6); addPlayer(7)
players[6].inv.diamond_chain = { {} }; players[6].inv.gold_watch = { { serial = 'W1' } }; players[6].inv.gold_bracelet = { {} }
check('wear chain', call('tr_chains:set', 6, 'diamond_chain', true) == true)
uses.gold_watch(6)
check('use watch asks to put on', lastEvent('tr_chains:use', 6).args[1] == 'gold_watch' and lastEvent('tr_chains:use', 6).args[2] == true)
check('wear watch', call('tr_chains:set', 6, 'gold_watch', true) == true)
check('wear bracelet', call('tr_chains:set', 6, 'gold_bracelet', true) == true)
check('all three worn', wears(6, 'chain') == 'diamond_chain' and wears(6, 'watch') == 'gold_watch' and wears(6, 'bracelet') == 'gold_bracelet')
check('kvp has all three', kvp['worn:char6'] == '{"bracelet":"gold_bracelet","chain":"diamond_chain","watch":"gold_watch"}')
uses.gold_watch(6)
check('use watch again asks to take off', lastEvent('tr_chains:use', 6).args[2] == false)
call('tr_chains:set', 6, 'gold_watch', false)
check('watch off, rest stays', wears(6, 'watch') == nil and wears(6, 'chain') == 'diamond_chain' and wears(6, 'bracelet') == 'gold_bracelet')
call('tr_chains:set', 6, 'gold_watch', true)
local slotW, dW = Chains.variant('gold_watch', joaat('mp_f_freemode_01'))
check('watch female number', slotW == 'watch' and dW == Config.watches.gold_watch.female.watch)
check('export getWorn', exported.getWorn(6, 'watch') == 'gold_watch' and exported.getWorn(6).bracelet == 'gold_bracelet')

-- losing one item takes off only that piece
players[6].inv.gold_bracelet = {}
oneRound(pollThread)
check('lost bracelet off, rest stays', wears(6, 'bracelet') == nil and wears(6, 'watch') == 'gold_watch' and wears(6, 'chain') == 'diamond_chain')
players[6].inv.gold_bracelet = { {} }
call('tr_chains:set', 6, 'gold_bracelet', true)

-- a chain remembered by the old version (plain item name) still comes back
players[7].inv.gold_chain = { {} }
kvp['worn:char7'] = 'gold_chain'
for _, fn in ipairs(localHandlers['tr:playerLoaded']) do fn(7) end
check('old kvp format restored', wears(7) == 'gold_chain' and kvp['worn:char7'] == '{"chain":"gold_chain"}')
call('tr_chains:set', 7, 'gold_chain', false)

-- snatching a watch
players[6].coords = vector3(20, 0, 0); players[7].coords = vector3(21, 0, 0)
players[7].weapon = joaat('WEAPON_PISTOL'); players[6].handsUp = true
Config.slots.bracelet.snatch = false
s, r = call('tr_chains:snatch:start', 7, 6, 'bracelet')
check('bracelet snatch disabled', s == false and r == 'disabled')
Config.slots.bracelet.snatch = true
s, r = call('tr_chains:snatch:start', 7, 6, 'nonsense')
check('unknown slot refused', s == false and r == 'disabled')
call('tr_chains:set', 6, 'gold_watch', false)
s, r = call('tr_chains:snatch:start', 7, 6, 'watch')
check('nothing to snatch', s == false and r == 'nothing')
call('tr_chains:set', 6, 'gold_watch', true)
check('watch snatch starts', call('tr_chains:snatch:start', 7, 6, 'watch') == true)
begin = lastEvent('tr_chains:snatch:begin', 7); beginV = lastEvent('tr_chains:snatch:begin', 6)
check('begin says watch', begin.args[1].slot == 'watch' and beginV.args[1].slot == 'watch')
Config.stolen.showOwner = false
startedAt = timer + Config.snatch.game.countdown * 1000
timer = startedAt
join(7, begin.args[1].id, startedAt); join(6, beginV.args[1].id, startedAt)
play({ [7] = begin }, { [6] = beginV }, 2000)
check('robber got the watch', players[7].inv.gold_watch and players[7].inv.gold_watch[1].serial == 'W1' and #players[6].inv.gold_watch == 0)
local watch = players[7].inv.gold_watch[1]
check('showOwner false: stolen without a name', watch.stolen == true and watch.stolenFrom == nil and watch.description == 'stolen.description')
Config.stolen.showOwner = true
check('watch off, chain and bracelet stay', wears(6, 'watch') == nil and wears(6, 'chain') == 'diamond_chain' and wears(6, 'bracelet') == 'gold_bracelet')
check('kvp updated', kvp['worn:char6'] == '{"bracelet":"gold_bracelet","chain":"diamond_chain"}')
exported.remove(6, 'bracelet')
check('export remove', wears(6, 'bracelet') == nil and wears(6, 'chain') == 'diamond_chain')

-- 12. Fence -------------------------------------------------------------------
local fenceSpots = GlobalState['tr_chains:fence']
check('fence at one random location', #fenceSpots == 1 and Config.fence.locations[fenceSpots[1]] ~= nil)
local spot = Config.fence.locations[fenceSpots[1]]
local sell = function(src) return call('tr_chains:fence:sell', src) end

players[7].coords = vector3(spot.x + 50, spot.y, spot.z)
check('fence: too far', select(2, sell(7)) == 'fence.too_far')

players[7].coords = vector3(spot.x + 1, spot.y, spot.z)
players[7].inv.silver_chain = { {} } -- bought, not stolen
call('tr_chains:set', 7, 'gold_watch', true)
local okF, deal = sell(7)
check('fence buys the stolen watch', okF == true and deal.count == 1 and deal.total >= 150 and deal.total <= 300)
check('fence paid in dirty money (ESX account)', players[7].money and players[7].money.dirty == deal.total)
check('stolen watch gone, worn watch off', #players[7].inv.gold_watch == 0 and wears(7, 'watch') == nil)
check('fence leaves pieces that are not stolen', #players[7].inv.silver_chain == 1)
check('fence: nothing left to sell', select(2, sell(7)) == 'fence.nothing')
check('fenced event', (function() for _, f in ipairs(fired) do if f.name == 'tr_chains:fenced' then return f.args[3] == deal.total end end end)())

-- Dirty money as an item on QBCore / Qbox (Config.fence.dirtyMoney).
local function sellOne(src)
  players[src].inv.gold_watch = { { stolen = true } }
  return sell(src)
end
addPlayer(11, {}); players[11].coords = vector3(spot.x, spot.y, spot.z)
systems.framework = 'qbx'
local okB, dealB = sellOne(11)
local bills = players[11].inv.markedbills
check('auto: markedbills with qb-inventory, one bag worth the total', okB and #bills == 1 and bills[1].worth == dealB.total)

Config.fence.dirtyMoney = { item = 'black_money', bag = 'auto' }
sellOne(11)
check('own item, one per $1', players[11].inv.black_money and #players[11].inv.black_money == 1) -- the fake adds one entry per call
check('own item counted per $1', (function()
  local got
  local add = TR.inventory.addItem
  TR.inventory.addItem = function(src, item, count, md) got = { item, count, md }; return add(src, item, count, md) end
  local _, d = sellOne(11)
  TR.inventory.addItem = add
  return got[1] == 'black_money' and got[2] == d.total and got[3] == nil
end)())

Config.fence.dirtyMoney = { item = false }
local before = players[11].money and players[11].money.dirty or 0
local _, dealA = sellOne(11)
check('item false: framework dirty account', players[11].money.dirty == before + dealA.total)

Config.fence.dirtyMoney = { item = 'markedbills', bag = 'auto' }
local carry = TR.inventory.canCarry
TR.inventory.canCarry = function(src, item) return item ~= 'markedbills' end
players[11].inv.gold_watch = { { stolen = true } }
local okF2, why = sell(11)
TR.inventory.canCarry = carry
check('full: not paid, watch kept', okF2 == false and why == 'fence.full' and #players[11].inv.gold_watch == 1)
Config.fence.dirtyMoney = { item = 'auto', bag = 'auto' }
systems.framework = 'esx'

-- 13. Discord webhook from server/config.lua ----------------------------------
local posts, viaCore = {}, 0
PerformHttpRequest = function(url, cb, method, body) posts[#posts + 1] = { url = url, body = body }; cb(204) end
local coreDiscord = TR.log.discord
TR.log.discord = function() viaCore = viaCore + 1 end
Chains.discord({ title = 'a' })
check('no webhook: through tr_core', viaCore == 1 and #posts == 0)
Config.webhook = 'https://discord.test/hook'
local before = #threads
Chains.discord({ title = 'b' })
Chains.discord({ title = 'c' })
check('webhook: one sender thread', #threads == before + 1)
threads[#threads]()
check('webhook: both posted to the config url', #posts == 2 and posts[1].url == Config.webhook and posts[2].body:find('"c"') ~= nil)
Config.webhook = ''
TR.log.discord = coreDiscord

addPlayer(10, { job = 'police' }); players[10].coords = vector3(spot.x, spot.y, spot.z)
check('fence: police turned away', select(2, sell(10)) == 'fence.blocked_job')

print(('%d passed, %d failed'):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
