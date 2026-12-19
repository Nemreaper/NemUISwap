local _, ns = ...
ns.Data.addons["NemTankAlerts"] = {
	["account"] = {
		["NemTankAlertsSV"] = {
			["model"] = "ace",
			["data"] = {
				["profileName"] = "NemUI",
				["profile"] = {
					["flashStyle"] = "pulse",
					["point"] = "CENTER",
					["schemaVersion"] = 2,
					["flash"] = true,
					["combatOnly"] = true,
					["relativePoint"] = "CENTER",
					["soundChannel"] = "Master",
					["alertPaletteVersion"] = 1,
					["enabled"] = true,
					["specs"] = {
						["DruidGuardian"] = {
							["alerts"] = {
								["frenzied_regeneration_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Druid: Frenzied Regeneration",
									["color"] = {
										["r"] = 0.149,
										["g"] = 0.871,
										["b"] = 0.682,
									},
								},
								["lunar_beam_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Druid: Lunar Beam",
									["color"] = {
										["r"] = 0.6,
										["g"] = 0.69,
										["b"] = 1,
									},
								},
								["barkskin_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Druid: Barkskin",
									["color"] = {
										["r"] = 0.725,
										["g"] = 0.859,
										["b"] = 0.271,
									},
								},
								["mangle_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Druid: Mangle",
									["color"] = {
										["r"] = 0.953,
										["g"] = 0.365,
										["b"] = 0.51,
									},
								},
								["thrash_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Druid: Thrash",
									["color"] = {
										["r"] = 1,
										["g"] = 0.588,
										["b"] = 0.239,
									},
								},
								["rage_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Druid: Ironfur",
									["color"] = {
										["r"] = 1,
										["g"] = 0.49,
										["b"] = 0.04,
									},
								},
							},
						},
						["DemonHunterVengeance"] = {
							["alerts"] = {
								["fiery_brand_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Fiery Brand",
									["color"] = {
										["r"] = 1,
										["g"] = 0.302,
										["b"] = 0.502,
									},
								},
								["demon_spikes_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Demon Spikes",
									["color"] = {
										["r"] = 0.702,
										["g"] = 0.42,
										["b"] = 1,
									},
								},
								["fel_devastation_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Fel Devastation",
									["color"] = {
										["r"] = 0.4,
										["g"] = 0.941,
										["b"] = 0.302,
									},
								},
								["immolation_aura_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Immolation Aura",
									["color"] = {
										["r"] = 1,
										["g"] = 0.463,
										["b"] = 0.114,
									},
								},
								["fracture_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Fracture",
									["color"] = {
										["r"] = 0.208,
										["g"] = 0.804,
										["b"] = 0.929,
									},
								},
								["sigil_of_flame_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Sigil of Flame",
									["color"] = {
										["r"] = 1,
										["g"] = 0.878,
										["b"] = 0.302,
									},
								},
								["fury_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Soul Cleave",
									["color"] = {
										["r"] = 0.64,
										["g"] = 0.19,
										["b"] = 0.79,
									},
								},
								["felblade_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Demon Hunter: Felblade",
									["color"] = {
										["r"] = 0.353,
										["g"] = 0.549,
										["b"] = 0.98,
									},
								},
							},
						},
						["PaladinProtection"] = {
							["alerts"] = {
								["consecration_refresh"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Paladin: Consecration",
									["color"] = {
										["r"] = 1,
										["g"] = 0.541,
										["b"] = 0.149,
									},
								},
								["judgment_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Paladin: Judgment",
									["color"] = {
										["r"] = 1,
										["g"] = 0.937,
										["b"] = 0.549,
									},
								},
								["holy_armament_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Paladin: Holy Bulwark",
									["color"] = {
										["r"] = 0.8,
										["g"] = 0.839,
										["b"] = 0.902,
									},
								},
								["crusader_generator_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Paladin: Crusader Strike",
									["color"] = {
										["r"] = 0.678,
										["g"] = 0.4,
										["b"] = 0.949,
									},
								},
								["eye_of_tyr_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Paladin: Eye of Tyr",
									["color"] = {
										["r"] = 0.271,
										["g"] = 0.902,
										["b"] = 0.573,
									},
								},
								["avengers_shield_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Paladin: Avenger's Shield",
									["color"] = {
										["r"] = 0.302,
										["g"] = 0.733,
										["b"] = 1,
									},
								},
								["holy_power_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Paladin: Spend Holy Power",
									["color"] = {
										["r"] = 0.96,
										["g"] = 0.55,
										["b"] = 0.73,
									},
								},
							},
						},
						["WarriorProtection"] = {
							["alerts"] = {
								["shield_charge_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Warrior: Shield Charge",
									["color"] = {
										["r"] = 1,
										["g"] = 0.639,
										["b"] = 0.169,
									},
								},
								["shield_slam_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Warrior: Shield Slam",
									["color"] = {
										["r"] = 0.208,
										["g"] = 0.855,
										["b"] = 0.98,
									},
								},
								["demolish_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Warrior: Demolish",
									["color"] = {
										["r"] = 0.271,
										["g"] = 0.851,
										["b"] = 0.51,
									},
								},
								["shield_block_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Warrior: Shield Block",
									["color"] = {
										["r"] = 0.949,
										["g"] = 0.898,
										["b"] = 0.741,
									},
								},
								["demoralizing_shout_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Warrior: Demoralizing Shout",
									["color"] = {
										["r"] = 0.722,
										["g"] = 0.459,
										["b"] = 0.949,
									},
								},
								["thunder_clap_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Warrior: Thunder Clap",
									["color"] = {
										["r"] = 0.353,
										["g"] = 0.612,
										["b"] = 1,
									},
								},
								["rage_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Warrior: Ignore Pain",
									["color"] = {
										["r"] = 0.78,
										["g"] = 0.61,
										["b"] = 0.43,
									},
								},
							},
						},
						["DeathKnightBlood"] = {
							["alerts"] = {
								["reapers_mark_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Death Knight: Reaper's Mark",
									["color"] = {
										["r"] = 0.902,
										["g"] = 0.902,
										["b"] = 0.851,
									},
								},
								["death_and_decay_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Death Knight: Death and Decay",
									["color"] = {
										["r"] = 0.639,
										["g"] = 0.42,
										["b"] = 0.918,
									},
								},
								["rune_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Death Knight: Spend Runes",
									["color"] = {
										["r"] = 1,
										["g"] = 0.2,
										["b"] = 0.2,
									},
								},
								["consumption_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Death Knight: Consumption",
									["color"] = {
										["r"] = 0.271,
										["g"] = 0.851,
										["b"] = 0.573,
									},
								},
								["runic_power_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Death Knight: Death Strike",
									["color"] = {
										["r"] = 0.95,
										["g"] = 0.18,
										["b"] = 0.24,
									},
								},
								["blood_boil_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Death Knight: Blood Boil",
									["color"] = {
										["r"] = 1,
										["g"] = 0.541,
										["b"] = 0.149,
									},
								},
							},
						},
						["MonkBrewmaster"] = {
							["alerts"] = {
								["breath_of_fire_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Monk: Breath of Fire",
									["color"] = {
										["r"] = 1,
										["g"] = 0.459,
										["b"] = 0.22,
									},
								},
								["keg_smash_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Monk: Keg Smash",
									["color"] = {
										["r"] = 1,
										["g"] = 0.827,
										["b"] = 0.302,
									},
								},
								["blackout_kick_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Monk: Blackout Kick",
									["color"] = {
										["r"] = 0.706,
										["g"] = 0.467,
										["b"] = 1,
									},
								},
								["purifying_brew_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Monk: Purifying Brew",
									["color"] = {
										["r"] = 0.208,
										["g"] = 0.835,
										["b"] = 0.816,
									},
								},
								["expel_harm_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Monk: Expel Harm",
									["color"] = {
										["r"] = 0.384,
										["g"] = 0.89,
										["b"] = 0.435,
									},
								},
								["exploding_keg_ready"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Monk: Exploding Keg",
									["color"] = {
										["r"] = 1,
										["g"] = 0.349,
										["b"] = 0.663,
									},
								},
								["energy_cap"] = {
									["enabled"] = true,
									["soundEnabled"] = true,
									["soundName"] = "Monk: Keg Smash",
									["color"] = {
										["r"] = 0,
										["g"] = 1,
										["b"] = 0.59,
									},
								},
							},
						},
					},
					["fontOutline"] = "OUTLINE",
					["fontName"] = "Gotham Narrow Ultra",
					["fontSize"] = 25,
					["y"] = 180,
					["voiceEnabled"] = true,
					["lineSpacing"] = 30,
					["x"] = 0,
					["localeOverride"] = "auto",
					["singleAlertMode"] = true,
					["alertOffsets"] = {},
					["relativeTo"] = "UIParent",
				},
			},
		},
	},
	["character"] = {},
}
