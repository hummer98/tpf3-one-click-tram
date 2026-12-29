function data()
return { 
		availability = {
			yearFrom = 0,
			yearTo = 0,
		},
		borderGroundTex = "::/infrastructure/street/shared/street_border.gtex",
		cost = 56,
		defaultWithCrosswalk = false,
		description = { 
			description = _("STREET_ENTRANCE_NEW_COUNTRY_DESC"),
			icon = "::/infrastructure/street/constructions/entrance_new_country.tga",
			name = _("STREET_ENTRANCE_NEW_COUNTRY_NAME"),
			previewIcon = "::/infrastructure/street/constructions/entrance_new_country_preview.tga",
		},
		emissions = { 
			noise = 0,
			pollution = 0,
			pollutionRadius = 0,
			radius = 0,
		},
		fillGroundTex = "::/infrastructure/street/shared/street_fill.gtex",
		laneConfigs = {
			{ 
				forward = false,
				height = 0,
				offset = -1,
				speed = 13.888889312744140625,
				transportModes = { "PERSON", "CARGO", },
				width = 2,
			},
			{ 
				forward = false,
				height = 0,
				offset = 0,
				speed = 13.888889312744140625,
				transportModes = { "CAR", "BUS", "TRUCK", "TRAM", "ELECTRIC_TRAM", },
				width = 4,
			},
			{ 
				forward = true,
				height = 0,
				offset = 0,
				speed = 13.888889312744140625,
				transportModes = { "CAR", "BUS", "TRUCK", "TRAM", "ELECTRIC_TRAM", },
				width = 4,
			},
			{ 
				forward = true,
				height = 0,
				offset = 1,
				speed = 13.888889312744140625,
				transportModes = { "PERSON", "CARGO", },
				width = 2,
			},
		},
		maintenanceCost = 9.30000019073486328125,
		menuCategory = { 
			categories = { },
		},
		modifiers = { 
			maxSpeedModifier = 0,
			noiseModifier = 0,
			pollutionModifier = 0,
		},
		priority = 20,
		roadType = "STREET",
		sidewalkFillGroundTex = "::/infrastructure/street/shared/street_sidewalk_fill.gtex",
		streetStyle = "::/infrastructure/street/country/ind_country_new.street",
		builderAudioRes = "::/gui/construction/sound/buildoze_street.builder_audio",
	}
end
