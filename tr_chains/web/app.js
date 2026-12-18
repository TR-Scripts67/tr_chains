// Grip's screen. It plays along at full frame rate from what the client sends:
//   open   the rules (tension speeds, sweet spot, this side's phase) and when pulling starts
//   hold   the player started or stopped holding the key, with their exact tension right then
//   sync   the server's chain position and how fast it's moving, about 10 times a second
//   slip   this player lost their grip
//   result / close
// Tension and the sweet spot follow the same rules as shared/grip.lua. The player's own meter comes
// only from their own game (never from the server), so ping can't make it jump. Everything is from
// this player's side: rope 1 means the chain is all the way on their side.

const $ = (id) => document.getElementById(id);

const root = $('grip');
const meter = document.querySelector('.meter');
const lead = $('lead');
const dot = $('dot');
const zone = $('zone');
const fill = $('fill');
const needle = $('needle');
const time = $('time');
const key = $('key');
const status = $('status');

const SMOOTH = 0.08; // s: how quickly the drawn chain catches up with the server's
const COAST = 0.25; // s: how long the chain carries on at the server's speed without hearing from it
const STALL = 40; // ms: when no animation frame came for this long, draw from a timer instead

let text = { states: {} };
let game = null;
let closing;
let fallback;

// Last values written to the page, so a frame only touches what changed.
const shown = {};

function sweetSpot(elapsed) {
    const spot = game.sweetSpot;
    const s = elapsed * spot.speed;
    const center = 0.5 + 0.22 * Math.sin(s * 0.9 + game.phase[0]) + 0.1 * Math.sin(s * 2.3 + game.phase[1]);
    const progress = Math.min(1, Math.max(0, elapsed / (game.duration / 1000)));
    const half = (spot.start + (spot.finish - spot.start) * progress) / 2;
    return [center - half, center + half];
}

function showCount(value) {
    const el = $('countdown');
    el.textContent = value;
    el.className = '';
    void el.offsetWidth; // restart the animation
    el.className = 'pop';
}

function draw(now) {
    const dt = Math.min(0.1, Math.max(0, (now - game.last) / 1000));
    game.last = now;

    // Countdown, then the game.
    const toStart = game.startAt - now;
    const count = toStart > 0 ? Math.ceil(toStart / 1000) : 0;
    if (count !== game.count) {
        if (count > 0) showCount(String(count));
        else if (game.count > 0) showCount(text.go);
        game.count = count;
    }

    let state = 'ready';
    let [from, to] = game.spot;

    if (game.over) {
        state = game.state;
    } else if (count === 0) {
        const slipping = now < game.slipUntil;
        if (slipping) {
            game.tension = 0;
        } else {
            const rate = game.holding ? game.rise : -game.fall;
            game.tension = Math.min(1, Math.max(0, game.tension + rate * dt));
        }

        [from, to] = sweetSpot((now - game.startAt) / 1000);
        state = slipping ? 'slip' : game.tension < from ? 'loose' : game.tension > to ? 'tight' : 'pull';
    }
    game.state = state;
    game.spot = [from, to];

    // Chain: carry the server's position on at its speed for a moment, and ease the drawn one there.
    if (!game.over && now - game.synced < COAST * 1000) {
        game.target = Math.max(-1, Math.min(1, game.target + game.speed * dt));
    }
    game.rope += (game.target - game.rope) * (1 - Math.exp(-dt / SMOOTH));
    const rope = game.rope;

    lead.style.left = `${(50 + Math.min(0, rope) * 50).toFixed(2)}%`;
    lead.style.width = `${(Math.abs(rope) * 50).toFixed(2)}%`;
    dot.style.left = `${(50 + rope * 50).toFixed(2)}%`;
    const theirs = rope < -0.02 ? 'them' : '';
    if (shown.theirs !== theirs) {
        shown.theirs = theirs;
        lead.className = theirs;
        dot.className = theirs;
    }

    // Grip meter and time left.
    zone.style.left = `${(from * 100).toFixed(2)}%`;
    zone.style.width = `${((to - from) * 100).toFixed(2)}%`;
    fill.style.width = `${(game.tension * 100).toFixed(2)}%`;
    needle.style.left = `${(game.tension * 100).toFixed(2)}%`;

    const timeLeft = Math.min(1, Math.max(0, (game.endAt - Math.max(game.over ? game.overAt : now, game.startAt)) / game.duration));
    const seconds = `${((timeLeft * game.duration) / 1000).toFixed(1)}s`;
    if (shown.seconds !== seconds) {
        shown.seconds = seconds;
        time.textContent = seconds;
    }

    // Text and colours only when they change.
    const low = count === 0 && timeLeft <= 0.3;
    const cls = (state === 'ready' ? '' : `s-${state}`) + (low ? ' low' : '') + (game.closing ? ' closing' : '');
    if (shown.cls !== cls) {
        shown.cls = cls;
        root.className = cls;
    }

    const label = state === 'ready' ? text.ready : text.states[state] || '';
    if (shown.status !== label) {
        shown.status = label;
        status.textContent = label;
    }
}

