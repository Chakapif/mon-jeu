extends Node
## =============================================================================
## debug_historique.gd — Une fiche par ennemi, avec toute son histoire
## =============================================================================
## Module de debug.gd (--debug). Écrit mobs_<date>.jsonl à côté du fichier de
## partie : une ligne JSON par ennemi, une seule, avec le même identifiant
## (Debug.id_de). Un ennemi réapparu est un autre ennemi : une autre fiche.
##
## Une fiche s'écrit quand le corps disparaît. Celles des vivants attendent en
## mémoire (sorti de la bulle, un ennemi peut revenir) et s'écrivent quand la
## carte se ferme.
##
## Rien à chaque image : des signaux, et Debug.raconter() / annoncer_attaque().
## Réglage "historique_ennemis" (data/reglages.json), 0 = éteint.
## Le jeu ne relit jamais ce fichier. Lecture : outils/lire_partie.py mob 37
##
## Du JSON plutôt qu'une vraie base (godot-sqlite) : elle ajouterait une
## bibliothèque à livrer pour chaque système, pour un fichier que seul un outil
## à part relit.

const Butin := preload("res://scripts/butin.gd")

const ETAPES_MAX := 200
const PREMIERES := 20  # toujours gardées ; ensuite, seulement les dernières
const SUITE_S := 0.2   # la même attaque, reprise plus tôt : le feu, qui frappe à chaque image


class Fiche:
	var donnees: Dictionary    # ce qui sera écrit
	var dernieres: Array = []  # la fin de l'histoire, au-delà des premières
	var noeud := 0             # identifiant d'instance
	var vie := 0
	var ici := Vector3.ZERO
	var image := -1            # celle de la dernière étape
	var sortie := {}           # retiré de la carte : l'étape à écrire s'il revient
	var image_sortie := -1


var chemin := ""              ## le fichier, "" tant que rien n'est écrit
var _fiches := {}             # identifiant de l'ennemi -> Fiche
var _fichier: FileAccess
var _ferme := false
var _attaquant := ""          # celui dont le coup tombe en ce moment
var _image_de_l_attaque := -1
var _pv_du_joueur := 0

@onready var _debug: Node = get_node("/root/Debug")


func _exit_tree() -> void:
	fermer()


# --- La vie d'une fiche ----------------------------------------------------------

## Appelé par debug_ennemis.gd quand un ennemi entre en jeu.
func ouvrir(ennemi: Node3D, origine: String, arme: String) -> void:
	if _ferme or Catalogue.reglage("historique_ennemis") <= 0.0:
		return
	var id: String = _debug.id_de(ennemi)
	var fiche := Fiche.new()
	fiche.ici = ennemi.global_position
	fiche.donnees = {"id": id, "sorte": id.get_slice("#", 0), "partie": _partie(),
		"carte": get_node("/root/Sauvegarde").carte, "origine": origine,
		"apparu": _quand_et_ou(fiche.ici), "vie": ennemi.personnage.obtenir_pv(), "arme": arme,
		"histoire": [], "etapes_coupees": 0, "mort": null, "butin": null, "fin": ""}
	_fiches[id] = fiche
	_suivre(ennemi, id)
	if ennemi.has_signal("etat_change") and ennemi.etat != ennemi.Etat.REPOS:
		_sur_etat(ennemi.Etat.REPOS, ennemi.etat, ennemi)  # dès sa première image
	var scene := get_tree().current_scene
	if scene != null and not scene.tree_exited.is_connected(_ecrire_les_restes):
		scene.tree_exited.connect(_ecrire_les_restes)


## Sorti de la bulle puis revenu : la même fiche continue.
func revenir(ennemi: Node3D) -> void:
	var id: String = _debug.id_de(ennemi)
	if _fiches.has(id) and not _fiches[id].sortie.is_empty():
		_poser(_fiches[id], _fiches[id].sortie)
		_fiches[id].sortie = {}
		_suivre(ennemi, id)
		raconter(ennemi, "revient")


func _suivre(ennemi: Node3D, id: String) -> void:
	var fiche: Fiche = _fiches[id]
	fiche.noeud = ennemi.get_instance_id()
	fiche.vie = ennemi.personnage.obtenir_pv()
	ennemi.tree_exiting.connect(_sortir.bind(id))
	if ennemi.has_signal("etat_change"):
		ennemi.etat_change.connect(_sur_etat.bind(ennemi))
	# Un tireur touche plus tard : c'est son projectile qui annonce l'attaque.
	if ennemi.has_signal("coup_donne") and ennemi.attaque.is_empty():
		ennemi.coup_donne.connect(annoncer_attaque.bind(ennemi, "coup"))


