local _, ns = ...
ns.Data.addons["MiniCombatNotifier"] = {
	["account"] = {
		["MiniCombatNotifierDB"] = {
			["model"] = "flat",
			["data"] = {
				["LeavingCombatText"] = "<Leaving Combat>",
				["RelativeTo"] = "UIParent",
				["Point"] = "CENTER",
				["HoldDuration"] = 0.5,
				["FontPath"] = "Interface\\AddOns\\NemDpsAlerts\\Fonts\\GothamNarrow-Ultra.ttf",
				["EnteringCombatText"] = "<Entering Combat>",
				["Y"] = 0,
				["EnteringCombatTextColor"] = {
					["A"] = 1,
					["B"] = 0.1,
					["G"] = 0.1,
					["R"] = 1,
				},
				["X"] = 0,
				["FadeOutDuration"] = 0.5,
				["RelativePoint"] = "CENTER",
				["FontSize"] = 25,
				["FadeInDuration"] = 0.5,
				["LeavingCombatTextColor"] = {
					["A"] = 1,
					["B"] = 0,
					["G"] = 1,
					["R"] = 0,
				},
				["FontFlags"] = "OUTLINE",
			},
		},
	},
	["character"] = {},
}
