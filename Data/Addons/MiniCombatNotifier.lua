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
				["EnteringCombatTextColor"] = {
					["A"] = 1,
					["R"] = 1,
					["G"] = 0.1,
					["B"] = 0.1,
				},
				["Y"] = 0,
				["X"] = 0,
				["FadeOutDuration"] = 0.5,
				["RelativePoint"] = "CENTER",
				["LeavingCombatTextColor"] = {
					["A"] = 1,
					["R"] = 0,
					["G"] = 1,
					["B"] = 0,
				},
				["FadeInDuration"] = 0.5,
				["FontSize"] = 25,
				["FontFlags"] = "OUTLINE",
			},
		},
	},
	["character"] = {},
}
