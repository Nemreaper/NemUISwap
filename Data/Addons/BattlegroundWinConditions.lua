local _, ns = ...
ns.Data.addons["BattlegroundWinConditions"] = {
	["account"] = {
		["BattlegroundWinConditionsDB"] = {
			["model"] = "flat",
			["data"] = {
				["global"] = {
					["general"] = {
						["info"] = false,
						["lock"] = true,
						["infogroup"] = {
							["infofontsize"] = 12,
							["infobg"] = false,
							["infotextcolor"] = {
								["a"] = 1,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["infobgcolor"] = {
								["a"] = 0.5,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
							["infofont"] = "Prototype",
						},
						["test"] = false,
						["banner"] = false,
						["bannergroup"] = {
							["wintextcolor"] = {
								["a"] = 1,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["tiebgcolor"] = {
								["a"] = 1,
								["b"] = 0,
								["g"] = 0,
								["r"] = 0,
							},
							["winbgcolor"] = {
								["a"] = 1,
								["b"] = 0.1411764705882353,
								["g"] = 0.4941176470588236,
								["r"] = 0.1411764705882353,
							},
							["bannerfont"] = "Prototype",
							["resettextcolor"] = {
								["a"] = 1,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["losetextcolor"] = {
								["a"] = 1,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["resetbgcolor"] = {
								["a"] = 1,
								["b"] = 0.4666666666666667,
								["g"] = 0.4666666666666667,
								["r"] = 0.4666666666666667,
							},
							["tietextcolor"] = {
								["a"] = 1,
								["b"] = 1,
								["g"] = 1,
								["r"] = 1,
							},
							["bannerscale"] = 1.04,
							["losebgcolor"] = {
								["a"] = 1,
								["b"] = 0.1843137254901961,
								["g"] = 0.1333333333333333,
								["r"] = 0.6862745098039216,
							},
						},
					},
					["position"] = {
						[1] = "TOPLEFT",
						[2] = "TOPLEFT",
						[3] = 3.555540561676025,
						[4] = -154.2219848632813,
					},
					["maps"] = {
						["silvershardmines"] = {
							["enabled"] = false,
						},
						["arathibasin"] = {
							["enabled"] = true,
						},
						["warsonggulch"] = {
							["enabled"] = true,
							["showdebuffinfo"] = true,
						},
						["templeofkotmogu"] = {
							["showbuffinfo"] = true,
							["enabled"] = true,
							["showorbinfo"] = true,
						},
						["deephaulravine"] = {
							["enabled"] = false,
						},
						["deepwindgorge"] = {
							["enabled"] = true,
						},
						["twinpeaks"] = {
							["enabled"] = true,
							["showdebuffinfo"] = true,
						},
						["thebattleforgilneas"] = {
							["enabled"] = true,
						},
						["eyeofthestorm"] = {
							["showflaginfo"] = true,
							["showflagvalue"] = true,
							["enabled"] = true,
						},
					},
					["debug"] = false,
				},
			},
			["preserve"] = {
				[1] = "global.hordeLockedTimers",
				[2] = "global.hordeTimers",
				[3] = "global.allyTimers",
				[4] = "global.allyLockedTimers",
				[5] = "global.lastFlagCapBy",
				[6] = "global.lastScoreTickTime",
			},
		},
	},
	["character"] = {},
}