// Animation frames when the browser gives them; a timer takes over if they stall.
function frame(now) {
    if (!game) return;
    draw(now);
    requestAnimationFrame(frame);
}

function start() {
    requestAnimationFrame(frame);
    clearInterval(fallback);
    fallback = setInterval(() => {
        if (!game) return clearInterval(fallback);
        const now = performance.now();
        if (now - game.last > STALL) draw(now);
    }, 16);
}

const handlers = {
    open(data) {
        clearTimeout(closing);
        text = data.text;
        for (const key in shown) delete shown[key];

        $('you').textContent = text.you;
        $('them').textContent = text.them;
        $('grip-label').textContent = text.grip;
        key.textContent = data.key;
        key.className = '';
        $('result').className = '';
        $('result').textContent = '';
        status.textContent = '';

        root.className = '';
        const now = performance.now();
        const wasRunning = game !== null;
        game = {
            phase: data.phase,
            rise: data.rise,
            fall: data.fall,
            sweetSpot: data.sweetSpot,
            duration: data.duration,
            startAt: now + data.startsIn,
            endAt: now + data.startsIn + data.duration,
            last: now,
            count: -1,
            holding: false,
            tension: 0,
            slipUntil: 0,
            target: 0,
            speed: 0,
            synced: 0,
            rope: 0,
            over: false,
            state: 'ready',
            spot: [0.4, 0.6],
        };

        if (!wasRunning) start();
    },

    hold(data) {
        if (!game) return;
        game.holding = data.on === true;
        key.className = game.holding ? 'down' : '';
        if (typeof data.tension === 'number') game.tension = data.tension;
    },

    sync(data) {
        if (!game) return;
        game.target = Math.max(-1, Math.min(1, data.rope));
        game.speed = data.speed || 0;
        game.synced = performance.now();
    },

    slip(data) {
        if (!game) return;
        game.slipUntil = performance.now() + data.ms;
        game.tension = 0;
        game.holding = false; // a slip lets go; the game sends a new press after it
        key.className = '';
        meter.classList.remove('shake');
        void meter.offsetWidth; // restart the animation
        meter.classList.add('shake');
    },

    result(data) {
        if (game) {
            game.over = true;
            game.overAt = performance.now();
        }

        const el = $('result');
        el.textContent = data.won ? text.won : text.lost;
        el.className = '';
        void el.offsetWidth;
        el.className = data.won ? 'won' : 'lost';
    },

    close() {
        if (game) game.closing = true;
        root.classList.add('closing');
        closing = setTimeout(() => {
            game = null; // stops the frame loop and the timer
            root.className = 'hidden';
        }, 200);
    },
};

window.addEventListener('message', (event) => {
    const { action, data } = event.data || {};
    if (handlers[action]) handlers[action](data || {});
});
