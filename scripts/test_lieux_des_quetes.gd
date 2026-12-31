extends SceneTree
## =============================================================================
## test_lieux_des_quetes.gd — Là où l'histoire envoie, le personnage y est-il ?
## =============================================================================
##   godot --headless --path . -s res://scripts/test_lieux_des_quetes.gd
## La vraie carte d'essai. Pour chaque étape des dix-huit quêtes qui envoie parler à quelqu'un
## (« qui ») avec un repère (« lieu »), sa vraie place sur la carte, et l'écart au repère. Les
## textes (« journal », « ou », phrases) ne nomment pas un endroit qui n'existe pas (la forge).
## Une étape dont la place est réglée ailleurs (une scène déplace le personnage) est comparée à
## ce réglage-là.

const Recit := preload("res://scripts/histoire/recit.gd")
const PRES_M := 6.0  # du repère au personnage, à plat
## Les mots d'un endroit qui n'est pas sur la carte.
const NULLE_PART := ["forge d'isaure", "sa forge", "à la forge", "la forge,", "attendent debout", "camp des morts"]
## [quête/étape] : la place que lui donne une scène (fiche ou réglage), [x, z], et pourquoi.
const AILLEURS := {
	"02_la_porte/mur": [[81.0, 9.0], "porte.gd : à l'aube, Roland quitte ses mannequins et vient vers le héros, au mur des noms"],
	"13_la_dame_du_lac/aldric": [[128.0, 108.0], "le repère est l'entrée de l'arène ; Aldric est dedans, à quelques pas"],
	"07_le_cercle_des_orages/aldric": [[128.0, 108.0], "le repère est l'entrée de l'arène ; Aldric est dedans, à quelques pas"],
}

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des lieux des quêtes : le repère et la vraie place ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()
	var monde: Node3D = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	for i in 30:
		await physics_frame
	var vus := 0
	for fiche: Dictionary in Recit.quetes():
		_lire_les_textes(fiche)
		for e: Dictionary in fiche.get("etapes", []):
			var qui := str(e.get("qui", ""))
			if qui == "" or not e.get("lieu") is Array:
				continue
			vus += 1
			_comparer(fiche, e, qui)
	_verifier(vus >= 10, "%d étapes envoient vers quelqu'un" % vus)
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _comparer(fiche: Dictionary, e: Dictionary, qui: String) -> void:
	var cle := "%s/%s" % [fiche["id"], e["id"]]
	var lieu := Vector2(float(e["lieu"][0]), float(e["lieu"][2]))
	var id_pnj := Recit.pnj_de(qui)
	var pnj := _pnj(id_pnj)
	if cle == "18_le_nord_s_endort/eau_noire":
		# le_nord_s_endort.gd la pose au bord du lac (« place_maelle » de la fiche), à l'aube.
		var pose: Array = fiche.get("reglages", {}).get("place_maelle", [])
		_verifier(pose.size() == 3 and lieu.distance_to(Vector2(pose[0], pose[2])) <= PRES_M,
			"%s : %s, repère %s, posée par la scène de la fin en %s" % [cle, qui, lieu, pose])
		return
	if cle in AILLEURS:
		var voulu: Array = AILLEURS[cle][0]
		var ecart_reglage := lieu.distance_to(Vector2(voulu[0], voulu[1]))
		var dedans := "absent" if pnj == null else "à %.1f m" % lieu.distance_to(Vector2(pnj.global_position.x, pnj.global_position.z))
		_verifier(ecart_reglage < 1.0 and pnj != null and lieu.distance_to(Vector2(pnj.global_position.x, pnj.global_position.z)) < 12.0,
			"%s : %s, repère %s (%s) ; %s : %s" % [cle, qui, lieu, e.get("ou", ""), AILLEURS[cle][1], dedans])
		return
	if pnj == null:
		_verifier(false, "%s : %s (%s) n'est pas sur la carte ; repère %s, « %s »" % [cle, qui, id_pnj, lieu, e.get("ou", "")])
		return
	var place := Vector2(pnj.global_position.x, pnj.global_position.z)
	_verifier(lieu.distance_to(place) <= PRES_M, "%s : %s en %s, repère %s, à %.1f m (« %s »)" % [
		cle, qui, place, lieu, lieu.distance_to(place), e.get("ou", "")])


func _lire_les_textes(fiche: Dictionary) -> void:
	var textes := JSON.stringify(fiche).to_lower()
	var faux := NULLE_PART.filter(func(m: String) -> bool: return m in textes)
	_verifier(faux.is_empty(), "%s : aucun endroit qui n'existe pas %s" % [fiche["id"], faux])


func _pnj(id_pnj: String) -> Node3D:
	var trouve: Node3D = null
	for n: Node in get_nodes_in_group("pnj_amicaux"):
		if n is Node3D and str(n.get("id_pnj")) == id_pnj:
			trouve = n
	return trouve


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)
