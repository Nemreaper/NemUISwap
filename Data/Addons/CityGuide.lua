local _, ns = ...
ns.Data.addons["CityGuide"] = {
	["account"] = {
		["CityGuideConfig"] = {
			["model"] = "flat",
			["data"] = {
				["labelSize"] = 1,
				["showDecorPOIs"] = true,
				["tutorialSeen"] = true,
				["showMapWidget"] = true,
				["factionPOIsOnly"] = {
					[2393] = false,
				},
				["useTooltips"] = true,
				["filterByProfession"] = true,
				["cityIconSizes"] = {
					[2112] = 1,
					[2393] = 1,
					[2339] = 1,
					[2472] = 1,
					[627] = 1,
					[85] = 1,
					[84] = 1,
				},
				["condenseProfessions"] = {
					[2112] = false,
					[2339] = false,
					[2393] = true,
				},
				["enabledCities"] = {},
				["iconSize"] = 1,
				["cityLabelSizes"] = {
					[2112] = 1,
					[2393] = 1,
					[2339] = 1,
					[2472] = 1,
					[627] = 1,
					[85] = 1,
					[84] = 1,
				},
				["displayMode"] = "labels",
				["showFactionPOIs"] = true,
			},
		},
	},
	["character"] = {},
}
