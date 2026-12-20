local _, ns = ...
ns.Data.addons["KeystoneLoot"] = {
	["account"] = {
		["KeystoneLootDB"] = {
			["model"] = "flat",
			["data"] = {
				["currentSeason"] = 17,
				["version"] = 21,
				["settings"] = {
					["favoriteTooltip"] = true,
					["mythicPlusNotification"] = {
						["full"] = true,
						["joined"] = true,
					},
					["minimap"] = {
						["enabled"] = true,
						["degrees"] = 195,
					},
					["windowScale"] = 100,
					["multiSlotFilter"] = false,
					["keyCommand"] = {
						["CHAT_MSG_PARTY"] = true,
						["CHAT_MSG_PARTY_LEADER"] = true,
						["CHAT_MSG_GUILD"] = true,
					},
					["ownedCheck"] = "hero",
					["roleCheck"] = 1,
					["slotName"] = true,
					["windowWidth"] = 728,
					["favoriteIcon"] = "BOTTOMLEFT",
					["keystoneTooltip"] = true,
					["hideOtherItems"] = false,
					["ownedTooltip"] = true,
					["highlighting"] = {
						["mastery"] = true,
						["crit"] = true,
						["versatility"] = true,
						["haste"] = true,
						["comboMode"] = false,
						["noStats"] = true,
					},
					["lootReminder"] = {
						["share"] = true,
						["party"] = true,
						["whisperMessage"] = "Can I have {item} if you don't need it, please? <3",
						["dropAlert"] = true,
						["dungeons"] = true,
					},
					["hiddenCharacters"] = {},
				},
			},
			["preserve"] = {
				[1] = "favorites",
			},
		},
	},
	["character"] = {
		["KeystoneLootCharDB"] = {
			["model"] = "flat",
			["data"] = {
				["version"] = 5,
			},
			["preserve"] = {
				[1] = "voidcore",
				[2] = "bankTracks",
				[3] = "voidcoreChecked",
				[4] = "ui",
				[5] = "simcImported",
				[6] = "filters",
			},
		},
	},
}
