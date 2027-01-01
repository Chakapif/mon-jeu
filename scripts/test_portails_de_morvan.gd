extends SceneTree
## =============================================================================
## test_portails_de_morvan.gd — Quête 12 : les portes de Morvan, toujours à pied, sur la vraie carte
## =============================================================================
##   godot --headless --path . -s res://scripts/test_portails_de_morvan.gd
## La carte d'essai, sa carte des chemins prête. Le héros à dix endroits de la cour et des
## remparts, tourné vers le mur le plus proche (le pire : les portes s'ouvrent derrière Morvan,
## donc vers le mur). Morvan paraît, ses trois portes s'ouvrent (portails_de_morvan.gd). Chacune
## doit être sur un sol où le héros va à pied (pas un toit, pas le haut d'un mur), sans rien
## dans son passage. Le défaut vu par le pilote (033699) : « garlon » à 14 m de haut.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const SceneActe3 := preload("res://scripts/histoire/acte3/scene_acte3.gd")
const PortailsDeMorvan := preload("res://scripts/histoire/acte3/portails_de_morvan.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const CENTRE := Vector2(90.0, 0.0)  # le milieu du château (horloge_du_monde.json, « vague »)
## [x, z, regard en degrés depuis le nord (-z), vers la droite], et ce que c'est.
const ENDROITS := [
	[66.5, -8.0, -45.0, "la cour des marchands, vers le coin nord-ouest (le cas du pilote)"],
	[66.0, 10.0, -90.0, "la cour, contre le mur ouest"],
	[75.0, -24.0, 0.0, "la cour, contre le mur nord"],
	[90.0, 6.0, 0.0, "le milieu du château"],
	[110.0, -22.0, 45.0, "le coin nord-est"],
	[114.0, 20.0, 135.0, "le coin sud-est"],
	[80.0, 24.0, 180.0, "contre le mur sud"],
	# (108, 6), « contre le mur est », est dans la grande salle depuis que le donjon s'ouvre, à 44 m de la
	# cour : Morvan ne paraît qu'à 30 m (scenes.json, « cour_m »). À sa place, le pire qui peut arriver.
	[91.0, 0.0, 90.0, "face à la porte du donjon, au plus loin où il paraît"],
	[88.0, -10.0, 60.0, "contre le donjon"],
	[54.0, -10.0, -90.0, "dehors, au pied du rempart ouest, devant la porte"],
	[64.0, 26.0, -135.0, "le coin sud-ouest"],
]

var _nb_tests := 0
var _nb_echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des portails de Morvan, sur la carte d'essai ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	var monde: Node3D = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	for i in 10:
		await physics_frame
	var heros: CharacterBody3D = monde.find_child("Player", true, false)
	_verifier(heros != null, "le héros est sur la carte")
	if heros == null:
		_finir()
		return
	var chemins: Node = Navigation.pour(heros)
	var limite := Time.get_ticks_msec() + 150000
	while not chemins.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(chemins.est_prete(), "carte des chemins prête")
	if not chemins.est_prete():
		_finir()
		return
	var outil: Node3D = SceneActe3.new()
	outil.name = "OutilDeTest"
	root.add_child(outil)
	var reglages := SceneActe3.lire("visiteur")
	var largeur := float(reglages["portail_m"][0])
	var hauteur := float(reglages["portail_m"][1])
	for endroit: Array in ENDROITS:
		for e in get_nodes_in_group("ennemis"):
			e.queue_free()
		var pieds: Vector3 = chemins.point_praticable(Vector3(endroit[0], 0.0, endroit[1]))
		heros.global_position = pieds + Vector3.UP * 0.05
		heros.velocity = Vector3.ZERO
		for i in 8:
			await physics_frame
		var ici := heros.global_position
		var regard := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(float(endroit[2])))
		print("\n-- %s : héros en %s --" % [endroit[3], ici.snappedf(0.1)])
		# Morvan, comme visiteur.gd : devant le héros, sur un sol où l'on va à pied.
		var voulu: Vector3 = outil.au_sol(ici + regard * float(reglages.get("devant_m", 9.0)))
		var trouve: Variant = outil.place_a_pied(voulu, ici, 1.2, 2.5)
		var morvan: Vector3 = trouve if trouve != null else voulu
		_verifier(absf(morvan.y - ici.y) <= SceneActe3.MONTEE_M and chemins.mene_a(ici, morvan),
			"Morvan à pied, en %s" % morvan.snappedf(0.1))
		var dos := morvan - ici
		dos.y = 0.0
		dos = dos.normalized() if dos.length() > 0.1 else regard
		var portes: Node3D = PortailsDeMorvan.poser(root, null, morvan, dos)
		_verifier(portes.portails.size() == 3, "trois portes (%d)" % portes.portails.size())
		for portail: Dictionary in portes.portails:
			var porte: Node3D = portail["noeud"]
			var ou := porte.global_position
			var id := str(portail["fiche"]["id"])
			var a_pied: bool = chemins.mene_a(ici, ou)
			var hauteur_ok := absf(ou.y - ici.y) <= SceneActe3.MONTEE_M
			var libre: bool = outil.degage(ou, largeur, hauteur, porte.rotation.y)
			_verifier(a_pied and hauteur_ok and libre, "%s en %s : à pied %s, %.1f m plus haut que le héros, passage %s" % [
				id, ou.snappedf(0.1), "oui" if a_pied else "NON", ou.y - ici.y, "libre" if libre else "BARRÉ"])
			_verifier(not portes.entre_les_murs(ici) or portes.entre_les_murs(ou), "%s : le héros dans la cour, elle ne s'ouvre pas hors des murs" % id)
		var dans_la_cour: bool = portes.entre_les_murs(ici)
		portes.queue_free()
		await process_frame
		if dans_la_cour:
			await _toutes(ici, morvan, dos)
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] portail de") and "sol à pied" in l),
		"chaque place choisie est au journal")
	_finir()


