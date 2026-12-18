-- tr_chains items for ox_inventory (ESX, Qbox, or QBCore running ox_inventory).
-- Paste these entries into ox_inventory/data/items.lua, inside the returned table.
-- Images: copy install/images/chain.png to ox_inventory/web/images/ (every chain uses it).
--
-- Keep `consume`, `client.export`, `client.status`, `client.usetime` and `server.export` off these
-- items: with any of them ox_inventory handles the use itself and tr_chains never hears about it.
-- `stack = false` keeps each piece its own item, so its metadata goes with it when it's snatched.

	['chain_1'] = {
		label = 'Chain 1',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_2'] = {
		label = 'Chain 2',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_3'] = {
		label = 'Chain 3',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_4'] = {
		label = 'Chain 4',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_5'] = {
		label = 'Chain 5',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_6'] = {
		label = 'Chain 6',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_7'] = {
		label = 'Chain 7',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_8'] = {
		label = 'Chain 8',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_11'] = {
		label = 'Chain 11',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_19'] = {
		label = 'Chain 19',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_28'] = {
		label = 'Chain 28',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_29'] = {
		label = 'Chain 29',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_36'] = {
		label = 'Chain 36',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_40'] = {
		label = 'Chain 40',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_42'] = {
		label = 'Chain 42',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_44'] = {
		label = 'Chain 44',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_46'] = {
		label = 'Chain 46',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_51'] = {
		label = 'Chain 51',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_52'] = {
		label = 'Chain 52',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_54'] = {
		label = 'Chain 54',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_55'] = {
		label = 'Chain 55',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['chain_57'] = {
		label = 'Chain 57',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
		client = { image = 'chain.png' },
	},

	['gold_watch'] = {
		label = 'Gold Watch',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
	},

	['silver_watch'] = {
		label = 'Silver Watch',
		weight = 100,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
	},

	['gold_bracelet'] = {
		label = 'Gold Bracelet',
		weight = 50,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
	},

	['silver_bracelet'] = {
		label = 'Silver Bracelet',
		weight = 50,
		stack = false,
		close = true,
		description = 'Use it to put it on, use it again to take it off.',
	},