## Appelé par debug_ennemis.gd à la vraie mort, une seule fois.
func mourir(ennemi: Node3D, par: String) -> void:
	var fiche := _fiche(ennemi)
	if fiche != null:
		fiche.donnees["mort"] = _quand_et_ou(ennemi.global_position)
		fiche.donnees["mort"]["par"] = par


func _sortir(id: String) -> void:
	if not _fiches.has(id):
		return
	var fiche: Fiche = _fiches[id]
	var ennemi := instance_from_id(fiche.noeud) as Node3D
	fiche.sortie = _quand_et_ou(ennemi.global_position)
	fiche.sortie["quoi"] = "retiré, loin du joueur"
	fiche.image_sortie = Engine.get_process_frames()
	if fiche.donnees["mort"] != null and fiche.donnees["butin"] == null and not ennemi.butin.is_empty():
		var reste: Dictionary = ennemi.butin
		fiche.donnees["butin"] = {"objet": Butin.cle(reste["id"], reste["rarete"]),
			"quantite": reste["quantite"], "pris_par": null}
	_apres_la_sortie.call_deferred(id)


# Seulement changé de parent (corps_boss.gd) : il n'est pas parti.
func _apres_la_sortie(id: String) -> void:
	if not _fiches.has(id):
		return
	var fiche: Fiche = _fiches[id]
	var ennemi := instance_from_id(fiche.noeud) as Node3D
	if ennemi != null and ennemi.is_inside_tree():
		fiche.sortie = {}
	elif fiche.donnees["mort"] != null:
		_finir(fiche, "disparu")


func _finir(fiche: Fiche, fin: String) -> void:
	if fiche.donnees["butin"] != null:
		fin += ", fouillé" if fiche.donnees["butin"]["pris_par"] != null else ", sans être fouillé"
	fiche.donnees["fin"] = fin
	fiche.donnees["histoire"].append_array(fiche.dernieres)
	_fiches.erase(fiche.donnees["id"])
	_ecrire(fiche.donnees)


# La carte se ferme : ceux qui restent n'y reviendront pas.
func _ecrire_les_restes() -> void:
	for fiche: Fiche in _fiches.values():
		if fiche.donnees["mort"] != null:
			_finir(fiche, "disparu")
			continue
		# Retirés avec la carte, ils étaient encore là.
		if not fiche.sortie.is_empty() and fiche.image_sortie != Engine.get_process_frames():
			_poser(fiche, fiche.sortie)
		_finir(fiche, "en vie à la fermeture")


func fermer() -> void:
	_ecrire_les_restes()
	_ferme = true
	_fichier = null


# --- Les étapes --------------------------------------------------------------------

## Voir Debug.raconter().
func raconter(qui, quoi: String, plus := {}) -> void:
	var fiche := _fiche(qui)
	if fiche == null:
		return
	var ennemi := instance_from_id(fiche.noeud) as Node3D
	if ennemi != null and ennemi.is_inside_tree():
		fiche.ici = ennemi.global_position
	if quoi == "fouillé":
		fiche.donnees["butin"] = {"objet": plus["objet"], "quantite": plus["quantite"], "pris_par": "joueur"}
	var etape := _quand_et_ou(fiche.ici)
	etape["quoi"] = quoi
	etape.merge(plus)
	_poser(fiche, etape)


func _poser(fiche: Fiche, etape: Dictionary) -> void:
	fiche.image = Engine.get_physics_frames()
	var premieres: Array = fiche.donnees["histoire"]
	if premieres.size() < PREMIERES:
		premieres.append(etape)
		return
	fiche.dernieres.append(etape)
	if fiche.dernieres.size() > ETAPES_MAX - PREMIERES:
		fiche.dernieres.pop_front()
		fiche.donnees["etapes_coupees"] += 1


## Appelé par debug_ennemis.gd quand sa vie change.
func changer_la_vie(ennemi: Node3D, pv: int, par: String) -> void:
	var fiche := _fiche(ennemi)
	if fiche == null or pv == fiche.vie:
		return
	var ecart := pv - fiche.vie
	fiche.vie = pv
	if ecart > 0:
		raconter(ennemi, "soigné", {"de": ecart, "vie": pv})
	else:
		raconter(ennemi, "touché", {"par": par, "degats": -ecart, "vie": pv})


