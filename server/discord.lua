-- Discord logs for snatches and sales. They go to Config.webhook (server/config.lua) when it's set,
-- otherwise through tr_core on the `chains` channel.

local queue = {}
local sending = false

local function send()
    while #queue > 0 do
        local body = table.remove(queue, 1)
        PerformHttpRequest(Config.webhook, function(status)
            if status < 200 or status >= 300 then TR.log.warn('tr_chains: Discord webhook returned HTTP %s', status) end
        end, 'POST', body, { ['Content-Type'] = 'application/json' })
        Wait(2000) -- stay under Discord's 30 requests a minute
    end
    sending = false
end

---@param embed table a Discord embed
function Chains.discord(embed)
    local url = Config.webhook
    if type(url) ~= 'string' or url == '' then return TR.log.discord('chains', embed) end

    embed.color = embed.color or 0x3498DB
    embed.timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ')
    embed.footer = { text = GetCurrentResourceName() }

    queue[#queue + 1] = json.encode({ username = 'TR Scripts', embeds = { embed } })
    if sending then return end
    sending = true
    CreateThread(send)
end
