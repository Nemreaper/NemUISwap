local _, ns = ...
ns.Data.addons["FrameSort"] = {
	["account"] = {
		["FrameSortDB"] = {
			["model"] = "flat",
			["data"] = {
				["Options"] = {
					["AutoLeader"] = {
						["Enabled"] = true,
					},
					["Spacing"] = {
						["Party"] = {
							["Vertical"] = 0,
							["Horizontal"] = 0,
						},
						["Raid"] = {
							["Vertical"] = 0,
							["Horizontal"] = 0,
						},
						["EnemyArena"] = {
							["Vertical"] = 0,
							["Horizontal"] = 0,
						},
					},
					["Version"] = 29,
					["EnemyAssignments"] = {
						["PopupEnabled"] = false,
						["AutoCloseEnabled"] = false,
						["SpecPickerEnabled"] = false,
					},
					["Nameplates"] = {
						["EnemyFormat"] = "$framenumber",
						["FriendlyEnabled"] = false,
						["EnemyEnabled"] = false,
						["FriendlyFormat"] = "$framenumber",
					},
					["Locale"] = "",
					["Logging"] = {
						["Enabled"] = false,
					},
					["Sorting"] = {
						["Method"] = "Secure",
						["Ordering"] = {
							["Tanks"] = 1,
							["Casters"] = 3,
							["Hunters"] = 4,
							["Melee"] = 5,
							["Healers"] = 2,
						},
						["Miscellaneous"] = {
							["PlayerRoleSort"] = "None",
						},
						["Dungeon"] = {
							["PlayerSortMode"] = "Top",
							["Enabled"] = true,
							["GroupSortMode"] = "Role",
							["Reverse"] = false,
						},
						["EnemyArena"] = {
							["GroupSortMode"] = "Group",
							["Enabled"] = false,
							["Reverse"] = false,
						},
						["Raid"] = {
							["PlayerSortMode"] = "Top",
							["Enabled"] = true,
							["GroupSortMode"] = "Role",
							["Reverse"] = false,
						},
						["Arena"] = {
							["Default"] = {
								["PlayerSortMode"] = "Top",
								["Enabled"] = true,
								["GroupSortMode"] = "Group",
								["Reverse"] = false,
							},
							["Twos"] = {
								["PlayerSortMode"] = "Top",
								["Enabled"] = true,
								["GroupSortMode"] = "Group",
								["Reverse"] = false,
							},
						},
						["SpecPriority"] = {
							["Tanks"] = {
								[1] = 66,
								[2] = 73,
								[3] = 104,
								[4] = 250,
								[5] = 268,
								[6] = 581,
							},
							["Melee"] = {},
							["Hunters"] = {},
							["Casters"] = {},
							["Healers"] = {},
						},
						["World"] = {
							["PlayerSortMode"] = "Top",
							["Enabled"] = true,
							["GroupSortMode"] = "Group",
							["Reverse"] = false,
						},
					},
				},
			},
			["preserve"] = {
				[1] = "Log",
				[2] = "SpecCache",
			},
		},
	},
	["character"] = {},
}
