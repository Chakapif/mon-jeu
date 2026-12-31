extends SceneTree
## =============================================================================
## test_vague_porte_droite.gd — La vague venue devant la porte de droite la frappe, dix fois
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vague_porte_droite.gd
## Sans aucune option. Sur la vraie carte d'essai, la scène « porte visée » de
## test_histoire_acte1a.gd, pour la porte de droite seule, dix fois de suite : quête 2, le
## héros dans la cour, une vague qui vient de 50 m devant la porte, les autres portes fermées.
## Chaque fois, son premier coup doit tomber sur la porte de droite en 120 s au plus. Sinon,
## on écrit où sont ses ennemis et ce qu'ils font (état, endormis ou non, au sol, leur but).
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const FOIS := 10

var _echecs := 0
var _lignes: Array[String] = []
var _heros: CharacterBody3D
var _histoire: Node
var _acte: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	_histoire = root.get_node_or_null("Histoire")
	_acte = Acte.ici(carte)
	_heros = get_first_node_in_group("joueur")
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	var d = _histoire.deroulement
	d.tout_jouer = true
	var chateau := get_first_node_in_group("chateau_cassable")
	var horloge := Horloge.de(_acte)
	var vagues := get_first_node_in_group("vagues")
	var cotes: Array = Catalogue.reglages_horloge()["vague"]["cotes"]
	var porte: Node3D = chateau.portes.values().filter(func(p: Node) -> bool: return p.reglages["nom"] == "la porte de droite")[0]
	var nom: String = porte.reglages["nom"]
	var bonnes := 0
	for fois in FOIS:
		if horloge.en_cours() != "":
			horloge.arreter()
		d.preparer(2)
		_jusqu_aux_portes(d)
		_aller(Vector3(0, 0, 0))
		await _secondes(1.0)
		Horloge.imposee = 1
		var deja := _lignes.size()
		_aller(Vector3(68, 0, -2))
		await _secondes(1.5)
		var devant := porte.global_position + porte.global_basis.z.normalized() * 50.0
		cotes.append({"nom": "l'essai", "x": devant.x, "z": devant.z})
		horloge.garde("vagues")["cote"] = cotes.size() - 1
		for une: Node in chateau.portes.values():
			une.remettre({"coups": 0, "ouverte": une == porte})
		for mur: Node in chateau.murs.values():
			mur.remettre([0, 0])
		porte.basculer()
		var coup := ""
		var t := 0.0
		while t < 120.0 and coup == "":
			await _secondes(0.5)
			t += 0.5
			for ligne: String in _lignes.slice(deja):
				if ligne.begins_with("[vagues] coup 1 au château : "):
					coup = ligne.trim_prefix("[vagues] coup 1 au château : ")
			if coup == "" and t >= 30.0 and fmod(t, 15.0) < 0.01:
				_dire_ou_ils_sont(t, vagues)
		var ok := coup == nom
		bonnes += int(ok)
		print("        %d : premier coup sur « %s » en %.0f s" % [fois + 1, coup, t])
		if not ok:
			for ligne: String in _lignes.slice(deja):
				if ligne.begins_with("[vagues]") or ligne.begins_with("[histoire] la porte") or ligne.begins_with("[porte]"):
					print("          ", ligne)
		for ennemi in vagues.ennemis_vivants():
			if is_instance_valid(ennemi):
				ennemi.subir_degats(10000000)
		horloge.garde("vagues")["cote"] = 0
		cotes.pop_back()
		await _secondes(2.0)
	Horloge.imposee = 0
	_verifier(bonnes == FOIS, "%s : frappée la première, %d fois sur %d" % [nom, bonnes, FOIS])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _dire_ou_ils_sont(t: float, vagues: Node) -> void:
	print("        à %.0f s, rien n'a frappé ; ses ennemis :" % t)
	for ennemi in vagues.ennemis_vivants():
		if not is_instance_valid(ennemi):
			continue
		var but: Variant = ennemi.marche.but() if ennemi.marche != null else null
		print("          %s en (%.1f, %.1f, %.1f), %s, %s, %s, à %.0f m du héros, but %s%s" % [ennemi.name,
			ennemi.global_position.x, ennemi.global_position.y, ennemi.global_position.z,
			ennemi.Etat.keys()[ennemi.etat], "endormi" if not ennemi.lecteur.active else "éveillé",
			"au sol" if ennemi.is_on_floor() else "en l'air", Acte.a_plat(ennemi.global_position, _heros.global_position),
			but, ", arrivé" if ennemi.marche != null and ennemi.marche.arrive() else ""])


func _aller(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, 60.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y if y != null else ou.y) + 0.3, ou.z)
	_heros.velocity = Vector3.ZERO


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


# Le tremplin, la grande porte, Gaspard, le point de talent : joués pour de bon par
# test_histoire_quete2 ; ici, ils sont faits, et les portes attendent.
func _jusqu_aux_portes(d) -> void:
	for etape: String in ["souffle", "route", "bombes", "point"]:
		d.finir_etape(etape)
