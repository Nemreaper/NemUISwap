local _, ns = ...
ns.Data.addons["EasyExperienceBar"] = {
	["account"] = {
		["EasyExperienceDB"] = {
			["model"] = "flat",
			["data"] = {
				["global"] = {
					["levelTimeText"] = true,
					["lockBar"] = false,
					["barHeight"] = 30,
					["fontOutline"] = "THICKOUTLINE",
					["classColour"] = false,
					["questRestedText"] = true,
					["hidePetBattle"] = false,
					["resetReload"] = false,
					["showMaxLevel"] = false,
					["bartexture"] = "Interface\\Addons\\SharedMedia\\statusbar\\Minimalist",
					["darkMode"] = false,
					["fontSize"] = 14,
					["frameStrata"] = "BACKGROUND",
					["totalPlayedText"] = false,
					["sessionTimeText"] = true,
					["font"] = "Fonts\\FRIZQT__.TTF",
					["showXpHourText"] = true,
					["hideXpBar"] = true,
					["darkColours"] = {},
					["location"] = {
						[1] = "TOP",
						[3] = "TOP",
						[4] = -6.999999523162842,
						[5] = -70.00000762939453,
					},
					["questXpBar"] = true,
					["barWidth"] = 600,
				},
			},
			["only"] = {
				[1] = "global",
			},
		},
	},
	["character"] = {},
}
