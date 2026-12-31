extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## tombe_du_geant.gd — Au bout d'une allée de feux, un géant mort, assis entre ses pierres
## =============================================================================
## Rien à combattre, rien d'écrit. Quelqu'un entretient les feux ; on ne voit jamais qui.
##   VEILLE    tous les feux brûlent ;
##   SILENCE   le héros est arrivé à ses pieds : derrière lui, l'allée s'éteint, feu après feu.
##             Il ne reste que les deux du géant. Une fois le héros parti, tout est rallumé.
## Places, tailles et temps : data/lieux_vivants/tombe_du_geant.json.

const DecorDeLieu := preload("res://scripts/lieux/decor/decor_de_lieu.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const OSSEMENTS := preload("res://scripts/lieux/tombe/os.gdshader")
const VEILLE := "veille"
const SILENCE := "silence"
const LOIN := "loin"          # fin du nom de la version du géant vue de loin

var decor: DecorDeLieu
## De l'entrée vers le géant ; les siens ne s'éteignent jamais.
var allee: Array[Node3D] = []
var veilleurs: Array[Node3D] = []

var _suivant := 0.0


func _preparer() -> void:
	decor = DecorDeLieu.new()
	add_child(decor)
	decor.poser(fiche)
	for piece: Node3D in decor.pieces:
		_habiller_le_geant(piece)
	for feu: Dictionary in fiche["feux"]:
		var flamme := Flamme.poser(decor, Vector3(feu["x"], decor.sol_ici(feu["x"], feu["z"]) + float(fiche["flamme_haut_m"]), feu["z"]),
				float(fiche["flamme_taille"]), float(fiche["flamme_portee_m"]))
		(veilleurs if feu.get("au_geant", false) else allee).append(flamme)


func _entrer_dans(nouvelle: String, _avant: String) -> void:
	_suivant = 0.0
	if nouvelle == VEILLE:
		for flamme in allee:
			flamme.allumer()
		noter("l'allée est rallumée, %d feux, héros à %.0f m" % [allee.size(), distance_du_heros()])


func _vivre(delta: float) -> void:
	match etape:
		VEILLE:
			if distance_du_heros() < float(fiche["arrive_m"]):
				passer_a(SILENCE)
		SILENCE:
			_suivant -= delta
			var brulent := allee.filter(func(f: Node3D) -> bool: return f.allumee)
			if not brulent.is_empty() and _suivant <= 0.0:
				_suivant = float(fiche["eteint_tous_les_s"])
				brulent[0].eteindre(float(fiche["eteint_s"]))
				noter("un feu de l'allée s'éteint, %d encore, héros à %.0f m" % [brulent.size() - 1, distance_du_heros()])
			elif brulent.is_empty() and distance_du_heros() > float(fiche["rallume_au_dela_m"]):
				passer_a(VEILLE)


# Deux versions dans le même fichier : de près, de loin. La seconde fait toutes les ombres.
func _habiller_le_geant(piece: Node3D) -> void:
	var mailles := piece.find_children("geant*", "MeshInstance3D", true, false)
	if mailles.is_empty():
		return
	var os := ShaderMaterial.new()
	os.shader = OSSEMENTS
	os.set_shader_parameter("bruit", DecorDeLieu.bruit())
	os.set_shader_parameter("neige", float(fiche["neige_sur_lui"]))
	for maille: MeshInstance3D in mailles:
		maille.material_override = os
		if String(maille.name).ends_with(LOIN):
			var ombre := maille.duplicate() as MeshInstance3D
			ombre.name = String(maille.name) + "_ombre"
			ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			maille.add_sibling(ombre)
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			maille.visibility_range_begin = float(fiche["detail_m"])
		else:
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			maille.visibility_range_end = float(fiche["detail_m"]) + 0.5
