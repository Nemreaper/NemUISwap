local _, ns = ...
ns.Data.addons["VendorFilter"] = {
	["account"] = {
		["VendorFilterDB"] = {
			["model"] = "flat",
			["data"] = {
				["countCompanionsAtLeastOne"] = true,
				["excludeCosmetics"] = false,
				["excludePets"] = false,
				["blizzShowAll"] = false,
				["excludeMounts"] = false,
				["filteredAlpha"] = 0.1,
				["hideEmptyCategories"] = true,
				["excludeDecor"] = false,
				["excludeToys"] = false,
				["resetFilterOnVendorOpen"] = true,
				["showAllArmor"] = false,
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
