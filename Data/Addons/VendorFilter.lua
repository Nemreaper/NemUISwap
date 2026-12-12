local _, ns = ...
ns.Data.addons["VendorFilter"] = {
	["account"] = {
		["VendorFilterDB"] = {
			["model"] = "flat",
			["data"] = {
				["countCompanionsAtLeastOne"] = true,
				["excludeCosmetics"] = false,
				["blizzShowAll"] = false,
				["showAllArmor"] = false,
				["excludeMounts"] = false,
				["excludePets"] = false,
				["resetFilterOnVendorOpen"] = true,
				["excludeDecor"] = false,
				["excludeToys"] = false,
				["hideEmptyCategories"] = true,
				["filteredAlpha"] = 0.1,
				["knownAlpha"] = 0.25,
				["hideKnownItems"] = false,
			},
			["preserve"] = {
				[1] = "lastSeenVersion",
			},
		},
	},
	["character"] = {},
}
