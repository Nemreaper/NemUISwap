local _, ns = ...
ns.Data.addons["TalentLoadoutsEx"] = {
	["account"] = {
		["TalentLoadoutEx"] = {
			["model"] = "flat",
			["data"] = {
				["Option"] = {
					["IsEnabledPvp"] = true,
					["Preset"] = {
						["PeaversTalentsData"] = {
							["mythic"] = true,
							["heroic_raid"] = true,
							["mythic_raid"] = true,
						},
						["MurlokExport"] = {
							["m+"] = true,
							["solo"] = true,
						},
						["isCombineGroups"] = false,
					},
				},
			},
			["only"] = {
				[1] = "Option",
			},
		},
	},
	["character"] = {},
}
