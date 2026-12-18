-- Values every server owner may want to change. Keep logic out of this file.
Config = {}

---------------------------------------------------------------------------------------------------
-- Chains, watches and bracelets
---------------------------------------------------------------------------------------------------

-- Every piece, keyed by the item that holds it. Using the item puts it on; using it again takes it
-- off. The item stays in the inventory while it's worn, and the piece comes off by itself as soon
-- as the player no longer has the item (dropped, given away, confiscated, stored...).
-- A player can wear one chain, one watch and one bracelet at the same time.
--
--   chain / watch / bracelet   the number (drawable) in that category of a clothing menu
--   texture                    its colour variation (default 0)
--   male                       { chain = , texture = } for the MP male ped only
--   female                     { chain = , texture = } for the MP female ped only
--
-- Numbers differ between the male and female peds, so give `female` its own when the same piece
-- exists for both. A piece with only `male` (or only `female`) can't be worn by the other.
--
-- The chains are set; the watches and bracelets below are still examples to replace.
Config.chains = {
    ['chain_1'] = { chain = 1, texture = 0 },
    ['chain_2'] = { chain = 2, texture = 0 },
    ['chain_3'] = { chain = 3, texture = 0 },
    ['chain_4'] = { chain = 4, texture = 0 },
    ['chain_5'] = { chain = 5, texture = 0 },
    ['chain_6'] = { chain = 6, texture = 0 },
    ['chain_7'] = { chain = 7, texture = 0 },
    ['chain_8'] = { chain = 8, texture = 0 },
    ['chain_11'] = { chain = 11, texture = 0 },
    ['chain_19'] = { chain = 19, texture = 0 },
    ['chain_28'] = { chain = 28, texture = 0 },
    ['chain_29'] = { chain = 29, texture = 0 },
    ['chain_36'] = { chain = 36, texture = 0 },
    ['chain_40'] = { chain = 40, texture = 0 },
    ['chain_42'] = { chain = 42, texture = 0 },
    ['chain_44'] = { chain = 44, texture = 0 },
    ['chain_46'] = { chain = 46, texture = 0 },
    ['chain_51'] = { chain = 51, texture = 0 },
    ['chain_52'] = { chain = 52, texture = 0 },
    ['chain_54'] = { chain = 54, texture = 0 },
    ['chain_55'] = { chain = 55, texture = 0 },
    ['chain_57'] = { chain = 57, texture = 0 },
}

Config.watches = {
    ['silver_watch'] = { male = { watch = 1, texture = 1 }, female = { watch = 2, texture = 1 } },
}

Config.bracelets = {
    ['silver_bracelet'] = { male = { bracelet = 0, texture = 1 }, female = { bracelet = 0, texture = 1 } },
}

-- Where each kind goes on the ped, the animation for putting it on or taking it off (false = none),
-- and whether it can be snatched.
--   component   a clothing component (7 = Accessories: chains, ties, scarves)
--   prop        a ped prop slot (6 = watches, 7 = bracelets)
Config.slots = {
    chain = {
        component = 7,
        animation = { dict = 'clothingtie', clip = 'try_tie_positive_a', duration = 2000 },
        snatch = true,
    },
    watch = {
        prop = 6,
        animation = { dict = 'nmt_3_rcm-10', clip = 'cs_nigel_dual-10', duration = 1200 },
        snatch = true,
    },
    bracelet = {
        prop = 7,
        animation = { dict = 'nmt_3_rcm-10', clip = 'cs_nigel_dual-10', duration = 1200 },
        snatch = true,
    },
}

-- How often (ms) the server checks that every player wearing something still has its item.
-- With ox_inventory a piece also comes off the moment its item is moved out of the inventory.
Config.checkInterval = 2000

-- Put everything back on when the player comes back (what they still have the items for).
Config.remember = true

-- How often (ms) a piece is put back when something else replaced it: a clothing script, an
-- outfit change or a skin reload after spawning. Never while a menu has the mouse (clothing shops).
-- false = never.
Config.keepOn = 1000

-- Take off a configured piece the player shows without wearing it through its item (e.g. saved into
-- an outfit in a clothing shop while it was on). Needs keepOn. Turn it off if one of your numbers is
-- also something players buy in clothing shops.
Config.stripUnowned = true

---------------------------------------------------------------------------------------------------
-- Snatching
---------------------------------------------------------------------------------------------------

