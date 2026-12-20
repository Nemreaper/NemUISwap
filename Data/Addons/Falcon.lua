local _, ns = ...
ns.Data.addons["Falcon"] = {
	["account"] = {
		["FalconAddOnDB"] = {
			["model"] = "flat",
			["data"] = {
				["Settings"] = {
					["NemPvP"] = {
						["Styles"] = {
							["Clean"] = {
								["SwapPositions"] = false,
								["Padding"] = 0,
								["SpeedHeight"] = 14,
								["ChargeHeight"] = 14,
								["Width"] = 36,
							},
						},
						["General"] = {
							["ApplySpeedBarColorsToChargeBar"] = false,
						},
						["FontSettings"] = {
							["Flags"] = "OUTLINE",
							["Name"] = "Prototype",
							["Position"] = {
								["Justify"] = "RIGHT",
							},
							["Size"] = 14,
							["Hide"] = false,
						},
						["hideWhenGroundedAndFull"] = true,
						["FrameColors"] = {
							["ShadowColor"] = {
								["a"] = 0.4,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
							["BackgroundColor"] = {
								["a"] = 1,
								["b"] = 0.2,
								["g"] = 0.2,
								["r"] = 0.2,
							},
							["InsideGlowColor"] = {
								["a"] = 0,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["BorderColor"] = {
								["a"] = 1,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
						},
						["CurrentTexture"] = {
							["Name"] = "Minimalist",
							["Texture"] = "Interface\\AddOns\\Gladius_Updated_by_sammers\\Images\\Minimalist",
						},
						["BuffSettings"] = {
							["Anchor"] = "Right",
							["Visibility"] = 1,
							["Size"] = 28,
						},
						["DefaultTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["CurrentStyle"] = "Clean",
						["Version"] = 2,
						["Position"] = {
							["y"] = -209.6667251586914,
							["x"] = 0.33331298828125,
							["point"] = "CENTER",
							["scale"] = 1,
						},
						["mutedSoundsBitfield"] = 0,
						["BarBehaviourFlags"] = 0,
						["secondWindMode"] = 1,
						["StatusBarColors"] = {
							["SecondWind"] = {
								["a"] = 1,
								["b"] = 0.65,
								["g"] = 0.45,
								["r"] = 0,
							},
							["Charge"] = {
								["a"] = 1,
								["b"] = 0.98,
								["g"] = 0.67,
								["r"] = 0,
							},
							["GroundSkimming"] = {
								["a"] = 1,
								["b"] = 0.25,
								["g"] = 0.77,
								["r"] = 0.88,
							},
							["Thrill"] = {
								["a"] = 1,
								["b"] = 0.3882,
								["g"] = 0.8118,
								["r"] = 0.549,
							},
							["LowSpeed"] = {
								["a"] = 1,
								["b"] = 0.39,
								["g"] = 0.32,
								["r"] = 0.86,
							},
						},
					},
					["NemPvE"] = {
						["FrameColors"] = {
							["ShadowColor"] = {
								["a"] = 0.4,
								["r"] = 0,
								["g"] = 0,
								["b"] = 0,
							},
							["InsideGlowColor"] = {
								["a"] = 0,
								["r"] = 1,
								["g"] = 1,
								["b"] = 1,
							},
							["BackgroundColor"] = {
								["a"] = 1,
								["r"] = 0.2,
								["g"] = 0.2,
								["b"] = 0.2,
							},
							["BorderColor"] = {
								["a"] = 1,
								["r"] = 0,
								["g"] = 0,
								["b"] = 0,
							},
						},
						["General"] = {
							["ApplySpeedBarColorsToChargeBar"] = false,
						},
						["FontSettings"] = {
							["Flags"] = "",
							["Name"] = "ARIALN",
							["Position"] = {
								["Justify"] = "RIGHT",
							},
							["Hide"] = false,
							["Size"] = 14,
						},
						["hideWhenGroundedAndFull"] = false,
						["Styles"] = {
							["Clean"] = {
								["Padding"] = 0,
								["SwapPositions"] = false,
								["SpeedHeight"] = 18,
								["ChargeHeight"] = 18,
								["Width"] = 38,
							},
						},
						["CurrentTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["BuffSettings"] = {
							["Anchor"] = "Right",
							["Visibility"] = 1,
							["Size"] = 28,
						},
						["DefaultTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["CurrentStyle"] = "Clean",
						["Version"] = 2,
						["Position"] = {
							["y"] = -174.3589324951172,
							["x"] = -0.41033935546875,
							["point"] = "CENTER",
							["scale"] = 1,
						},
						["mutedSoundsBitfield"] = 0,
						["BarBehaviourFlags"] = 0,
						["secondWindMode"] = 1,
						["StatusBarColors"] = {
							["SecondWind"] = {
								["a"] = 1,
								["r"] = 0,
								["g"] = 0.45,
								["b"] = 0.65,
							},
							["Charge"] = {
								["a"] = 1,
								["r"] = 0,
								["g"] = 0.67,
								["b"] = 0.98,
							},
							["GroundSkimming"] = {
								["a"] = 1,
								["r"] = 0.88,
								["g"] = 0.77,
								["b"] = 0.25,
							},
							["Thrill"] = {
								["a"] = 1,
								["r"] = 0.549,
								["g"] = 0.8118,
								["b"] = 0.3882,
							},
							["LowSpeed"] = {
								["a"] = 1,
								["r"] = 0.86,
								["g"] = 0.32,
								["b"] = 0.39,
							},
						},
					},
					["FalconGlobalSettings"] = {
						["Styles"] = {
							["Clean"] = {
								["SpeedHeight"] = 14,
								["SwapPositions"] = false,
								["Padding"] = 0,
								["ChargeHeight"] = 14,
								["Width"] = 36,
							},
						},
						["General"] = {
							["ApplySpeedBarColorsToChargeBar"] = false,
						},
						["FontSettings"] = {
							["Flags"] = "",
							["Name"] = "ARIALN",
							["Position"] = {
								["Justify"] = "RIGHT",
							},
							["Size"] = 14,
							["Hide"] = false,
						},
						["hideWhenGroundedAndFull"] = false,
						["FrameColors"] = {
							["ShadowColor"] = {
								["a"] = 0.4,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
							["BackgroundColor"] = {
								["a"] = 1,
								["b"] = 0.2,
								["g"] = 0.2,
								["r"] = 0.2,
							},
							["InsideGlowColor"] = {
								["a"] = 0,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["BorderColor"] = {
								["a"] = 1,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
						},
						["CurrentTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["BuffSettings"] = {
							["Anchor"] = "Right",
							["Visibility"] = 1,
							["Size"] = 28,
						},
						["DefaultTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["CurrentStyle"] = "Clean",
						["Version"] = 2,
						["Position"] = {
							["y"] = 200,
							["x"] = 0.5,
							["point"] = "BOTTOM",
							["scale"] = 1,
						},
						["mutedSoundsBitfield"] = 0,
						["BarBehaviourFlags"] = 0,
						["secondWindMode"] = 1,
						["StatusBarColors"] = {
							["SecondWind"] = {
								["a"] = 1,
								["b"] = 0.65,
								["g"] = 0.45,
								["r"] = 0,
							},
							["Charge"] = {
								["a"] = 1,
								["b"] = 0.98,
								["g"] = 0.67,
								["r"] = 0,
							},
							["GroundSkimming"] = {
								["a"] = 1,
								["b"] = 0.25,
								["g"] = 0.77,
								["r"] = 0.88,
							},
							["Thrill"] = {
								["a"] = 1,
								["b"] = 0.3882,
								["g"] = 0.8118,
								["r"] = 0.549,
							},
							["LowSpeed"] = {
								["a"] = 1,
								["b"] = 0.39,
								["g"] = 0.32,
								["r"] = 0.86,
							},
						},
					},
					["Windowed PvP"] = {
						["FrameColors"] = {
							["ShadowColor"] = {
								["a"] = 0.4,
								["r"] = 0,
								["g"] = 0,
								["b"] = 0,
							},
							["InsideGlowColor"] = {
								["a"] = 0,
								["r"] = 1,
								["g"] = 1,
								["b"] = 1,
							},
							["BackgroundColor"] = {
								["a"] = 1,
								["r"] = 0.2,
								["g"] = 0.2,
								["b"] = 0.2,
							},
							["BorderColor"] = {
								["a"] = 1,
								["r"] = 0,
								["g"] = 0,
								["b"] = 0,
							},
						},
						["General"] = {
							["ApplySpeedBarColorsToChargeBar"] = false,
						},
						["FontSettings"] = {
							["Flags"] = "OUTLINE",
							["Name"] = "Prototype",
							["Position"] = {
								["Justify"] = "RIGHT",
							},
							["Hide"] = false,
							["Size"] = 14,
						},
						["hideWhenGroundedAndFull"] = true,
						["Styles"] = {
							["Clean"] = {
								["SwapPositions"] = false,
								["SpeedHeight"] = 14,
								["Padding"] = 0,
								["ChargeHeight"] = 14,
								["Width"] = 36,
							},
						},
						["CurrentTexture"] = {
							["Name"] = "Minimalist",
							["Texture"] = "Interface\\AddOns\\Gladius_Updated_by_sammers\\Images\\Minimalist",
						},
						["BuffSettings"] = {
							["Anchor"] = "Right",
							["Visibility"] = 1,
							["Size"] = 28,
						},
						["DefaultTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["CurrentStyle"] = "Clean",
						["Version"] = 2,
						["Position"] = {
							["y"] = -209.6667251586914,
							["x"] = 0.33331298828125,
							["point"] = "CENTER",
							["scale"] = 1,
						},
						["mutedSoundsBitfield"] = 0,
						["BarBehaviourFlags"] = 0,
						["secondWindMode"] = 1,
						["StatusBarColors"] = {
							["SecondWind"] = {
								["a"] = 1,
								["r"] = 0,
								["g"] = 0.45,
								["b"] = 0.65,
							},
							["Charge"] = {
								["a"] = 1,
								["r"] = 0,
								["g"] = 0.67,
								["b"] = 0.98,
							},
							["GroundSkimming"] = {
								["a"] = 1,
								["r"] = 0.88,
								["g"] = 0.77,
								["b"] = 0.25,
							},
							["Thrill"] = {
								["a"] = 1,
								["r"] = 0.549,
								["g"] = 0.8118,
								["b"] = 0.3882,
							},
							["LowSpeed"] = {
								["a"] = 1,
								["r"] = 0.86,
								["g"] = 0.32,
								["b"] = 0.39,
							},
						},
					},
					["Modern"] = {
						["Styles"] = {
							["Clean"] = {
								["SpeedHeight"] = 14,
								["SwapPositions"] = false,
								["Padding"] = 0,
								["ChargeHeight"] = 14,
								["Width"] = 36,
							},
						},
						["General"] = {
							["ApplySpeedBarColorsToChargeBar"] = false,
						},
						["FontSettings"] = {
							["Flags"] = "",
							["Name"] = "ARIALN",
							["Position"] = {
								["Justify"] = "RIGHT",
							},
							["Size"] = 14,
							["Hide"] = false,
						},
						["hideWhenGroundedAndFull"] = false,
						["FrameColors"] = {
							["ShadowColor"] = {
								["a"] = 0.4,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
							["BackgroundColor"] = {
								["a"] = 1,
								["b"] = 0.2,
								["g"] = 0.2,
								["r"] = 0.2,
							},
							["InsideGlowColor"] = {
								["a"] = 0,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["BorderColor"] = {
								["a"] = 1,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
						},
						["CurrentTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["BuffSettings"] = {
							["Anchor"] = "Right",
							["Visibility"] = 1,
							["Size"] = 28,
						},
						["DefaultTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["CurrentStyle"] = "Clean",
						["Version"] = 2,
						["Position"] = {
							["y"] = 200,
							["x"] = 0.5,
							["point"] = "BOTTOM",
							["scale"] = 1,
						},
						["mutedSoundsBitfield"] = 0,
						["BarBehaviourFlags"] = 0,
						["secondWindMode"] = 1,
						["StatusBarColors"] = {
							["SecondWind"] = {
								["a"] = 1,
								["b"] = 0.65,
								["g"] = 0.45,
								["r"] = 0,
							},
							["Charge"] = {
								["a"] = 1,
								["b"] = 0.98,
								["g"] = 0.67,
								["r"] = 0,
							},
							["GroundSkimming"] = {
								["a"] = 1,
								["b"] = 0.25,
								["g"] = 0.77,
								["r"] = 0.88,
							},
							["Thrill"] = {
								["a"] = 1,
								["b"] = 0.3882,
								["g"] = 0.8118,
								["r"] = 0.549,
							},
							["LowSpeed"] = {
								["a"] = 1,
								["b"] = 0.39,
								["g"] = 0.32,
								["r"] = 0.86,
							},
						},
					},
					["Windowed"] = {
						["Styles"] = {
							["Clean"] = {
								["SpeedHeight"] = 14,
								["Padding"] = 0,
								["SwapPositions"] = false,
								["ChargeHeight"] = 14,
								["Width"] = 36,
							},
						},
						["General"] = {
							["ApplySpeedBarColorsToChargeBar"] = false,
						},
						["FontSettings"] = {
							["Flags"] = "",
							["Name"] = "ARIALN",
							["Position"] = {
								["Justify"] = "RIGHT",
							},
							["Size"] = 14,
							["Hide"] = false,
						},
						["hideWhenGroundedAndFull"] = false,
						["FrameColors"] = {
							["ShadowColor"] = {
								["a"] = 0.4,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
							["BackgroundColor"] = {
								["a"] = 1,
								["b"] = 0.2,
								["g"] = 0.2,
								["r"] = 0.2,
							},
							["InsideGlowColor"] = {
								["a"] = 0,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["BorderColor"] = {
								["a"] = 1,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
						},
						["CurrentTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["BuffSettings"] = {
							["Anchor"] = "Right",
							["Visibility"] = 1,
							["Size"] = 28,
						},
						["DefaultTexture"] = {
							["Name"] = "Falcon Smooth",
							["Texture"] = "Interface\\AddOns\\Falcon\\Media\\Statusbar\\FalconSmooth.tga",
						},
						["CurrentStyle"] = "Clean",
						["Version"] = 2,
						["Position"] = {
							["y"] = 200,
							["x"] = 0.5,
							["point"] = "BOTTOM",
							["scale"] = 1,
						},
						["mutedSoundsBitfield"] = 0,
						["BarBehaviourFlags"] = 0,
						["secondWindMode"] = 1,
						["StatusBarColors"] = {
							["SecondWind"] = {
								["a"] = 1,
								["b"] = 0.65,
								["g"] = 0.45,
								["r"] = 0,
							},
							["Charge"] = {
								["a"] = 1,
								["b"] = 0.98,
								["g"] = 0.67,
								["r"] = 0,
							},
							["GroundSkimming"] = {
								["a"] = 1,
								["b"] = 0.25,
								["g"] = 0.77,
								["r"] = 0.88,
							},
							["Thrill"] = {
								["a"] = 1,
								["b"] = 0.3882,
								["g"] = 0.8118,
								["r"] = 0.549,
							},
							["LowSpeed"] = {
								["a"] = 1,
								["b"] = 0.39,
								["g"] = 0.32,
								["r"] = 0.86,
							},
						},
					},
				},
				["FalconGlobalSettingsEnabled"] = false,
			},
		},
	},
	["character"] = {},
}
