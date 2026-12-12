local _, ns = ...
ns.Data.addons["CooldownManagerCentered"] = {
	["account"] = {
		["CooldownManagerCenteredDB"] = {
			["model"] = "ace",
			["data"] = {
				["profileName"] = "NemUI",
				["profile"] = {
					["editMode"] = {
						["tracker1"] = {
							["borderThickness"] = 1,
							["rectangularIconsPercent"] = 0.8,
							["hideAbilitiesMode"] = "whenReady",
							["cooldownFontFlags"] = {
								["OUTLINE"] = true,
							},
							["keybindAnchor"] = "TOPRIGHT",
							["keybindOffsetX"] = -3,
							["squareIcons"] = false,
							["cooldownFontSize"] = "NIL",
							["stackFontSize"] = 14,
							["x"] = 0,
							["rectangularIcons"] = false,
							["stackOffsetX"] = -1,
							["stackFontFlags"] = {
								["OUTLINE"] = true,
							},
							["stackFontName"] = "Roboto Condensed Bold",
							["point"] = "CENTER",
							["scale"] = 1,
							["showKeybinds"] = false,
							["stackAnchor"] = "BOTTOMRIGHT",
							["iconSize"] = 50,
							["keybindFontFlags"] = {
								["OUTLINE"] = true,
							},
							["flowLimit"] = 10,
							["strata"] = "MEDIUM",
							["cooldownTextOffsetX"] = 0,
							["keybindOffsetY"] = -3,
							["cooldownFontEnabled"] = false,
							["alpha"] = 1,
							["iconPadding"] = 2,
							["keybindFontName"] = "Roboto Condensed Bold",
							["iconZoom"] = 0.3,
							["cooldownTextOffsetY"] = 0,
							["keybindFontSize"] = 10,
							["orientation"] = "Horizontal Right",
							["cooldownFontName"] = "Roboto Condensed Bold",
							["y"] = 200,
							["stackOffsetY"] = 1,
						},
						["nativeBuffIcons"] = {
							["anchor"] = {
								["y"] = 5,
								["x"] = 0,
								["to"] = "EssentialCooldownViewer",
								["relativePoint"] = "TOP",
								["point"] = "BOTTOM",
							},
						},
						["nativeEssential"] = {
							["anchor"] = {
								["y"] = 0,
								["x"] = -8,
								["to"] = "EQOLUFPlayerFrame",
								["relativePoint"] = "RIGHT",
								["point"] = "LEFT",
							},
						},
						["buffContainer1"] = {
							["strata"] = "MEDIUM",
							["point"] = "CENTER",
							["scale"] = 1,
							["alpha"] = 1,
							["iconDirection"] = "Normal",
							["y"] = -150,
							["x"] = 0,
							["orientation"] = "Horizontal",
							["iconPadding"] = 2,
							["iconSize"] = 1,
							["customAuraSpacing"] = 0,
						},
						["tracker2"] = {
							["borderThickness"] = 1,
							["rectangularIconsPercent"] = 0.8,
							["hideAbilitiesMode"] = "whenReady",
							["cooldownFontFlags"] = {
								["OUTLINE"] = true,
							},
							["keybindAnchor"] = "TOPRIGHT",
							["keybindOffsetX"] = -3,
							["squareIcons"] = false,
							["cooldownFontSize"] = "NIL",
							["stackFontSize"] = 14,
							["x"] = 0,
							["rectangularIcons"] = false,
							["stackOffsetX"] = -1,
							["stackFontFlags"] = {
								["OUTLINE"] = true,
							},
							["stackFontName"] = "Roboto Condensed Bold",
							["point"] = "CENTER",
							["scale"] = 1,
							["showKeybinds"] = false,
							["stackAnchor"] = "BOTTOMRIGHT",
							["iconSize"] = 50,
							["keybindFontFlags"] = {
								["OUTLINE"] = true,
							},
							["flowLimit"] = 10,
							["strata"] = "MEDIUM",
							["cooldownTextOffsetX"] = 0,
							["keybindOffsetY"] = -3,
							["cooldownFontEnabled"] = false,
							["alpha"] = 1,
							["iconPadding"] = 2,
							["keybindFontName"] = "Roboto Condensed Bold",
							["iconZoom"] = 0.3,
							["cooldownTextOffsetY"] = 0,
							["keybindFontSize"] = 10,
							["orientation"] = "Horizontal Right",
							["cooldownFontName"] = "Roboto Condensed Bold",
							["y"] = 200,
							["stackOffsetY"] = 1,
						},
						["nativeUtility"] = {
							["anchor"] = {
								["y"] = -45,
								["x"] = 0,
								["to"] = "EssentialCooldownViewer",
								["relativePoint"] = "BOTTOM",
								["point"] = "TOP",
							},
						},
						["tracker3"] = {
							["strata"] = "MEDIUM",
							["point"] = "CENTER",
							["hideAbilitiesMode"] = "whenReady",
							["scale"] = 1,
							["iconPadding"] = 2,
							["y"] = 200,
							["x"] = 0,
							["iconSize"] = 50,
							["flowLimit"] = 10,
							["orientation"] = "Horizontal Right",
							["alpha"] = 1,
						},
						["buffContainer2"] = {
							["strata"] = "MEDIUM",
							["point"] = "CENTER",
							["scale"] = 1,
							["alpha"] = 1,
							["iconDirection"] = "Normal",
							["y"] = -150,
							["x"] = 0,
							["orientation"] = "Horizontal",
							["iconPadding"] = 2,
							["iconSize"] = 1,
						},
						["nativeBuffBar"] = {
							["anchor"] = {
								["y"] = -10,
								["x"] = 0,
								["to"] = "EQOLUFPlayerFrame",
								["relativePoint"] = "TOP",
								["point"] = "BOTTOM",
							},
						},
					},
					["cooldownManager_stackAnchorBuffIcons_enabled"] = true,
					["cooldownManager_visibility_perViewer"] = {
						["BuffIconCooldownViewer"] = {
							["HIDE_WHEN_MOUNTED"] = true,
							["ALWAYS_HIDE_WHEN_FLYING"] = true,
							["HIDE_IN_VEHICLES"] = true,
						},
						["BuffBarCooldownViewer"] = {
							["HIDE_WHEN_MOUNTED"] = true,
							["ALWAYS_HIDE_WHEN_FLYING"] = true,
							["HIDE_IN_VEHICLES"] = true,
						},
						["EssentialCooldownViewer"] = {
							["HIDE_WHEN_MOUNTED"] = true,
							["ALWAYS_HIDE_WHEN_FLYING"] = true,
							["HIDE_IN_VEHICLES"] = true,
						},
						["CMCTracker1"] = {},
						["UtilityCooldownViewer"] = {
							["HIDE_WHEN_MOUNTED"] = true,
							["ALWAYS_HIDE_WHEN_FLYING"] = true,
							["HIDE_IN_VEHICLES"] = true,
						},
						["CMCTracker2"] = {},
					},
					["_trackerStylePerTrackerMigrated"] = true,
					["_tracker_filled_with_defaults"] = true,
					["cooldownManager_stackFontSizeBuffIcons"] = 12,
					["cooldownManager_stackAnchorUtility_enabled"] = true,
					["cooldownManager_cooldownFontSizeUtility_enabled"] = true,
					["cooldownManager_keybindFontName"] = "Roboto Condensed Bold",
					["cooldownManager_squareIcons_BuffIcons"] = true,
					["cooldownManager_cooldownFontSizeBuffIcons"] = 14,
					["cooldownManager_stackAnchorEssential_enabled"] = true,
					["cooldownManager_squareIcons_Essential"] = true,
					["cooldownManager_customSwipeColor_enabled"] = true,
					["cooldownManager_stackFontSizeEssential"] = 14,
					["cooldownManager_cooldownFontName"] = "Roboto Condensed Bold",
					["cooldownManager_stackFontSizeUtility"] = 10,
					["cooldownManager_cooldownFontSizeUtility"] = 12,
					["buffContainers"] = {
						["assignments"] = {},
						["customAuras"] = {},
						["buffEntrySettings"] = {},
						["bySpec"] = {
							[255] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[262] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[270] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[62] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
								["blizzardKeyVersion"] = 4,
							},
							[64] = {
								["assignments"] = {},
								["blizzardKeyVersion"] = 1,
								["orders"] = {},
								["count"] = 1,
							},
							[252] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[264] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[105] = {
								["assignments"] = {},
								["count"] = 1,
								["orders"] = {},
								["blizzardKeyVersion"] = 3,
							},
							[1488] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[577] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[253] = {
								["assignments"] = {},
								["blizzardKeyVersion"] = 4,
								["count"] = 1,
								["orders"] = {},
							},
							[259] = {
								["assignments"] = {},
								["orders"] = {
									["c:91850"] = 2,
									["c:105314"] = 3,
									["c:90220"] = 6,
									["c:105492"] = 5,
									["c:31054"] = 1,
									["c:91852"] = 4,
									["c:31334"] = 5,
									["c:31044"] = 7,
								},
								["count"] = 1,
								["blizzardKeyVersion"] = 4,
							},
							[65] = {
								["assignments"] = {},
								["count"] = 1,
								["orders"] = {},
								["blizzardKeyVersion"] = 4,
							},
							[268] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[73] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[1468] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[267] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[250] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[581] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[260] = {
								["assignments"] = {},
								["count"] = 1,
								["orders"] = {},
								["blizzardKeyVersion"] = 4,
							},
							[71] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[104] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[254] = {
								["assignments"] = {},
								["count"] = 1,
								["orders"] = {},
								["blizzardKeyVersion"] = 4,
							},
							[261] = {
								["assignments"] = {},
								["orders"] = {
									["c:31518"] = 2,
									["c:37083"] = 1,
									["c:197811"] = 5,
									["c:44087"] = 7,
									["c:36440"] = 6,
									["c:136690"] = 3,
									["c:193713"] = 4,
								},
								["count"] = 1,
								["blizzardKeyVersion"] = 4,
							},
							[66] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[1480] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
							[1485] = {
								["assignments"] = {},
								["orders"] = {},
								["count"] = 1,
							},
						},
						["orders"] = {},
						["enabled"] = true,
					},
					["cooldownManager_stackFontName"] = "Roboto Condensed Bold",
					["cooldownManager_cooldownFontSizeEssential"] = 16,
					["cooldownManager_cooldownFontSizeBuffIcons_enabled"] = true,
					["cooldownManager_buffBarHigherBars"] = true,
					["cooldownManager_squareIcons_BuffBar"] = true,
					["cooldownManager_centerEssential_growFromDirection"] = "BOTTOM",
					["_bug_warning_displayed"] = 20260305,
					["cooldownManager_showKeybinds_Utility"] = true,
					["cooldownManager_squareIcons_Utility"] = true,
					["_trackerStylePerTrackerMigrationVersion"] = 1,
					["cooldownManager_buffBarTexture"] = "Wglass",
					["tracker"] = {
						["camelotRacialsUpdated"] = true,
						["indexedDefaultsChecked"] = true,
						["wildcardSlotSettings"] = {
							["trinket1"] = {
								["state"] = "hidden",
								["order"] = 1,
							},
							["healthPotion"] = {
								["state"] = "hidden",
								["order"] = 4,
							},
							["combatPotion"] = {
								["state"] = "hidden",
								["order"] = 3,
							},
							["trinket2"] = {
								["state"] = "hidden",
								["order"] = 2,
							},
						},
						["spellItemSettings"] = {
							[2098] = {
								["state"] = "hidden",
								["order"] = 7,
							},
							[20554] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[30449] = {
								["state"] = "essential",
								["order"] = 4.75,
							},
							[2973] = {
								["state"] = "hidden",
							},
							[8676] = {
								["state"] = "essential",
								["order"] = 0.9,
							},
							[1259686] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1259813] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1259817] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[921] = {
								["state"] = "hidden",
							},
							[20572] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[7744] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1259823] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[20577] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1260270] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1752] = {
								["state"] = "hidden",
								["order"] = 8,
							},
							[185358] = {
								["state"] = "essential",
								["order"] = 2.5,
							},
							[315496] = {
								["state"] = "essential",
								["order"] = 0.8,
							},
							[1776] = {
								["state"] = "hidden",
							},
							[20589] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1784] = {
								["state"] = "hidden",
							},
							[1299026] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[20594] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1259718] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1757] = {
								["state"] = "hidden",
							},
							[20600] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1277933] = {
								["state"] = "essential",
								["order"] = 5.5,
							},
							[1259821] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[196819] = {
								["state"] = "essential",
								["order"] = 3.75,
							},
							[1259705] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1259416] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[20580] = {
								["state"] = "hidden",
								["order"] = 9,
							},
							[53] = {
								["state"] = "hidden",
							},
							[475] = {
								["state"] = "essential",
								["order"] = 4.5,
							},
							[20549] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[1259799] = {
								["state"] = "hidden",
								["order"] = 9,
							},
							[1259812] = {
								["state"] = "tracker1",
								["order"] = 1,
							},
							[75] = {
								["state"] = "hidden",
							},
						},
						["itemSettings"] = {
							[4536] = {
								["state"] = "hidden",
							},
							[6888] = {
								["state"] = "hidden",
							},
							[117] = {
								["state"] = "hidden",
							},
							[961] = {
								["state"] = "hidden",
							},
							[211787] = {
								["state"] = "hidden",
							},
							[7627] = {
								["state"] = "hidden",
							},
							[8048] = {
								["state"] = "hidden",
							},
							[4604] = {
								["state"] = "hidden",
							},
							[4540] = {
								["state"] = "hidden",
								["order"] = 6,
							},
							[159] = {
								["state"] = "hidden",
							},
							[5472] = {
								["state"] = "hidden",
							},
							[247846] = {
								["state"] = "hidden",
							},
							[2070] = {
								["state"] = "hidden",
							},
							[5457] = {
								["state"] = "hidden",
							},
							[5512] = {
								["state"] = "hidden",
								["order"] = 5,
							},
						},
						["showAllLearnedRanks"] = false,
						["retailRacialsUpdated"] = true,
						["showUnusable"] = false,
					},
					["cooldownManager_squareIconsBorder_BuffIcons"] = 2,
					["cooldownManager_cooldownFontSizeEssential_enabled"] = true,
					["cooldownManager_squareIconsBorder_Essential"] = 2,
					["cooldownManager_squareIconsBorder_Utility"] = 2,
					["cooldownStyleSettings"] = {
						["spellSettings"] = {
							[196912] = {
								["trackedGlowColor"] = {
									[1] = 0.6235294342041016,
									[2] = 0.003921568859368563,
									[3] = 0.7254902124404907,
								},
							},
							[360194] = {
								["trackedGlowColor"] = {
									[1] = 1,
									[2] = 0,
									[3] = 0,
								},
								["alwaysGlow"] = true,
								["barColor"] = {
									[1] = 0.5960784554481506,
									[2] = 0,
									[3] = 0.0784313753247261,
								},
							},
							[441423] = {
								["alwaysGlow"] = true,
							},
							[1329] = {
								["glowWhenSuggested"] = true,
							},
							[121471] = {
								["barColor"] = {
									[1] = 0.5490196347236633,
									[2] = 0.03529411926865578,
									[3] = 0.6823529601097107,
								},
							},
							[268877] = {
								["alwaysGlow"] = true,
								["trackedGlowColor"] = {
									[1] = 1,
									[2] = 0,
									[3] = 0.1803921610116959,
								},
							},
							[91023] = {
								["trackedGlowColor"] = {
									[1] = 0.05098039656877518,
									[2] = 0.686274528503418,
									[3] = 0.062745101749897,
								},
							},
							[457058] = {
								["alwaysGlow"] = true,
								["trackedGlowColor"] = {
									[1] = 0.7843137979507446,
									[2] = 0,
									[3] = 1,
								},
							},
							[1268932] = {
								["trackedGlowColor"] = {
									[1] = 0.1058823615312576,
									[2] = 0.9215686917304993,
									[3] = 1,
								},
							},
							[185313] = {
								["barColor"] = {
									[1] = 0,
									[2] = 0.729411780834198,
									[3] = 1,
								},
							},
							[703] = {
								["trackedGlowColor"] = {
									[1] = 1,
									[2] = 0.1176470667123795,
									[3] = 0.08235294371843338,
								},
								["alwaysGlow"] = true,
								["barColor"] = {
									[1] = 1,
									[2] = 0.3254902064800263,
									[3] = 0,
								},
							},
							[457052] = {
								["trackedGlowColor"] = {
									[1] = 0.7843137979507446,
									[2] = 0,
									[3] = 1,
								},
							},
							[426591] = {
								["barColor"] = {
									[1] = 0.3921568989753723,
									[2] = 0.07450980693101883,
									[3] = 0.6823529601097107,
								},
							},
							[381632] = {
								["barColor"] = {
									[1] = 1,
									[2] = 0,
									[3] = 0.1725490242242813,
								},
								["trackedGlowColor"] = {
									[1] = 1,
									[2] = 0,
									[3] = 0,
								},
							},
							[1943] = {
								["barColor"] = {
									[1] = 1,
									[2] = 0.3254902064800263,
									[3] = 0,
								},
							},
							[385627] = {
								["barColor"] = {
									[1] = 0,
									[2] = 0.9294118285179138,
									[3] = 1,
								},
							},
						},
					},
					["cooldownManager_showKeybinds_Essential"] = true,
					["tracker_enabled"] = true,
				},
				["global"] = {
					["autoSwitchProfile3Spec3"] = "PanzaUI",
					["lastSeenWhatsNewVersion"] = "5.0.0",
					["settingsWindow"] = {
						["recent"] = {},
					},
					["autoSwitchProfile3Spec1"] = "PanzaUI",
					["autoSwitchProfile3Spec2"] = "PanzaUI",
				},
			},
		},
	},
	["character"] = {},
}