-- Target a player wearing something and pick "Snatch chain", "Snatch watch" or "Snatch bracelet"
-- (each kind can be turned off with `snatch` in Config.slots). Both players then play Grip (below):
-- whoever drags it all the way to their side first wins. If the robber wins they get the item and it
-- comes off the owner; if the owner wins they fought the robber off.
Config.snatch = {
    enabled = true,

    distance = 1.5, -- metres between robber and owner to start

    -- The robber must hold a weapon. `weapons` limits it to these (false = any weapon).
    requireWeapon = false,
    weapons = false, -- e.g. { 'WEAPON_PISTOL', 'WEAPON_KNIFE', 'WEAPON_BAT' }

    -- The owner must have their hands up (with your server's own hands up script).
    requireHandsUp = false,
    -- What counts as hands up: any of these animations playing on the owner...
    handsUpAnims = {
        { dict = 'missminuteman_1ig_2', clip = 'handsup_base' },
        { dict = 'missminuteman_1ig_2', clip = 'handsup_enter' },
        { dict = 'random@mugging3', clip = 'handsup_standing_base' },
        { dict = 'random@arrests@busted', clip = 'idle_a' },
        { dict = 'mp_am_hold_up', clip = 'handsup_base' },
    },
    -- ...or any of these player state bags being true (set by some hands up scripts).
    handsUpStates = { 'handsup', 'handsUp', 'isHandsUp' },

    -- Owners who are down (dead or in last stand) can be snatched from. They can't fight back: there's
    -- no minigame, the robber just takes it. Someone who goes down mid-snatch loses it the same way.
    -- false = nobody can snatch from someone who's down.
    allowDead = false,
    -- What counts as down: really dead in GTA, QBCore / Qbox's isdead or inlaststand, or any of
    -- these player state bags being true or these animations playing (most ambulance scripts).
    downStates = { 'isDead', 'dead', 'isdead', 'inlaststand', 'laststand', 'isDown' },
    downAnims = {
        { dict = 'dead', clip = 'dead_a' },
        { dict = 'combat@damage@writhe', clip = 'writhe_loop' },
        { dict = 'veh@low@front_ps@idle_duck', clip = 'sit' },
    },

    blockedJobs = { 'police' }, -- jobs that can't snatch chains (false = none)
    protectedJobs = false, -- on duty players with these jobs can't be snatched from, e.g. { 'police' }

    policeJobs = { 'police' }, -- on duty players with these jobs count as police
    minPolice = 0, -- police that must be on duty to snatch

    cooldown = 60, -- seconds before the same robber can try again
    protection = 120, -- seconds before the same owner can be targeted again

    -- No snatching where either player is inside one of these circles: hospitals, police stations,
    -- spawn points, safe zones. `radius` is in metres. {} = nowhere is safe.
    safeZones = {
        { label = 'Pillbox Medical', coords = vec3(298.6, -584.4, 43.3), radius = 60.0 },
        { label = 'Mission Row PD', coords = vec3(441.0, -982.0, 30.7), radius = 50.0 },
        { label = 'Sandy Shores Medical', coords = vec3(1839.6, 3672.9, 34.3), radius = 40.0 },
        { label = 'Paleto Medical', coords = vec3(-247.8, 6331.5, 32.4), radius = 40.0 },
    },

    -- Police alert when a snatch starts. false = never.
    dispatch = {
        chance = 0.5, -- 0..1
        code = '10-31',
        jobs = { 'police' },
        blip = { sprite = 617, color = 1, scale = 1.0 },
    },

    -- Grip: the minigame both players play. A chain hangs between their hands; whoever drags it all
    -- the way to their side first wins. Hold the key to pull and let go to ease off: keep your
    -- tension inside the green sweet spot (it wanders) to pull at full strength. Too loose and you
    -- barely pull; max it out and you yank too hard and lose your grip.
    game = {
        countdown = 2, -- seconds of "Get ready" before pulling starts
        duration = 8, -- seconds. When time runs out whoever has the chain on their side wins; a dead
                       -- even chain stays with the owner.

        key = { label = 'SPACE', control = 22 }, -- held to pull (22 = INPUT_JUMP, space by default)

        tension = {
            rise = 1.3, -- per second while holding (tension runs from 0 to 1)
            fall = 1.1, -- per second after letting go
            slip = 800, -- ms without grip after maxing it out
        },

        -- The sweet spot: how wide it is when the game starts and when time runs out (0..1 of the
        -- meter), and how fast it wanders (1 = normal, 1.5 = half again as fast).
        sweetSpot = { start = 0.28, finish = 0.16, speed = 1.5 },

        -- How fast the chain moves (the track runs from -1, the owner's side, to 1) per second when one
        -- side pulls at full strength and the other doesn't pull at all. `lateBoost` speeds it up
        -- towards the end (0.5 = 50% faster when time runs out) so close games still end.
        pull = 0.3,
        lateBoost = 1.0,

        -- How well you pull outside the sweet spot (0..1 of a full pull).
        tooLoose = 0.25,
        tooTight = 0.4,

        -- Pull multipliers per side. E.g. robber = 1.2 for robbers with the upper hand.
        strength = { robber = 1.0, victim = 1.0 },

        spacing = 0.95, -- metres between the two players while they struggle
        holster = true, -- put weapons away for the struggle (both hands are on the chain)
        breakDistance = 4.0, -- metres: further apart than this and the owner got away

        -- Looped while struggling. Both players are held in place facing each other, so the animation
        -- can't move them. The first one of each list that exists in the game is used.
        anims = {
            robber = {
                { dict = 'random@mugging4', clip = 'struggle_loop_b_thief' },
                { dict = 'mp_arresting', clip = 'a_uncuff' },
            },
            victim = {
                { dict = 'random@mugging4', clip = 'struggle_loop_b_shopkeeper' },
                { dict = 'random@mugging4', clip = 'flee_backward_loop_shopkeeper' },
                { dict = 'missmic4', clip = 'michael_tux_fidget' },
            },
        },
    },
}

---------------------------------------------------------------------------------------------------
-- Stolen pieces
---------------------------------------------------------------------------------------------------

-- A snatched piece is marked stolen in its item metadata (`stolen = true`), so the fence below,
-- police scripts and searches can tell it apart. ox_inventory shows it in the item's tooltip.
Config.stolen = {
    -- Also write the owner's character name on it ("Stolen from John Doe", `stolenFrom` in the
    -- metadata). false = it only says it's stolen.
    showOwner = true,
}

---------------------------------------------------------------------------------------------------
-- Fence
---------------------------------------------------------------------------------------------------

-- An NPC who buys stolen chains, watches and bracelets. Target him and pick "Sell stolen jewelry":
-- he buys every stolen piece the player carries at once. Pieces that aren't stolen he won't touch.
Config.fence = {
    enabled = true, -- false = no fence

    model = 'g_m_m_armboss_01',
    scenario = 'WORLD_HUMAN_SMOKING', -- what he does while waiting ('' = stands still)

    -- Where he can stand: x, y, z of a player standing there (e.g. from a /coords command) and the
    -- way he faces. These are examples: put him somewhere that fits your server.
    locations = {
        vec4(412.3, 314.8, 103.1, 205.0),
        vec4(1393.2, 3605.5, 35.0, 200.0),
    },
    -- true = he's at one of the locations, picked at random each server restart, so players have to
    -- find him. false = he's at every location.
    randomLocation = true,

    blip = false, -- e.g. { sprite = 500, color = 1, scale = 0.8, label = 'Fence' } (false = secret)

    account = 'dirty', -- what he pays in: 'cash', 'bank' or 'dirty' (below)

    -- How dirty money is paid. ESX has a dirty money account (black_money); QBCore and Qbox don't,
    -- so there it's paid as an item.
    dirtyMoney = {
        -- 'auto' = ESX's account, else markedbills with qb-inventory and black_money with
        -- ox_inventory. Or the name of the item to pay in, or false to pay into the framework's
        -- dirty money account even on QBCore and Qbox.
        item = 'auto',
        -- true = one item worth the whole payout (`worth` in its metadata, like QBCore's
        -- markedbills). false = one item per $1 (like black_money). 'auto' = true for markedbills.
        bag = 'auto',
    },

    -- What he pays per piece: a random amount between the two. `default` is for pieces not listed.
    prices = {
        default = { 150, 300 },
        silver_watch = { 300, 500 },
        silver_bracelet = { 150, 250 },
    },

    blockedJobs = { 'police' }, -- jobs he won't deal with (false = none)
}
