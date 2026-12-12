local _, ns = ...
ns.Data.addons["MinimapButtonButton"] = {
	["account"] = {
		["MinimapButtonButtonOptions"] = {
			["model"] = "flat",
			["data"] = {
				["hideLogo"] = false,
				["scale"] = 10,
				["blacklist"] = {},
				["buttonsShown"] = true,
				["buttonScale"] = 10,
				["autoClose"] = false,
				["version"] = 8,
				["position"] = {
					[1] = "TOPRIGHT",
					[3] = "TOPRIGHT",
					[4] = -193.5445098876953,
					[5] = -98.29457092285156,
					[2] = "UIParent",
				},
				["direction"] = "leftdown",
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
