local _, ns = ...
ns.Data.addons["MinimapButtonButton"] = {
	["account"] = {
		["MinimapButtonButtonOptions"] = {
			["model"] = "flat",
			["data"] = {
				["direction"] = "leftdown",
				["scale"] = 10,
				["buttonsShown"] = false,
				["buttonScale"] = 10,
				["blacklist"] = {},
				["version"] = 7,
				["position"] = {
					[1] = "TOPRIGHT",
					[2] = "UIParent",
					[3] = "TOPRIGHT",
					[4] = -167.0831756591797,
					[5] = -115.5253677368164,
				},
				["autoClose"] = false,
				["hidecompartment"] = false,
				["whitelist"] = {
					["ZygorGuidesViewerMapIcon"] = true,
					["CodexBrowserIcon"] = true,
					["TrinketMenu_IconFrame"] = true,
				},
				["buttonsPerRow"] = 5,
			},
		},
	},
	["character"] = {},
}