# L'histoire finie : toutes ses portes ensemble, sauf les éteintes. Aucune n'en touche une autre, on
# entre dans celle qu'on voit ; toutes entre les murs.
func _toutes(ici: Vector3, morvan: Vector3, dos: Vector3) -> void:
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	for fiche: Dictionary in Recit.quetes(d.dossier):
		var etat: EtatQuete = joueur.quetes.enregistrer_quete(d.id_etat(fiche), fiche["etapes"].size())
		etat.commencer()
		while not etat.est_terminee():
			etat.avancer_etape()
	var portes: Node3D = PortailsDeMorvan.poser(root, d, morvan, dos)
	var voulues: int = SceneActe3.lire("visiteur")["portails"].filter(func(p: Dictionary) -> bool: return not p.get("eteint", false)).size()
	var ou: Array = portes.portails.map(func(p: Dictionary) -> Vector3: return p["noeud"].global_position)
	var pres := INF
	var lesquelles := ""
	for i in ou.size():
		for j in i:
			var loin := Vector2(ou[i].x - ou[j].x, ou[i].z - ou[j].z).length()
			if loin < pres:
				pres = loin
				lesquelles = "%s et %s" % [portes.portails[i]["fiche"]["id"], portes.portails[j]["fiche"]["id"]]
	_verifier(ou.size() == voulues and pres >= float(SceneActe3.lire("visiteur")["portail_m"][0]), "les %d ouvertes ensemble : aucune n'en touche une autre (%.1f m entre %s)" % [ou.size(), pres, lesquelles])
	_verifier(ou.all(portes.entre_les_murs), "toutes entre les murs %s" % [ou.filter(func(p: Vector3) -> bool: return not portes.entre_les_murs(p))])
	portes.queue_free()
	await process_frame
	joueur.free()


func _finir() -> void:
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)
