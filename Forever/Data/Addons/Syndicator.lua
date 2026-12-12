local _, ns = ...
ns.Data.addons["Syndicator"] = {
	["account"] = {
		["SYNDICATOR_CONFIG"] = {
			["model"] = "flat",
			["data"] = {
				["debug"] = false,
				["show_guild_banks_in_tooltips"] = true,
				["show_inventory_tooltips"] = true,
				["auction_value_source"] = "auctionator-latest",
				["show_equipped_items_in_tooltips"] = true,
				["show_currency_tooltips"] = true,
				["show_character_race_icons"] = true,
				["show_total_line_after_characters"] = false,
				["show_blank_line_before_inventory"] = false,
				["debug_timers"] = false,
				["tooltips_sort_by_name"] = false,
				["tooltips_faction_only"] = false,
				["tooltips_character_limit"] = 4,
				["tooltips_connected_realms_only_2"] = false,
				["show_tooltips_on_shift"] = false,
				["no_auction_value_source"] = false,
			},
		},
	},
	["character"] = {},
}
