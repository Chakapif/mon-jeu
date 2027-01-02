extends RefCounted
## =============================================================================
## ambiance_matiere.gd — Ce qui, dans la lumière d'un lieu, change le programme de toutes ses matières
## =============================================================================
## Godot fabrique une version de chaque matière par genre d'ambiance : brume (aucune, de distance, l'autre), soleil dans la
## brume, reflets du ciel, halo ou réglage des couleurs, ombre du soleil en une, deux ou quatre parts
## (rasterizer_scene_gles3.cpp, spec_constant_base_flags). On relève seulement cela : ni couleurs, ni distances.
## Et par genre de lampes autour de l'objet : ronde ou projecteur, avec ou sans ombre (« lampes », quatre lettres au plus).


static func de(air: Environment, soleils: Array) -> Dictionary:
	var a := {"brume": 0, "fond": 0, "ambiante": 0, "reflets": 0, "ciel": false, "apres": false, "dans_la_brume": false, "soleil": []}
	if air != null:
		a["brume"] = 0 if not air.fog_enabled else 2 if air.fog_mode == Environment.FOG_MODE_DEPTH else 1
		a["dans_la_brume"] = air.fog_enabled and air.fog_sun_scatter > 0.001
		a["fond"] = air.background_mode
		a["ambiante"] = air.ambient_light_source
		a["reflets"] = air.reflected_light_source
		a["ciel"] = air.sky != null
		a["apres"] = air.glow_enabled or air.adjustment_enabled or air.ssao_enabled
	for soleil: DirectionalLight3D in soleils:
		if soleil.is_visible_in_tree() and soleil.light_energy > 0.0:
			a["soleil"].append([int(soleil.shadow_enabled), soleil.directional_shadow_mode, int(soleil.directional_shadow_blend_splits)])
	a["soleil"].sort()
	return a


static func environnement(a: Dictionary) -> Environment:
	var air := Environment.new()
	air.fog_enabled = int(a["brume"]) > 0
	air.fog_mode = Environment.FOG_MODE_DEPTH if int(a["brume"]) == 2 else Environment.FOG_MODE_EXPONENTIAL
	air.fog_sun_scatter = 0.5 if a["dans_la_brume"] else 0.0
	air.background_mode = int(a["fond"]) as Environment.BGMode
	air.ambient_light_source = int(a["ambiante"]) as Environment.AmbientSource
	air.reflected_light_source = int(a["reflets"]) as Environment.ReflectionSource
	if a["ciel"]:
		air.sky = Sky.new()
		air.sky.radiance_size = Sky.RADIANCE_SIZE_32
		air.sky.sky_material = ProceduralSkyMaterial.new()
	air.adjustment_enabled = a["apres"]
	return air


static func soleils(a: Dictionary) -> Array[DirectionalLight3D]:
	var liste: Array[DirectionalLight3D] = []
	for s: Array in a["soleil"]:
		var soleil := DirectionalLight3D.new()
		soleil.shadow_enabled = int(s[0]) == 1
		soleil.directional_shadow_mode = int(s[1]) as DirectionalLight3D.ShadowMode
		soleil.directional_shadow_blend_splits = int(s[2]) == 1
		soleil.rotation = Vector3(-0.6, 0.4, 0.0)
		liste.append(soleil)
	return liste


## Les lampes qui touchent [param boite] (dans le monde) : « r » ronde, « R » ronde à ombre, « p » projecteur, « P » à ombre.
static func lampes(boite: AABB, toutes: Array) -> String:
	var ici := ""
	for lampe: Light3D in toutes:
		var portee: float = lampe.omni_range if lampe is OmniLight3D else lampe.spot_range
		var centre := lampe.global_position
		if centre.distance_squared_to(centre.clamp(boite.position, boite.end)) > portee * portee:
			continue
		var lettre := ("R" if lampe.shadow_enabled else "r") if lampe is OmniLight3D else ("P" if lampe.shadow_enabled else "p")
		if not lettre in ici:
			ici += lettre
			if ici.length() == 4:
				break
	var rangees := ici.split("")
	rangees.sort()
	return "".join(rangees)


## Les quatre lampes du coin à part, éteintes.
static func lampes_du_coin() -> Dictionary:
	var coin := {}
	for lettre: String in ["r", "R", "p", "P"]:
		var lampe: Light3D = OmniLight3D.new() if lettre.to_lower() == "r" else SpotLight3D.new()
		lampe.set("omni_range" if lampe is OmniLight3D else "spot_range", 3.0)
		lampe.shadow_enabled = lettre != lettre.to_lower()
		lampe.position = Vector3(0.0, 0.3, 0.0)
		lampe.visible = false
		coin[lettre] = lampe
	return coin
