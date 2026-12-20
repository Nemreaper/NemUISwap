local _, ns = ...
ns.Data.addons["CityGuide"] = {
	["account"] = {
		["CityGuideConfig"] = {
			["model"] = "flat",
			["data"] = {
				["labelSize"] = 1,
				["showDecorPOIs"] = true,
				["useTooltips"] = true,
				["cityIconSizes"] = {
					[2112] = 1,
					[2393] = 1,
					[2339] = 1,
					[84] = 1,
					[85] = 1,
					[627] = 1,
					[2472] = 1,
				},
				["cityLabelSizes"] = {
					[2112] = 1,
					[2393] = 1,
					[2339] = 1,
					[84] = 1,
					[85] = 1,
					[627] = 1,
					[2472] = 1,
				},
				["showFactionPOIs"] = true,
				["iconSize"] = 1,
				["displayMode"] = "labels",
				["enabledCities"] = {},
				["condenseProfessions"] = {
					[2112] = false,
					[2339] = false,
					[2393] = true,
				},
				["filterByProfession"] = true,
				["factionPOIsOnly"] = {
					[2393] = false,
				},
				["showMapWidget"] = true,
				["tutorialSeen"] = true,
			},
		},
	},
	["character"] = {},
}
