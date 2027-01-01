extends SceneTree
## =============================================================================
## test_vieux_dessins.gd — Carte d'essai : aucun ancien dessin d'attaque ne revient
## =============================================================================
##   godot --headless --path . -s res://scripts/test_vieux_dessins.gd
##
## 1. Le code : chaque script qui sait encore dessiner une zone unie, des flammes ou des
##    boules à l'ancienne est nommé ici, avec le système qui le remplace. Un nouvel appel,
##    ou un système éteint sur la carte d'essai, fait échouer.
## 2. En jeu : un éclair, un choc ou des étincelles sans nom d'effet, ou avec un nom inconnu,
##    ont leur dessin d'aujourd'hui.
## 3. La carte de jeu et Jeanzantest gardent les leurs.

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const DOSSIER := "res://scripts/"
## Script -> le système allumé qui remplace son ancien dessin. « -nom » : il ne sert que si ce
## système est allumé, et il doit être éteint. « » : un mannequin des tests, sur aucune carte.
const REMPLACES := {
	"arc_de_feu.gd": "effets_dragons",
	"boss.gd": "effets_dragons",
	"dragon_allie.gd": "effets_dragons",
	"dragon_attaques.gd": "effets_dragons",
	"dragon_combat.gd": "effets_dragons",
	"salve_meteores.gd": "effets_dragons",
	"duel_dragons/duel_dragons.gd": "effets_dragons",
	"duel_dragons/rochers_de_rage.gd": "effets_dragons",
	"gardien.gd": "zones_en_relief",
	"elephant.gd": "elephant_sauvage",
	"infernal_vue.gd": "infernal_sol_fendu",
	"meteorite_vue.gd": "signes_realistes",
	"signes_coup_annonce.gd": "effets_heros",
	"ultimes.gd": "beaux_sorts",
	"pouvoirs.gd": "-styles",
	"viseur.gd": "-styles",
	"coup_de_brute.gd": "-assauts",
	"sortie_de_terre.gd": "-assauts",
	"tir_de_vague.gd": "-assauts",
	"boss_final/ossature/sorcier_simple.gd": "",
	"boss_final/ossature/fantome_simple.gd": "",
}
## Un signe voulu, pas un ancien dessin : script -> les seules formes qu'il a le droit de prendre. Le seigneur
## draugr montre sa charge, à parer, par un fin liseré doré autour de sa course et une lueur presque éteinte.
## À regarder sur une image : ce dessin au sol n'a pas encore été validé.
const VOULUS := {"charge_parable.gd": ["couloir", "lisere"]}
## Ce qui dessine à l'ancienne : les formes d'effets_danger.gd, les boules de feu unies, et le
## ruban rouge d'arc_de_feu.gd.
const ANCIENS := "(Effets|EffetsDanger)\\.(disque|contour|cone|couloir|lisere|flammes|baiser_de_dragon|_maillage)\\(|_sphere_de_feu\\(|_matiere\\(SOL\\)"
const CARTES := {"essai": "res://scenes/essai.tscn", "": "res://scenes/main.tscn", "jeanzantest": "res://scenes/jeanzantest.tscn"}

var _echecs := 0
var _scene: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_verifier_le_code()
	await _verifier_la_carte("essai", true)
	await _verifier_la_carte("", false)
	await _verifier_la_carte("jeanzantest", false)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(vrai: bool, quoi: String) -> void:
	if not vrai:
		_echecs += 1
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])


# --- Le code ------------------------------------------------------------------------

