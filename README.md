# tr_chains

Chains, watches and bracelets as inventory items, plus snatching.

- **Using** a chain, watch or bracelet item puts it on. The item stays in the inventory; using it again
  takes it off. A player can wear one chain, one watch and one bracelet at a time.
- A piece only stays on while the player has its item. Drop it, give it away, put it in a stash or get
  it confiscated and it comes off by itself.
- **Snatching**: target a player wearing something and pick **Snatch chain**, **Snatch watch** or
  **Snatch bracelet**. Both players struggle over it in Grip, a tension minigame; the robber gets the
  item if they win, the owner keeps it if they fight the robber off.
- **Stolen pieces**: a snatched piece is marked stolen in its item, optionally with the owner's
  character name. A **fence** NPC buys stolen pieces (can be turned off).
- **No-snatch zones**: hospitals, police stations or anywhere else you list.

The server decides who wears what and plays every Grip match itself, so a modified client can't put on
pieces it doesn't have or win a snatch it didn't play.

## Requirements

- [tr_core](https://github.com/Thedshadow25/tr_core) 1.2.0 or newer.
- tr_ui is optional: with it, notifications use it. Grip has its own screen (`web/`) and doesn't need
  it.
- OneSync.
- ESX, QBCore or Qbox, with ox_inventory or qb-inventory, and ox_target or qb-target. tr_core finds
  what the server runs by itself.

## Installing

1. Put the folder in your resources as `tr_chains` and start it after tr_core (and tr_ui, if you run it):

   ```cfg
   ensure tr_core
   ensure tr_ui
   ensure tr_chains
   ```

2. Add your items to the inventory. `install/ox_inventory/items.lua` and
   `install/qb-inventory/items.lua` have entries for the example chains, watches and bracelets.
   Every chain uses one picture, `install/images/chain.png`: copy it to your inventory's images folder.
3. Set up your pieces in `config.lua` (below), and the Discord webhook, if you want one, in `server/config.lua`. Text is in `locales/en.json`.

After changing `fxmanifest.lua` (e.g. updating to a version that adds files, like 1.2.0), run `refresh` before
`ensure tr_chains`, or the server keeps the old file list.

## Adding chains, watches and bracelets

Each piece is the item that holds it and the number it puts on:

```lua
Config.chains = {
    ['gold_chain'] = { chain = 16, texture = 0 },
    ['cuban_link'] = { male = { chain = 139, texture = 0 }, female = { chain = 11, texture = 0 } },
}

Config.watches = {
    ['gold_watch'] = { male = { watch = 1, texture = 0 }, female = { watch = 2, texture = 0 } },
}

Config.bracelets = {
    ['gold_bracelet'] = { bracelet = 0, texture = 0 },
}
```

- `chain`, `watch` or `bracelet` is the drawable number in that category of a clothing menu, and
  `texture` its colour variation.
- Where each kind goes is in `Config.slots`: chains are clothing component 7 (Accessories), watches ped
  prop 6 and bracelets ped prop 7. Each kind also has its put on / take off animation there and a
  `snatch` switch.
- The male and female MP peds number their pieces differently: give `male` and `female` their own
  numbers when a piece exists for both. A piece with only one of them can't be worn by the other.
- Not sure of a number? Find the piece in your clothing script's menu and note its number there.
- The example numbers in `config.lua` are placeholders: replace them with your server's pieces.
- An item name can only be in one of the three lists.

Then add an item with the same name to your inventory (step 2 above).

### illenium-appearance

Works as is: the pieces are normal clothing and props, so they show in its menus and outfits. To stop
players getting your item-only pieces for free in clothing shops, blacklist their numbers in
illenium-appearance's config, e.g.:

```lua
Config.Blacklist = {
    male = {
        components = { scarfAndChains = { { drawables = { 16, 139, 151 } } } },
        props = { watches = { { drawables = { 1 } } }, bracelets = { { drawables = { 0 } } } },
    },
    female = {
        components = { scarfAndChains = { { drawables = { 11, 109 } } } },
        props = { watches = { { drawables = { 2 } } }, bracelets = { { drawables = { 0 } } } },
    },
}
```

## How pieces stay on

- The server checks every `checkInterval` ms that each player wearing something still has its item.
  With ox_inventory it also checks the moment one of the items is moved, so the piece comes off right
  away.
- Clothing scripts, outfit changes and skin reloads replace the pieces; `keepOn` puts them back on top
  (never while a menu has the mouse, so clothing shops work normally).
- `stripUnowned` takes a configured piece off a player who shows it without wearing it through its
  item, e.g. one saved into an outfit while it was on.
- `remember` puts everything back on when the player comes back, for the items they still have.

## Snatching

Each kind can be turned off with `snatch = false` in `Config.slots`. Everything else is in
`Config.snatch`:

| Setting | What it does |
|---|---|
| `requireWeapon`, `weapons` | The robber must hold a weapon (any, or one from the list) |
| `requireHandsUp` | The owner must have their hands up first, with your server's own hands up script. `handsUpAnims` and `handsUpStates` say what counts as hands up |
| `allowDead` | Owners who are down (dead or in last stand) can be snatched from. There's no minigame: the robber just takes it, and an owner who goes down mid-snatch loses it the same way |
| `downStates`, `downAnims` | What counts as down besides being dead in GTA and QBCore / Qbox's `isdead` / `inlaststand`: player state bags and animations from your ambulance script |
| `blockedJobs`, `protectedJobs` | Jobs that can't snatch, and on duty jobs that can't be snatched from |
| `minPolice`, `policeJobs` | Police that must be on duty |
| `cooldown`, `protection` | Seconds before a robber can try again, and before an owner can be targeted again |
| `safeZones` | Circles (`coords`, `radius` in metres) where nobody can snatch or be snatched from. The examples cover the hospitals and Mission Row PD |
| `dispatch` | Chance of a police alert through your dispatch script (`false` = never) |
| `game` | Grip, below |

### Grip

The two players face each other and struggle over the piece. A chain runs across the bottom of each
player's screen between **You** and the other player, with a medallion that slides towards whoever is
winning. Drag it all the way to your side to win. A thin bar along the top shows the time left: by
default a 2 second countdown, then at most 8 seconds of struggle (`countdown`, `duration`).

- **Hold SPACE** (`key`) to pull, **let go** to ease off. Your grip meter shows your tension.
- A green **sweet spot** wanders along the meter. Keep your tension inside it to pull at full strength.
  Too loose (`tooLoose`) and you barely pull.
- Too tight and you only pull a little (`tooTight`) while the tension keeps climbing. Max it out and you
  **yank too hard and lose your grip** for `tension.slip` ms. Holding the key down the whole time (or
  mashing) always ends this way.
- Each side's sweet spot wanders on its own path. It gets narrower as time runs out
  (`sweetSpot.start` to `sweetSpot.finish`), and the chain moves faster near the end (`lateBoost`).
- When `duration` runs out, whoever has the chain on their side wins; a dead even chain stays with the
  owner. If either player gets further than `breakDistance` away, the owner got away.
- `strength` gives one side stronger pulls, e.g. `robber = 1.2` for robbers with a gun on you.

Each player's game runs their own grip meter and sends the server every press and release, stamped
with when it happened. The server plays the same presses at the same times, so it gets exactly the
same tension and slips as the player sees, whatever their ping, and moves the chain itself. Lag only
delays the chain, never the player's own meter. The screen runs at full frame rate and smooths the
chain between server updates.

**Animations and positions.** When the struggle starts, the server picks two spots facing each other
(`spacing` apart) around the middle of where the players stood. Each player is put on their spot,
turned to face the other, and held there (frozen, no ragdoll) until it ends, so the animation can't
move them and they can't push each other. Weapons are put away (`holster`). The robber uses
`random@mugging4` `struggle_loop_b_thief`, GTA's purse snatch struggle. For the owner the script tries
its other half first and falls back down the `anims` list to the first one that exists in the game.

If a player leaves the server mid-snatch it's called off and logged, and nobody gets anything.

## Stolen pieces and the fence

A snatched piece goes to the robber with `stolen = true` in its item metadata and a `description`
that ox_inventory shows in the tooltip. With `Config.stolen.showOwner = true` it also carries the
owner's character name (`stolenFrom`, "Stolen from John Doe"); with `false` it only says "Stolen".
The rest of the item's metadata (serials and the like) stays as it was.

The fence (`Config.fence`) is an NPC who buys every stolen piece the player carries at once, and
nothing that isn't stolen. Target him and pick **Sell stolen jewelry**.

| Setting | What it does |
|---|---|
| `enabled` | `false` = no fence |
| `locations`, `randomLocation` | Where he can stand. With `randomLocation` he's at one of them, picked at random each restart; otherwise at all of them |
| `model`, `scenario` | His ped and what he does while waiting |
| `blip` | A map blip, or `false` to keep him secret |
| `account` | What he pays in: `cash`, `bank` or `dirty` |
| `dirtyMoney` | How dirty money is paid. `item = 'auto'` uses ESX's dirty money account, and on QBCore / Qbox pays in `markedbills` (qb-inventory) or `black_money` (ox_inventory). Set an item name to pay in that, or `false` for the framework's account. `bag = true` gives one item worth the whole payout (`worth` metadata, like markedbills); `false` gives one item per $1 |
| `prices` | A random price between two numbers per item, `default` for the rest |
| `blockedJobs` | Jobs he won't deal with |

Each sale is logged, and sent to Discord when `Config.webhook` is set (see below).

## For developers

- What a player wears is their `tr_chains` player state bag: `{ chain = item, watch = item, bracelet = item }`
  (only the slots they wear), or nil. `tr_chains_busy` is true during a snatch. Both are set by the
  server only.
- Server exports:
  - `exports.tr_chains:getWorn(src, slot)`: the item worn in `'chain'`, `'watch'` or `'bracelet'`, or
    the whole table without a slot.
  - `exports.tr_chains:wear(src, item)`: puts on a piece the player has the item for. Returns `false`
    and a locale key when they can't.
  - `exports.tr_chains:remove(src, slot)`: takes off what they wear in that slot.
- Server event after every snatch: `AddEventHandler('tr_chains:snatched', function(robber, owner, item, result) end)`.
  `result` is `snatched`, `fought_off`, `robber_full`, `chain_gone`, or why it was called off.
- Server event after a sale to the fence: `AddEventHandler('tr_chains:fenced', function(src, sold, total) end)`.
  `sold` is a list like `{ '1x gold_watch' }`.
- Stolen pieces have `stolen = true` (and `stolenFrom`, the owner's name, when `showOwner` is on) in
  their item metadata, for police or evidence scripts.
- Snatches and sales are logged to Discord when `Config.webhook` in `server/config.lua` is set. That
  file is server-only, so the webhook never reaches players. Left empty, tr_core's `chains` webhook is used if it has one.

## Tests

The `tests/` folder runs the shared and server files outside the game with plain Lua 5.4, against
small fake versions of the FiveM natives and tr_core:

```
lua tests/server.lua
```

None of `tests/` is loaded by the game.
