extends SceneTree
## =============================================================================
## test_catapulte_du_siege.gd — La catapulte de la cour lance les trois pierres sur le bélier
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_catapulte_du_siege.gd
## Le bélier à la porte, les pierres montées : chaque pierre poussée part de la catapulte et
## l'écrase ; à la troisième il est brisé. Le journal dit chaque tir. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _dit(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return morceau in l).size()


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


## Le milieu du bras, vu de la catapulte (son avant est vers -z).
func _milieu_du_bras(catapulte: Node3D) -> Vector3:
	var maille: MeshInstance3D = catapulte._bras.find_children("*", "MeshInstance3D", true, false)[0] \
		if not (catapulte._bras is MeshInstance3D) else catapulte._bras
	return catapulte.to_local(maille.global_transform * maille.get_aabb().get_center())


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	print(_nuit.aller_au_moment(PackedStringArray(["belier"])))
	var prep: Node3D = _nuit.preparatifs
	var catapulte: Node3D = prep.catapulte
	_verifier(catapulte != null and catapulte.get_node_or_null("Modele") != null, "la catapulte est dans la cour basse, en %s" % catapulte.global_position)
	_verifier(catapulte._bras != null, "son bras est trouvé (%s)" % catapulte._bras)
	_verifier(catapulte._lecteur != null and catapulte._lecteur.has_animation("tir"), "son geste « tir » est là")
	for i in 60 * 40:
		await physics_frame
		if _nuit.belier.frappe():
			break
	_verifier(_nuit.belier.frappe(), "le bélier frappe la porte")
	for bloc: Node3D in prep._pierres:
		bloc.visible = true
	var ou: Array = _nuit.reglages["preparatifs"]["pierres"]["ou"]
	var arme := _milieu_du_bras(catapulte)
	var leve := arme
	for k in 3:
		_heros.global_position = Vector3(ou[0], ou[1] + 0.1, ou[2])
		var vie: int = _nuit.belier.vie
		_verifier(prep._jeter(), "le héros pousse la pierre %d" % (k + 1))
		for i in roundi((float(_nuit.reglages["jeter_s"]) + float(_nuit.reglages["preparatifs"]["catapulte"]["vol_s"]) + 1.0) * 60.0):
			await physics_frame
			root.get_node("Joueur").personnage.restaurer_tout()
			var m := _milieu_du_bras(catapulte)
			if m.y > leve.y:
				leve = m
		_verifier(catapulte.tirs == k + 1 and _nuit.belier.vie == vie - 1, "la catapulte l'a lancée, le bélier l'a prise (%d tirs, vie %d)" % [catapulte.tirs, _nuit.belier.vie])
	_verifier(leve.y > arme.y + 0.8 and leve.z < arme.z - 0.8, "le bras armé est couché en arrière (%s) et se relève vers l'avant pour lancer (%s)" % [arme, leve])
	await _secondes(2.0)
	_verifier(_milieu_du_bras(catapulte).distance_to(arme) < 0.1, "puis on le recouche, armé")
	_verifier(_dit("la catapulte de la cour lance une pierre") == 3, "le journal dit les trois tirs")
	_verifier(_dit("le bélier est brisé") == 1, "à la troisième, il est brisé")
	print("CATAPULTE DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)
