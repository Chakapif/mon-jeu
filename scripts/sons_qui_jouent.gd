extends Node
## =============================================================================
## sons_qui_jouent.gd — Tout lecteur de son de l'arbre, d'où qu'il vienne
## =============================================================================
## Enfant de sons.gd ; il marche aussi pendant la pause. Il suit chaque AudioStreamPlayer
## (2D et 3D) ajouté à l'arbre, qu'il passe par sons.gd ou non. Les bruitages brefs de
## sons.gd, que debug_evenements.gd ne suit pas (ils ont leur relevé d'une minute) : s'il en
## est un qui boucle, ou qui dure plus de « son_long_s » (sons.json), il est noté au journal
## à son début et à sa fin. Les autres lecteurs, debug_evenements.gd les note déjà.
## lister() : ce qui sonne en ce moment, pour la fenêtre « Quel est ce bruit ? »
## (fenetre_quel_bruit.gd) ; couper() et tout_remettre() le notent au journal : le son,
## son fichier, et qui le jouait. Un son coupé le reste, pause comprise, jusqu'à être remis.
## Les noms en clair : scripts/bdd/data/noms_des_sons.json.

const NOMS := "res://scripts/bdd/data/noms_des_sons.json"
const INTERVALLE_S := 0.5
const COUPE := &"coupe_au_bouton"

var _suivis := {}   # identifiant -> {noeud, debut_ms (-1 : muet), note}
var _coupes := {}   # identifiant -> nœud coupé, à remettre
var _noms := {}
var _attente := 0.0
var _sons: Node


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_sons = get_parent()
	var lu = JSON.parse_string(FileAccess.get_file_as_string(NOMS))
	if lu is Dictionary:
		_noms = lu.get("noms", {})
	get_tree().node_added.connect(_suivre)
	for lecteur: Node in _tous_les_lecteurs():
		_suivre(lecteur)


func _tous_les_lecteurs() -> Array[Node]:
	var racine := get_tree().root
	return racine.find_children("*", "AudioStreamPlayer", true, false) \
		+ racine.find_children("*", "AudioStreamPlayer2D", true, false) \
		+ racine.find_children("*", "AudioStreamPlayer3D", true, false)


func _suivre(noeud: Node) -> void:
	if noeud is AudioStreamPlayer or noeud is AudioStreamPlayer2D or noeud is AudioStreamPlayer3D:
		_suivis.get_or_add(noeud.get_instance_id(), {"noeud": noeud, "debut_ms": -1, "note": false})


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = INTERVALLE_S
	suivre_maintenant()


## Fait le point tout de suite (un test, la fenêtre qui s'ouvre).
func suivre_maintenant() -> void:
	var maintenant := Time.get_ticks_msec()
	var long_ms := roundi(float(_sons.reglages.get("son_long_s", 10.0)) * 1000.0) if "reglages" in _sons else 10000
	for id: int in _suivis.keys():
		var suivi: Dictionary = _suivis[id]
		var lecteur = suivi["noeud"]
		var parti: bool = not is_instance_valid(lecteur) or not lecteur.is_inside_tree()
		var sonne: bool = not parti and (lecteur.playing or _coupes.has(id))
		if _coupes.has(id) and not parti:
			lecteur.stream_paused = true  # une pause finie le relancerait
		if sonne and suivi["debut_ms"] < 0:
			suivi["debut_ms"] = maintenant
		if sonne and not suivi["note"] and _bref_de_sons(lecteur) \
				and (_en_boucle(lecteur.stream) or maintenant - suivi["debut_ms"] >= long_ms):
			suivi["note"] = true
			var d := decrire(lecteur)
			_noter("son qui dure : commence, %s (%s), %s, %s, %.0f dB%s" % [d["nom"], d["fichier"], d["origine"],
				"en boucle" if d["boucle"] else "plus de %d s" % roundi(long_ms / 1000.0), d["volume_db"],
				", à %.0f m" % d["distance"] if d["distance"] >= 0.0 else ""])
		if not sonne and suivi["debut_ms"] >= 0:
			if suivi["note"]:
				_noter("son qui dure : fini, %s, après %.1f s%s" % [suivi.get("nom", "?"), (maintenant - suivi["debut_ms"]) / 1000.0,
					" (parti de l'arbre)" if parti else ""])
			suivi["debut_ms"] = -1
			suivi["note"] = false
		if sonne and suivi["note"] and not suivi.has("nom"):
			suivi["nom"] = decrire(lecteur)["nom"]
		elif not sonne:
			suivi.erase("nom")
		if parti:
			_suivis.erase(id)
			_coupes.erase(id)


# Un des lecteurs de bruitages brefs de sons.gd (ni ses boucles, ni un son accroché).
func _bref_de_sons(lecteur: Node) -> bool:
	return lecteur.get_parent() == _sons and not ("_boucles" in _sons and lecteur in _sons._boucles.values())


