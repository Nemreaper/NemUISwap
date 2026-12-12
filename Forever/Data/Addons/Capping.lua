local _, ns = ...
ns.Data.addons["Capping"] = {
	["account"] = {
		["CappingSettings"] = {
			["model"] = "ace",
			["data"] = {
				["profileName"] = "NemUI",
				["profile"] = {
					["barOnAlt"] = "INSTANCE_CHAT",
					["lock"] = true,
					["barOnShift"] = "INSTANCE_CHAT",
					["fill"] = true,
					["font"] = "Prototype",
					["position"] = {
						[1] = "TOPLEFT",
						[2] = "TOPLEFT",
						[4] = -32,
					},
					["outline"] = "OUTLINE",
					["width"] = 182,
					["queueBars"] = false,
					["barTexture"] = "Minimalist",
				},
			},
		},
	},
	["character"] = {},
}
