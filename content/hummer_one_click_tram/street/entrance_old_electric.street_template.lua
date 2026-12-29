function data()
return { 
		availability = {
			yearFrom = -1,
			yearTo = -1,
		},
		borderGroundTex = "::/infrastructure/street/shared/old_country_border.gtex",
		cost = 60,
		country = true,
		defaultWithCrosswalk = false,
		description = { 
			description = _("STREET_COUNTRY_OLD_SMALL_DESC"),
			icon = "::/infrastructure/street/country/country_old_small.tga",
			name = _("STREET_COUNTRY_OLD_SMALL_NAME"),
			previewIcon = "::/infrastructure/street/country/country_old_small_preview.tga",
		},
		emissions = { 
			noise = 0,
			pollution = 0,
			pollutionRadius = 0,
			radius = 0,
		},
		fillGroundTex = "::/infrastructure/street/shared/old_country_fill.gtex",
		laneConfigs = {
			{ 
				forward = false,
				height = 0,
				offset = -1,
				speed = 16.666667938232421875,
				transportModes = { "PERSON", "CARGO", },
				width = 2,
			},
			{ 
				forward = false,
				height = 0,
				offset = -0.5,
				speed = 16.666667938232421875,
				transportModes = { "CAR", "BUS", "TRUCK", "TRAM", "ELECTRIC_TRAM", },
				width = 5,
			},
			{ 
				forward = true,
				height = 0,
				offset = 0.5,
				speed = 16.666667938232421875,
				transportModes = { "CAR", "BUS", "TRUCK", "TRAM", "ELECTRIC_TRAM", },
				width = 5,
			},
			{ 
				forward = true,
				height = 0,
				offset = 1,
				speed = 16.666667938232421875,
				transportModes = { "PERSON", "CARGO", },
				width = 2,
			},
		},
		maintenanceCost = 10,
		menuCategory = { 
			categories = {
				{ 
					category = "roads_country",
					filterCategories = { },
					order = 430,
				},
			},
		},
		modifiers = { 
			maxSpeedModifier = 0,
			noiseModifier = 0,
			pollutionModifier = 0,
		},
		pedestrianWalkPenalty = true,
		priority = 100,
		roadType = "STREET",
		sidewalkFillGroundTex = "::/infrastructure/shared/none.gtex",
		streetStyle = "::/infrastructure/street/country/ind_country_old.street",
		builderAudioRes = "::/gui/construction/sound/buildoze_street.builder_audio",
	}
end
