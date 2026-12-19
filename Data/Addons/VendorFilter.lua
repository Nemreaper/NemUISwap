local _, ns = ...
ns.Data.addons["VendorFilter"] = {
	["account"] = {
		["VendorFilterDB"] = {
			["model"] = "flat",
			["data"] = {
				["countCompanionsAtLeastOne"] = true,
				["excludeCosmetics"] = false,
				["filteredAlpha"] = 0.1,
				["blizzShowAll"] = false,
				["excludePets"] = false,
				["excludeMounts"] = false,
				["showAllArmor"] = false,
				["resetFilterOnVendorOpen"] = true,
				["excludeDecor"] = false,
				["excludeToys"] = false,
				["hideEmptyCategories"] = true,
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
