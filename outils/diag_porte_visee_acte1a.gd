extends SceneTree
## =============================================================================
## diag_porte_visee_acte1a.gd — Pourquoi une vague « pour la porte » n'y va pas
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/diag_porte_visee_acte1a.gd
## Rejoue « la porte visée » de test_histoire_acte1a.gd (une vague venue de 50 m devant
## chaque porte, les autres fermées), deux tours, et écrit tout : les lignes [vagues],
## [porte], [combat], ce que la vague vise, l'état des portes et où sont les ennemis, toutes
## les 5 s. Ne vérifie rien.

const Cartes := preload("res://scripts/cartes.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")

var _acte: Node
var _heros: CharacterBody3D
var _t0 := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_ligne)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	_acte = Acte.ici(carte)
	_heros = get_first_node_in_group("joueur")
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	var d = root.get_node("Histoire").deroulement
	var chateau := get_first_node_in_group("chateau_cassable")
	var horloge := Horloge.de(_acte)
	var vagues := get_first_node_in_group("vagues")
	var seule: Node = vagues.get_children().filter(func(n: Node) -> bool: return n.has_method("_cible"))[0]
	var cotes: Array = Catalogue.reglages_horloge()["vague"]["cotes"]
	for porte: Node3D in chateau.portes.values():
		print("DIAG porte %s en %s, devant %s, basis.z %s" % [porte.reglages["nom"], porte.global_position.snapped(Vector3.ONE * 0.1),
			(porte.global_position + porte.global_basis.z.normalized() * 2.6).snapped(Vector3.ONE * 0.1), porte.global_basis.z.snapped(Vector3.ONE * 0.01)])
	var suite: Array = chateau.portes.values().filter(func(p: Node) -> bool: return p.reglages["nom"] != "la grande porte")
	for tour in 1:
		for porte: Node3D in suite:
			var nom: String = porte.reglages["nom"]
			print("\nDIAG ===== tour %d : %s =====" % [tour + 1, nom])
			if horloge.en_cours() != "":
				horloge.arreter()
			d.preparer(2)
			_aller(Vector3(0, 0, 0))
			await _secondes(1.0)
			Horloge.imposee = 1
			_t0 = Engine.get_physics_frames()
			_aller(Vector3(68, 0, -2))
			await _secondes(1.5)
			var devant := porte.global_position + porte.global_basis.z.normalized() * 50.0
			cotes.append({"nom": "l'essai", "x": devant.x, "z": devant.z})
			horloge.garde("vagues")["cote"] = cotes.size() - 1
			for une: Node in chateau.portes.values():
				une.remettre({"coups": 0, "ouverte": une == porte})
			for mur: Node in chateau.murs.values():
				mur.remettre([0, 0])
			var bascule: bool = porte.basculer()
			print("DIAG basculer : %s ; portes %s ; bilan %s" % [bascule, _portes(chateau), ChateauFrappe.bilan(self)])
			var coup := false
			var t := 0.0
			while t < 60.0 and not coup:
				await _secondes(0.5)
				t += 0.5
				_etat(t, chateau, seule, vagues)
				coup = _coup
			_coup = false
			for ennemi in vagues.ennemis_vivants():
				if is_instance_valid(ennemi):
					ennemi.subir_degats(10000000)
			horloge.garde("vagues")["cote"] = 0
			cotes.pop_back()
			await _secondes(2.0)
	quit(0)


var _coup := false


func _ligne(ligne: String) -> void:
	if ligne.begins_with("[vagues]") or ligne.begins_with("[porte]") or ligne.begins_with("[combat]") \
			or ligne.begins_with("[histoire] la porte") or ligne.begins_with("[histoire] dit : roland"):
		print("DIAG %5.1f s  %s" % [(Engine.get_physics_frames() - _t0) / 60.0, ligne])
	if ligne.begins_with("[vagues] coup 1 au château"):
		_coup = true


func _etat(t: float, chateau: Node, seule: Node, vagues: Node) -> void:
	var cible: Dictionary = seule._cible_du_moment() if seule.reglages["cotes"].size() > int(seule._garde.get("cote", 0)) else {}
	var ou := []
	for ennemi in vagues.ennemis_vivants():
		if is_instance_valid(ennemi) and ennemi is Node3D:
			ou.append("%s(%.0f,%.0f)%s" % [ennemi.name.substr(0, 6), ennemi.global_position.x, ennemi.global_position.z,
				"A" if ennemi.marche != null and ennemi.marche.arrive() else ""])
	print("DIAG  t %.0f : d'elle-même vise « %s » ; porte retenue « %s », coups %s ; portes %s ; bilan %s ; présente %s ; ennemis %s" % [t, cible.get("nom", "?"),
		seule._garde.get("porte_d_abord", "-"), seule._garde.get("coups", "-"), _portes(chateau), ChateauFrappe.bilan(self), seule.presente, " ".join(ou)])


func _portes(chateau: Node) -> String:
	var dit := []
	for p: Node in chateau.portes.values():
		dit.append("%s:%s%s%d" % [p.reglages["nom"].trim_prefix("la "), "O" if p.ouverte else "F", "P" if p.est_perce() else "", p._coups])
	return " ".join(dit)


func _aller(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, 60.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y if y != null else ou.y) + 0.3, ou.z)
	_heros.velocity = Vector3.ZERO


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