## Ce qui sonne en ce moment, et ce qui est coupé : le plus ancien d'abord.
func lister() -> Array[Dictionary]:
	suivre_maintenant()
	var liste: Array[Dictionary] = []
	for id: int in _suivis:
		var suivi: Dictionary = _suivis[id]
		if suivi["debut_ms"] >= 0:
			liste.append(decrire(suivi["noeud"]))
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["depuis_s"] > b["depuis_s"])
	return liste


## Tout ce qu'on sait d'un lecteur, en mots simples.
func decrire(lecteur: Node) -> Dictionary:
	var id := lecteur.get_instance_id()
	var fichier := _fichier(lecteur.stream)
	# Seuls les lecteurs de sons.gd disent leur évènement : un autre peut jouer le même fichier.
	var evenement := str(lecteur.get_meta("evenement", ""))
	var distance := -1.0
	var trop_loin := false
	if lecteur is AudioStreamPlayer3D:
		var camera := lecteur.get_viewport().get_camera_3d()
		if camera != null:
			distance = camera.global_position.distance_to(lecteur.global_position)
			trop_loin = lecteur.max_distance > 0.0 and distance > lecteur.max_distance
	var debut: int = _suivis.get(id, {}).get("debut_ms", -1)
	return {"noeud": lecteur, "evenement": evenement, "nom": _nom(evenement, fichier, lecteur),
		"origine": _origine(lecteur), "fichier": fichier.get_file() if fichier != "" else "?",
		"depuis_s": (Time.get_ticks_msec() - debut) / 1000.0 if debut >= 0 else 0.0,
		"volume_db": lecteur.volume_db, "bus": str(lecteur.bus), "distance": distance, "trop_loin": trop_loin,
		"boucle": _en_boucle(lecteur.stream), "coupe": _coupes.has(id), "en_pause": not lecteur.can_process()}


## Coupe [param lecteur] : au journal, son nom, son fichier et qui le jouait.
func couper(lecteur: Node) -> void:
	if not is_instance_valid(lecteur):
		return
	var d := decrire(lecteur)
	# Un bruitage bref de sons.gd sert à d'autres : on l'arrête, sans rien retenir.
	if _bref_de_sons(lecteur):
		lecteur.stop()
	else:
		lecteur.set_meta(COUPE, true)
		lecteur.stream_paused = true
		_coupes[lecteur.get_instance_id()] = lecteur
	_noter("coupé au bouton : %s, fichier %s, joué par %s, depuis %.0f s, %.0f dB%s" % [d["nom"], d["fichier"], d["origine"],
		d["depuis_s"], d["volume_db"], ", à %.0f m" % d["distance"] if d["distance"] >= 0.0 else ""])


func remettre(lecteur: Node) -> void:
	if not is_instance_valid(lecteur) or not _coupes.has(lecteur.get_instance_id()):
		return
	_coupes.erase(lecteur.get_instance_id())
	lecteur.remove_meta(COUPE)
	lecteur.stream_paused = false
	_noter("remis : %s, fichier %s" % [decrire(lecteur)["nom"], _fichier(lecteur.stream).get_file()])


func tout_remettre() -> void:
	_noter("tout remettre : %d son(s) coupé(s)" % _coupes.size())
	for lecteur in _coupes.values():
		remettre(lecteur)
	_coupes.clear()


func est_coupe(lecteur: Node) -> bool:
	return is_instance_valid(lecteur) and _coupes.has(lecteur.get_instance_id())


func _nom(evenement: String, fichier: String, lecteur: Node) -> String:
	if _noms.has(evenement):
		return _noms[evenement]
	if evenement != "":
		return evenement.replace("_", " ")
	if fichier != "":
		return fichier.get_file().get_basename().replace("_", " ")
	return str(lecteur.name)


# Qui le joue : sons.gd le sait pour les siens ; sinon, le nœud qui le porte et son script.
func _origine(lecteur: Node) -> String:
	if lecteur.has_meta("qui"):
		return str(lecteur.get_meta("qui"))
	var parent := lecteur.get_parent()
	if parent == _sons:
		return "sons.gd (%s)" % ("bruitage bref" if _bref_de_sons(lecteur) else "musique et ambiance")
	var morceaux := PackedStringArray([str(parent.name) + "/" + str(lecteur.name)])
	var script: Script = parent.get_script()
	if script != null and script.resource_path != "":
		morceaux.append(script.resource_path.get_file())
	elif parent.scene_file_path != "":
		morceaux.append(parent.scene_file_path.get_file())
	elif lecteur.owner != null and lecteur.owner.scene_file_path != "":
		morceaux.append(lecteur.owner.scene_file_path.get_file())
	return ", ".join(morceaux)


func _fichier(flux: AudioStream) -> String:
	if flux == null:
		return ""
	if flux.resource_path != "":
		return flux.resource_path
	return flux.resource_name  # une copie en boucle (sons.gd) garde là son chemin


static func _en_boucle(flux: AudioStream) -> bool:
	if flux == null:
		return false
	if flux is AudioStreamWAV:
		return flux.loop_mode != AudioStreamWAV.LOOP_DISABLED
	if "loop" in flux:
		return flux.loop
	return false


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("sons", texte)
