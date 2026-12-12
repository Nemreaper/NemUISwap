local _, ns = ...
ns.Data.addons["MacroToolkit"] = {
	["account"] = {
		["MacroToolkitDB"] = {
			["model"] = "ace",
			["data"] = {
				["profileName"] = "NemUI",
				["profile"] = {
					["x"] = 456.944580078125,
					["height"] = 522.8211059570312,
					["y"] = 261.47509765625,
					["override"] = true,
					["width"] = 642.1544189453125,
				},
				["global"] = {
					["backups"] = {},
					["extra"] = {
						["1010"] = {
							["body"] = "/cancelaura Shadow Dance\n/use [combat]Shadowmeld\n/use !Stealth",
							["name"] = "Stealth",
							["texture"] = "Ability_Stealth.",
						},
						["1008"] = {
							["texture"] = 413588,
							["name"] = "Evoker",
							["body"] = "/use Thundering Onyx Cloud Serpent",
						},
						["1006"] = {
							["texture"] = "Ability_Druid_TreeofLife.",
							["name"] = "Treant Form",
							["body"] = "/use Treant Form\n/cancelaura Treant Form",
						},
						["1003"] = {
							["texture"] = "Ability_Druid_CatForm.",
							["name"] = "Cat Form",
							["body"] = "/use Cat Form\n/cancelaura Cat Form",
						},
						["1007"] = {
							["texture"] = "INV_StagForm.",
							["name"] = "Mount Form",
							["body"] = "/use Mount Form\n/cancelaura Mount Form",
						},
						["1004"] = {
							["texture"] = "Ability_Druid_TravelForm.",
							["name"] = "Travel Form",
							["body"] = "/dismount [mounted]\n/use [indoors,noform:2]Cat Form;[outdoors]Travel Form\n/cancelaura Travel Form",
						},
						["1002"] = {
							["texture"] = "Ability_Racial_BearForm.",
							["name"] = "Bear Form",
							["body"] = "/use Bear Form\n/cancelaura Bear Form",
						},
						["1001"] = {
							["texture"] = "ACHIEVEMENT_GUILDPERK_MOUNTUP.",
							["name"] = "Mount",
							["body"] = "/use Travel Form\n/run C_MountJournal.SummonByID(0)\n/use Soar\n/cancelaura Travel Form\n/dismount",
						},
						["1005"] = {
							["texture"] = "Spell_Nature_ForceOfNature.",
							["name"] = "Moonkin Form",
							["body"] = "/use Moonkin Form\n/cancelaura Moonkin Form",
						},
						["1009"] = {
							["body"] = "/cancelform",
							["name"] = "Cancel Form",
							["texture"] = 136076,
						},
						["1011"] = {
							["texture"] = "Ability_Druid_Prowl.",
							["name"] = "Prowl",
							["body"] = "/use Prowl",
						},
					},
					["ebackups"] = {},
				},
			},
		},
	},
	["character"] = {},
}