func _sur_etat(ancien: int, nouveau: int, ennemi: Node3D) -> void:
	var avant := str(ennemi.Etat.find_key(ancien))
	match str(ennemi.Etat.find_key(nouveau)):
		"POURSUITE", "ATTAQUE":
			if avant == "MORT":
				raconter(ennemi, "relevé")
			elif avant in ["REPOS", "RETOUR"]:
				raconter(ennemi, "repère le joueur")
		"RETOUR":
			raconter(ennemi, "perd le joueur, rentre")
		"REPOS":
			raconter(ennemi, "rentré à sa place")
		"TOUCHE":
			_completer(ennemi, "touché", {"etourdi": true}, "étourdi")
		"MORT":
			if ennemi.personnage.est_vivant():  # gardiens_iles.gd, les îles rentrées
				mourir(ennemi, "la fin de l'évènement")


# --- Ses attaques ------------------------------------------------------------------

## Voir Debug.annoncer_attaque(). Manquée, sauf si le joueur perd de la vie ou la
## pare dans la foulée. Rester dans les flammes : une seule étape, avec le nombre de
## "coups" et tous leurs dégâts.
func annoncer_attaque(qui, nom: String) -> void:
	var fiche := _fiche(qui)
	if fiche == null:
		return
	_attaquant = fiche.donnees["id"]
	_image_de_l_attaque = Engine.get_physics_frames()
	var avant := _derniere_etape(fiche)
	if avant.get("quoi") == "attaque" and avant["nom"] == nom \
			and _image_de_l_attaque - fiche.image < SUITE_S * Engine.physics_ticks_per_second:
		avant["coups"] = avant.get("coups", 1) + 1
		fiche.image = _image_de_l_attaque
	else:
		raconter(qui, "attaque", {"nom": nom, "joueur": "manqué"})
	var joueur: Personnage = get_node("/root/Joueur").personnage
	_pv_du_joueur = joueur.obtenir_pv()
	if not joueur.pv_change.is_connected(_sur_pv_du_joueur):
		joueur.pv_change.connect(_sur_pv_du_joueur)


## Voir Debug.noter_parade().
func noter_parade() -> void:
	var fiche := _fiche(_attaquant)
	if fiche != null and _image_de_l_attaque == Engine.get_physics_frames() \
			and _derniere_etape(fiche).get("joueur") != "touché":
		_completer(_attaquant, "attaque", {"joueur": "paré"})


func _sur_pv_du_joueur(pv: int, _pv_max: int) -> void:
	var fiche := _fiche(_attaquant)
	if fiche != null and pv < _pv_du_joueur and _image_de_l_attaque == Engine.get_physics_frames():
		_completer(_attaquant, "attaque", {"joueur": "touché",
			"degats": _derniere_etape(fiche).get("degats", 0) + _pv_du_joueur - pv})
	_pv_du_joueur = pv


# Ajoute à la dernière étape si c'est bien celle-là, de cette image ; sinon, une
# nouvelle étape [param sinon] ("" : rien).
func _completer(qui, quoi: String, plus: Dictionary, sinon := "") -> void:
	var fiche := _fiche(qui)
	if fiche == null:
		return
	var etape := _derniere_etape(fiche)
	if fiche.image == Engine.get_physics_frames() and etape.get("quoi") == quoi:
		etape.merge(plus, true)
	elif sinon != "":
		raconter(qui, sinon)


# --- Outils --------------------------------------------------------------------------

# {} : son histoire n'a pas commencé.
func _derniere_etape(fiche: Fiche) -> Dictionary:
	var liste: Array = fiche.donnees["histoire"] if fiche.dernieres.is_empty() else fiche.dernieres
	return {} if liste.is_empty() else liste[-1]


# [param qui] : le nœud, ou son identifiant. null s'il n'a pas de fiche.
func _fiche(qui) -> Fiche:
	if qui is String:
		return _fiches.get(qui)
	if not is_instance_valid(qui):
		return null
	return _fiches.get(qui.get_meta("id_partie", ""))


func _quand_et_ou(point: Vector3) -> Dictionary:
	var p := point.snappedf(0.1) + Vector3.ZERO  # jamais « -0.0 »
	return {"temps": snappedf(_debug.module("log").temps(), 0.01),
		"heure": Time.get_time_string_from_system(), "ou": [p.x, p.y, p.z]}


func _partie() -> String:
	return _debug.module("log").chemin_a_cote("partie_", "").get_file().trim_prefix("partie_")


func _ecrire(donnees: Dictionary) -> void:
	if _fichier == null:
		var log: Node = _debug.module("log")
		if chemin == "":
			if log.nb_logs_a_conserver > 0:
				log.purger("mobs_", ".jsonl", log.nb_logs_a_conserver - 1)
			chemin = log.chemin_a_cote("mobs_", ".jsonl")
			_fichier = FileAccess.open(chemin, FileAccess.WRITE)
		if _fichier == null:
			return
	_fichier.store_line(JSON.stringify(donnees, "", false))
	_fichier.flush()
