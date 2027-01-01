extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## voix_dans_l_orage.gd — Quête 7 : le gardien est tombé, le nuage reste, une voix parle
## =============================================================================
## Dans la fiche :
##   "lieu_vivant": "orages", "rayon_m": 26 : la voix ne parle qu'au héros resté dans le cercle.
##       Il s'en va, elle se tait ; il revient, elle reprend où elle s'était arrêtée.
##   "suite": [{"apres_s", "qui", "texte", "voix", "eclair": true}] : « eclair », un éclair
##       muet dans le nuage, au moment de la phrase.
##   "eclair": {"haut_m", "energie", "portee_m", "duree_s", "couleur"}
##   "fin_apres_s" : le temps du silence, après la dernière phrase.

var _lancee := false
var _silence := -1.0
var _absent := false


func _vivre(delta: float) -> void:
	var lieu := lieu_vivant(str(etape.get("lieu_vivant", "orages")))
	if lieu == null:
		return
	var dedans := distance_a(lieu.global_position) <= float(etape.get("rayon_m", 26.0))
	if not _lancee:
		if dedans:
			_lancee = true
			noter("la voix de l'orage commence")
			lancer_la_suite(etape.get("suite", []))
		return
	if dedans == _absent:
		_absent = not dedans
		noter("la voix de l'orage %s" % ("se tait : le héros est sorti du cercle" if _absent else "reprend"))
	suite_en_pause = _absent
	if suite_finie() and not _absent:
		if _silence < 0.0:
			_silence = float(etape.get("fin_apres_s", 4.0))
		_silence -= delta
		if _silence <= 0.0:
			finir("voix dans l'orage")


func _sur_phrase_dite(phrase: Dictionary) -> void:
	if phrase.get("eclair", false):
		_eclairer()


# Un éclair muet, haut dans le nuage : il n'y a plus rien à frapper.
func _eclairer() -> void:
	var lieu := lieu_vivant(str(etape.get("lieu_vivant", "orages")))
	var carte := get_tree().current_scene
	if lieu == null or carte == null:
		return
	var r: Dictionary = etape.get("eclair", {})
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(str(r.get("couleur", "c8d4ff")))
	lumiere.omni_range = float(r.get("portee_m", 60.0))
	lumiere.light_energy = 0.0
	lumiere.shadow_enabled = false
	lumiere.add_to_group(&"de_l_histoire")
	carte.add_child(lumiere)
	lumiere.global_position = lieu.global_position + Vector3.UP * float(r.get("haut_m", 24.0))
	var duree := float(r.get("duree_s", 0.5))
	var energie := float(r.get("energie", 6.0))
	var eclat := lumiere.create_tween()
	eclat.tween_property(lumiere, "light_energy", energie, duree * 0.15)
	eclat.tween_property(lumiere, "light_energy", energie * 0.2, duree * 0.2)
	eclat.tween_property(lumiere, "light_energy", energie * 0.8, duree * 0.1)
	eclat.tween_property(lumiere, "light_energy", 0.0, duree * 0.55)
	eclat.tween_callback(lumiere.queue_free)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(str(r.get("son", "foudre_echo")), lumiere.global_position)
	noter("éclair muet dans le nuage des orages")
