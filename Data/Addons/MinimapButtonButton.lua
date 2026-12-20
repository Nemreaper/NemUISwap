local _, ns = ...
ns.Data.addons["MinimapButtonButton"] = {
	["account"] = {
		["MinimapButtonButtonOptions"] = {
			["model"] = "flat",
			["data"] = {
				["hideLogo"] = false,
				["scale"] = 10,
				["buttonsShown"] = true,
				["blacklist"] = {},
				["buttonScale"] = 10,
				["autoClose"] = false,
				["version"] = 8,
				["position"] = {
					[1] = "TOPRIGHT",
					[3] = "TOPRIGHT",
					[4] = -176.2110443115234,
					[5] = -98.29456329345703,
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