func _verifier_le_code() -> void:
	Catalogue.choisir_reglages("essai")
	var ancien := RegEx.create_from_string(ANCIENS)
	var trouves := {}
	for chemin in _scripts(DOSSIER):
		var nom := chemin.trim_prefix(DOSSIER)
		if nom.get_file().begins_with("test_") or nom == "effets_danger.gd":
			continue
		for ligne in FileAccess.get_file_as_string(chemin).split("\n"):
			if not ligne.strip_edges().begins_with("#") and ancien.search(ligne) != null:
				trouves[nom] = true
				if VOULUS.has(nom):
					for forme in ancien.search_all(ligne):
						_verifier(forme.get_string(2) in VOULUS[nom], "%s : %s est une de ses formes voulues" % [nom, forme.get_string()])
	_verifier(trouves.size() > 10, "%d scripts savent encore dessiner à l'ancienne" % trouves.size())
	for nom: String in trouves:
		_verifier(REMPLACES.has(nom) or VOULUS.has(nom), "%s : son ancien dessin a un remplaçant connu" % nom)
	for nom: String in VOULUS:
		_verifier(trouves.has(nom) and not REMPLACES.has(nom), "%s : toujours là, sinon à retirer de VOULUS" % nom)
	for nom: String in REMPLACES:
		_verifier(trouves.has(nom), "%s : toujours là, sinon à retirer de cette liste" % nom)
		var systeme: String = REMPLACES[nom]
		if systeme != "":
			var allume := not systeme.begins_with("-")
			systeme = systeme.trim_prefix("-")
			_verifier(Catalogue.systeme_actif(systeme) == allume,
				"carte d'essai : « %s » %s, pour %s" % [systeme, "allumé" if allume else "éteint", nom])


func _scripts(dossier: String) -> PackedStringArray:
	var liste := PackedStringArray()
	for nom in DirAccess.get_files_at(dossier):
		if nom.ends_with(".gd"):
			liste.append(dossier.path_join(nom))
	for nom in DirAccess.get_directories_at(dossier):
		liste.append_array(_scripts(dossier.path_join(nom)))
	return liste


# --- En jeu ---------------------------------------------------------------------------

# [param carte] : « » pour la carte de jeu.
func _verifier_la_carte(carte: String, nouveaux: bool) -> void:
	if _scene != null:
		_scene.free()
		await process_frame
	Catalogue.choisir_reglages(carte)
	for nom in ["vagues", "tout_perdu_a_la_mort", "quete_refaite_a_la_mort"]:
		Catalogue.forcer_systeme(nom, false)
	_scene = load(CARTES[carte]).instantiate()
	root.add_child(_scene)
	for i in 30:
		await physics_frame
	_verifier((get_first_node_in_group("beaux_sorts") != null) == nouveaux,
		"%s : beaux_sorts %s" % [carte if carte != "" else "jeu", "en place" if nouveaux else "absent"])
	var ou := (_scene.get_node("Player") as Node3D).global_position + Vector3(4.0, 1.0, 0.0)
	var haut := ou + Vector3.UP * 20.0
	var essais := {
		"éclair sans nom": func() -> void: EffetsSorts.eclair(_scene, haut, ou),
		"éclair au nom inconnu": func() -> void: EffetsSorts.eclair(_scene, haut, ou, "res://oubli.tscn"),
		"choc sans nom": func() -> void: EffetsSorts.explosion(_scene, ou, 3.0),
		"choc au nom inconnu": func() -> void: EffetsSorts.explosion(_scene, ou, 3.0, "res://oubli.tscn"),
		"étincelles": func() -> void: EffetsSorts.etincelle(_scene, ou),
		"étincelles d'un bouclier": func() -> void: EffetsSorts.etincelle(_scene, ou, "metal"),
	}
	for nom: String in essais:
		var avant := _dessins()
		essais[nom].call()
		var parus := _dessins().filter(func(n: Node) -> bool: return not n in avant)
		var vieux := parus.any(func(n: Node) -> bool: return _est_ancien(n))
		_verifier(not parus.is_empty() and vieux != nouveaux, "%s, %s : %s dessin (%s)" % [carte if carte != "" else "jeu", nom,
			"l'ancien" if vieux else "le nouveau", ", ".join(parus.map(func(n: Node) -> String: return n.name))])
		await process_frame


func _dessins() -> Array:
	return _scene.get_children()


# Les nœuds d'effets_sorts.gd ; Godot numérote les doublons.
func _est_ancien(noeud: Node) -> bool:
	return String(noeud.name).rstrip("0123456789") in ["Eclair", "Explosion", "Etincelle"]
