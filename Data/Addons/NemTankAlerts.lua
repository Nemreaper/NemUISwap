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
					["muteReadyOnPull"] = true,
					["soundChannel"] = "Master",
					["alertPaletteVersion"] = 2,
					["enabled"] = true,
					["specs"] = {
						["DruidGuardian"] = {
							["alerts"] = {
								["rage_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.04,
										["g"] = 0.49,
										["r"] = 1,
									},
									["soundName"] = "Druid: Ironfur",
									["soundEnabled"] = true,
								},
								["frenzied_regeneration_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.682,
										["g"] = 0.871,
										["r"] = 0.149,
									},
									["soundName"] = "Druid: Frenzied Regeneration",
									["soundEnabled"] = true,
								},
								["thrash_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.239,
										["g"] = 0.588,
										["r"] = 1,
									},
									["soundName"] = "Druid: Thrash",
									["soundEnabled"] = true,
								},
								["sundering_roar_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.271,
										["g"] = 0.722,
										["r"] = 0.949,
									},
									["soundName"] = "Druid: Sundering Roar",
									["soundEnabled"] = true,
								},
								["barkskin_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.271,
										["g"] = 0.859,
										["r"] = 0.725,
									},
									["soundName"] = "Druid: Barkskin",
									["soundEnabled"] = true,
								},
								["bristling_fur_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.949,
										["g"] = 0.8,
										["r"] = 0.349,
									},
									["soundName"] = "Druid: Bristling Fur",
									["soundEnabled"] = true,
								},
								["mangle_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.51,
										["g"] = 0.365,
										["r"] = 0.953,
									},
									["soundName"] = "Druid: Mangle",
									["soundEnabled"] = true,
								},
								["lunar_beam_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 1,
										["g"] = 0.69,
										["r"] = 0.6,
									},
									["soundName"] = "Druid: Lunar Beam",
									["soundEnabled"] = true,
								},
							},
						},
						["DemonHunterVengeance"] = {
							["alerts"] = {
								["fiery_brand_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.502,
										["g"] = 0.302,
										["r"] = 1,
									},
									["soundName"] = "Demon Hunter: Fiery Brand",
									["soundEnabled"] = true,
								},
								["fel_devastation_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.302,
										["g"] = 0.941,
										["r"] = 0.4,
									},
									["soundName"] = "Demon Hunter: Fel Devastation",
									["soundEnabled"] = true,
								},
								["soul_carver_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.251,
										["g"] = 0.878,
										["r"] = 0.612,
									},
									["soundName"] = "Demon Hunter: Soul Carver",
									["soundEnabled"] = true,
								},
								["fracture_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.929,
										["g"] = 0.804,
										["r"] = 0.208,
									},
									["soundName"] = "Demon Hunter: Fracture",
									["soundEnabled"] = true,
								},
								["fury_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.79,
										["g"] = 0.19,
										["r"] = 0.64,
									},
									["soundName"] = "Demon Hunter: Soul Cleave",
									["soundEnabled"] = true,
								},
								["reavers_glaive_proc"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 1,
										["g"] = 0.349,
										["r"] = 0.878,
									},
									["soundName"] = "Demon Hunter: Reaver's Glaive",
									["soundEnabled"] = true,
								},
								["sigil_of_spite_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.8,
										["g"] = 0.349,
										["r"] = 0.902,
									},
									["soundName"] = "Demon Hunter: Sigil of Spite",
									["soundEnabled"] = true,
								},
								["immolation_aura_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.114,
										["g"] = 0.463,
										["r"] = 1,
									},
									["soundName"] = "Demon Hunter: Immolation Aura",
									["soundEnabled"] = true,
								},
								["demon_spikes_cap"] = {
									["enabled"] = true,
									["color"] = {
										["r"] = 0.761,
										["g"] = 0.522,
										["b"] = 1,
									},
									["soundName"] = "Demon Hunter: Demon Spikes",
									["soundEnabled"] = true,
								},
								["felblade_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.98,
										["g"] = 0.549,
										["r"] = 0.353,
									},
									["soundName"] = "Demon Hunter: Felblade",
									["soundEnabled"] = true,
								},
								["sigil_of_flame_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.302,
										["g"] = 0.878,
										["r"] = 1,
									},
									["soundName"] = "Demon Hunter: Sigil of Flame",
									["soundEnabled"] = true,
								},
							},
						},
						["PaladinProtection"] = {
							["alerts"] = {
								["consecration_refresh"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.149,
										["g"] = 0.541,
										["r"] = 1,
									},
									["soundName"] = "Paladin: Consecration",
									["soundEnabled"] = true,
								},
								["divine_toll_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.573,
										["g"] = 0.902,
										["r"] = 0.271,
									},
									["soundName"] = "Paladin: Divine Toll",
									["soundEnabled"] = true,
								},
								["judgment_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.549,
										["g"] = 0.937,
										["r"] = 1,
									},
									["soundName"] = "Paladin: Judgment",
									["soundEnabled"] = true,
								},
								["avengers_shield_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 1,
										["g"] = 0.733,
										["r"] = 0.302,
									},
									["soundName"] = "Paladin: Avenger's Shield",
									["soundEnabled"] = true,
								},
								["crusader_generator_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.949,
										["g"] = 0.4,
										["r"] = 0.678,
									},
									["soundName"] = "Paladin: Crusader Strike",
									["soundEnabled"] = true,
								},
								["eye_of_tyr_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.573,
										["g"] = 0.902,
										["r"] = 0.271,
									},
									["soundName"] = "Paladin: Eye of Tyr",
									["soundEnabled"] = true,
								},
								["holy_armament_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.902,
										["g"] = 0.839,
										["r"] = 0.8,
									},
									["soundName"] = "Paladin: Holy Bulwark",
									["soundEnabled"] = true,
								},
								["holy_power_cap"] = {
									["enabled"] = true,
									["belowMax"] = 0,
									["soundName"] = "Paladin: Spend Holy Power",
									["color"] = {
										["b"] = 0.73,
										["g"] = 0.55,
										["r"] = 0.96,
									},
									["soundEnabled"] = true,
								},
							},
						},
						["WarriorProtection"] = {
							["alerts"] = {
								["shield_charge_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.169,
										["g"] = 0.639,
										["r"] = 1,
									},
									["soundName"] = "Warrior: Shield Charge",
									["soundEnabled"] = true,
								},
								["rage_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.43,
										["g"] = 0.61,
										["r"] = 0.78,
									},
									["soundName"] = "Warrior: Ignore Pain",
									["soundEnabled"] = true,
								},
								["shield_slam_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.98,
										["g"] = 0.855,
										["r"] = 0.208,
									},
									["soundName"] = "Warrior: Shield Slam",
									["soundEnabled"] = true,
								},
								["thunder_clap_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 1,
										["g"] = 0.612,
										["r"] = 0.353,
									},
									["soundName"] = "Warrior: Thunder Clap",
									["soundEnabled"] = true,
								},
								["shield_block_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.741,
										["g"] = 0.898,
										["r"] = 0.949,
									},
									["soundName"] = "Warrior: Shield Block",
									["soundEnabled"] = true,
								},
								["demolish_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.51,
										["g"] = 0.851,
										["r"] = 0.271,
									},
									["soundName"] = "Warrior: Demolish",
									["soundEnabled"] = true,
								},
								["demoralizing_shout_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.949,
										["g"] = 0.459,
										["r"] = 0.722,
									},
									["soundName"] = "Warrior: Demoralizing Shout",
									["soundEnabled"] = true,
								},
								["spell_reflection_ready"] = {
									["enabled"] = false,
									["color"] = {
										["b"] = 1,
										["g"] = 0.851,
										["r"] = 0.451,
									},
									["soundName"] = "Warrior: Spell Reflection",
									["soundEnabled"] = true,
								},
							},
						},
						["DeathKnightBlood"] = {
							["alerts"] = {
								["reapers_mark_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.851,
										["g"] = 0.902,
										["r"] = 0.902,
									},
									["soundName"] = "Death Knight: Reaper's Mark",
									["soundEnabled"] = true,
								},
								["blood_boil_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.149,
										["g"] = 0.541,
										["r"] = 1,
									},
									["soundName"] = "Death Knight: Blood Boil",
									["soundEnabled"] = true,
								},
								["consumption_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.573,
										["g"] = 0.851,
										["r"] = 0.271,
									},
									["soundName"] = "Death Knight: Consumption",
									["soundEnabled"] = true,
								},
								["rune_cap"] = {
									["enabled"] = true,
									["belowMax"] = 1,
									["soundName"] = "Death Knight: Spend Runes",
									["color"] = {
										["r"] = 1,
										["g"] = 0.302,
										["b"] = 0.302,
									},
									["soundEnabled"] = true,
								},
								["runic_power_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.24,
										["g"] = 0.18,
										["r"] = 0.95,
									},
									["soundName"] = "Death Knight: Death Strike",
									["soundEnabled"] = true,
								},
								["death_and_decay_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.918,
										["g"] = 0.42,
										["r"] = 0.639,
									},
									["soundName"] = "Death Knight: Death and Decay",
									["soundEnabled"] = true,
								},
								["anti_magic_shell_ready"] = {
									["enabled"] = false,
									["color"] = {
										["b"] = 0.451,
										["g"] = 0.949,
										["r"] = 0.271,
									},
									["soundName"] = "Death Knight: Anti-Magic Shell",
									["soundEnabled"] = true,
								},
							},
						},
						["MonkBrewmaster"] = {
							["alerts"] = {
								["breath_of_fire_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.22,
										["g"] = 0.459,
										["r"] = 1,
									},
									["soundName"] = "Monk: Breath of Fire",
									["soundEnabled"] = true,
								},
								["energy_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.59,
										["g"] = 1,
										["r"] = 0,
									},
									["soundName"] = "Monk: Keg Smash",
									["soundEnabled"] = true,
								},
								["blackout_kick_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 1,
										["g"] = 0.467,
										["r"] = 0.706,
									},
									["soundName"] = "Monk: Blackout Kick",
									["soundEnabled"] = true,
								},
								["purifying_brew_cap"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.816,
										["g"] = 0.835,
										["r"] = 0.208,
									},
									["soundName"] = "Monk: Purifying Brew",
									["soundEnabled"] = true,
								},
								["expel_harm_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.435,
										["g"] = 0.89,
										["r"] = 0.384,
									},
									["soundName"] = "Monk: Expel Harm",
									["soundEnabled"] = true,
								},
								["exploding_keg_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.663,
										["g"] = 0.349,
										["r"] = 1,
									},
									["soundName"] = "Monk: Exploding Keg",
									["soundEnabled"] = true,
								},
								["keg_smash_ready"] = {
									["enabled"] = true,
									["color"] = {
										["b"] = 0.302,
										["g"] = 0.827,
										["r"] = 1,
									},
									["soundName"] = "Monk: Keg Smash",
									["soundEnabled"] = true,
								},
							},
						},
					},
					["relativeTo"] = "UIParent",
					["muteVoiceInSoloWorld"] = false,
					["disableInTown"] = false,
					["fontName"] = "Gotham Narrow Ultra",
					["alertOffsets"] = {},
					["y"] = 180,
					["voiceEnabled"] = true,
					["lineSpacing"] = 30,
					["singleAlertMode"] = true,
					["localeOverride"] = "auto",
					["x"] = 0,
					["fontSize"] = 25,
					["fontOutline"] = "OUTLINE",
				},
			},
		},
	},
	["character"] = {},
}
