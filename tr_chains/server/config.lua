-- Server-only settings. Unlike config.lua, this file is never sent to players' games, so it's safe
-- for secrets like the webhook.

-- Discord webhook for snatch and fence logs, e.g. 'https://discord.com/api/webhooks/...'.
-- '' = no logs to Discord (or tr_core's `tr:webhook:chains` / `tr:webhook`, if you already use those).
Config.webhook = ''
