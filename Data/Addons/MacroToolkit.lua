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
					["width"] = 640.8211059570312,
				},
				["global"] = {
					["backups"] = {},
					["extra"] = {
						["1010"] = {
							["texture"] = "Ability_Stealth.",
							["name"] = "Stealth",
							["body"] = "/cancelaura Shadow Dance\n/use [combat]Shadowmeld\n/use !Stealth",
						},
						["1008"] = {
							["body"] = "/use Thundering Onyx Cloud Serpent",
							["name"] = "Evoker",
							["texture"] = 413588,
						},
						["1006"] = {
							["body"] = "/use Treant Form\n/cancelaura Treant Form",
							["name"] = "Treant Form",
							["texture"] = "Ability_Druid_TreeofLife.",
						},
						["1003"] = {
							["body"] = "/use Cat Form\n/cancelaura Cat Form",
							["name"] = "Cat Form",
							["texture"] = "Ability_Druid_CatForm.",
						},
						["1007"] = {
							["body"] = "/use Mount Form\n/cancelaura Mount Form",
							["name"] = "Mount Form",
							["texture"] = "INV_StagForm.",
						},
						["1004"] = {
							["body"] = "/dismount [mounted]\n/use [indoors,noform:2]Cat Form;[outdoors]Travel Form\n/cancelaura Travel Form",
							["name"] = "Travel Form",
							["texture"] = "Ability_Druid_TravelForm.",
						},
						["1011"] = {
							["body"] = "/use Prowl",
							["name"] = "Prowl",
							["texture"] = "Ability_Druid_Prowl.",
						},
						["1001"] = {
							["body"] = "/use Travel Form\n/run C_MountJournal.SummonByID(0)\n/use Soar\n/cancelaura Travel Form\n/dismount",
							["name"] = "Mount",
							["texture"] = "ACHIEVEMENT_GUILDPERK_MOUNTUP.",
						},
						["1005"] = {
							["body"] = "/use Moonkin Form\n/cancelaura Moonkin Form",
							["name"] = "Moonkin Form",
							["texture"] = "Spell_Nature_ForceOfNature.",
						},
						["1009"] = {
							["texture"] = 136076,
							["name"] = "Cancel Form",
							["body"] = "/cancelform",
						},
						["1002"] = {
							["body"] = "/use Bear Form\n/cancelaura Bear Form",
							["name"] = "Bear Form",
							["texture"] = "Ability_Racial_BearForm.",
						},
					},
					["ebackups"] = {},
				},
			},
		},
	},
	["character"] = {},
}
