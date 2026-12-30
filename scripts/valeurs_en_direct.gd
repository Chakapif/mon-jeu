extends Node
## =============================================================================
## valeurs_en_direct.gd — Changer un ennemi ou la lumière pendant la partie
## =============================================================================
## Système « valeurs_en_direct », carte d'essai, posé par main.gd. /ennemi et /lumiere au
## chat, les mêmes par la porte de l'assistant (actions_essai.gd).
##
## Une liste fermée : la vie, la vitesse et les dégâts d'un ennemi ou d'une sorte
## d'ennemi, et la lumière de la carte. Chaque valeur se donne en nombre de fois celle
## d'origine, entre les bornes de data/valeurs_en_direct.json. Rien n'est écrit sur le
## disque, sauf une ligne au journal, avec l'ancienne et la nouvelle valeur.
##
## C'est ennemi.gd (regler_l_essai) qui s'applique la valeur : un ennemi qui n'a pas cette
## fonction, ou pas cette valeur dans valeurs_d_essai(), ne change pas, et le chat le dit.

const Mots := preload("res://scripts/mots_proches.gd")
const SYSTEME := "valeurs_en_direct"
const CHEMIN := "res://scripts/bdd/data/valeurs_en_direct.json"
const GROUPE := &"valeurs_en_direct"
const TOUS := ["tous", "toutes", "tout", "tout le monde"]

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))

var _sortes := {}  # id du catalogue -> {valeur: facteur}, pour ceux qui arriveront
var _lumiere := 1.0
var _ciel: Environment  # celui qu'on a changé
var _exposition := 1.0  # la sienne


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func _init() -> void:
	name = "ValeursEnDirect"
	add_to_group(GROUPE)


func _exit_tree() -> void:
	_rendre_la_lumiere()


# --- Les ennemis -------------------------------------------------------------------

## Change [param quoi] de [param vise], ou de toute une sorte si [param qui] la nomme.
## Renvoie {"ok", "texte"}.
func changer(quoi: String, facteur: float, qui: String, vise: Node, par: String) -> Dictionary:
	var valeur := _valeur(quoi)
	if valeur == "":
		return _non("Je sais changer : %s. Exemple : /ennemi vie 2" % ", ".join(reglages["ennemi"].keys()))
	var regle: Dictionary = reglages["ennemi"][valeur]
	var refus := _hors_bornes(regle, facteur)
	if refus != "":
		return _non(refus)
	if qui == "":
		return _changer_celui_la(valeur, facteur, vise, par)
	var ids := sortes(qui)
	if ids.is_empty():
		return _non("Je ne connais pas « %s ». Par exemple : %s." % [qui, ", ".join(_familles())])
	var changes := 0
	var fixes := 0
	for id: String in ids:
		if not _sortes.has(id):
			_sortes[id] = {}
		_sortes[id][valeur] = facteur
	for ennemi in _presents():
		if ennemi.id_pnj in ids:
			if _appliquer(ennemi, valeur, facteur):
				changes += 1
			else:
				fixes += 1
	_suivre_les_arrivees()
	_noter("%s de « %s » : × %s, par %s ; %d changé(s), %d qui ne change(nt) pas" % [regle["nom"], qui, _dire(facteur), par, changes, fixes])
	return _oui("C'est fait : %s × %s pour « %s », %d ici, et ceux qui viendront. /ennemi normal remet tout." % [
		regle["nom"], _dire(facteur), qui, changes] + (" %d ne change(nt) pas : je ne sais pas le faire pour eux." % fixes if fixes > 0 else ""))


func _changer_celui_la(valeur: String, facteur: float, ennemi: Node, par: String) -> Dictionary:
	if ennemi == null:
		return _non("Lequel ? Clique d'abord sur un ennemi, ou nomme sa sorte : /ennemi vie 2 squelettes")
	var nom: String = ennemi.personnage.obtenir_nom()
	var regle: Dictionary = reglages["ennemi"][valeur]
	var avant := _lire(ennemi, valeur)
	if not _appliquer(ennemi, valeur, facteur):
		return _non("Je ne sais pas changer %s de : %s" % [regle["nom"], nom])
	_noter("%s de %s : %s -> %s (× %s), par %s" % [regle["nom"], _qui(ennemi), avant, _lire(ennemi, valeur), _dire(facteur), par])
	return _oui("C'est fait. %s, %s : %s avant, %s maintenant. /ennemi normal remet tout." % [nom, regle["nom"], avant, _lire(ennemi, valeur)])


## Tous les ennemis comme avant.
func remettre(par: String) -> Dictionary:
	_sortes.clear()
	_suivre_les_arrivees()
	var rendus := 0
	for ennemi in _presents():
		var change := false
		for valeur: String in _qu_on_change(ennemi):
			if ennemi.essai[valeur] != 1.0:
				ennemi.regler_l_essai(valeur, 1.0)
				change = true
		rendus += int(change)
	_noter("ennemis remis comme avant, par %s : %d" % [par, rendus])
	return _oui("Les ennemis sont comme avant (%d changé%s)." % [rendus, "s" if rendus > 1 else ""])


## Ce qui est changé en ce moment.
func montrer(vise: Node) -> Dictionary:
	var lignes := []
	for id: String in _sortes:
		for valeur: String in _sortes[id]:
			if _sortes[id][valeur] != 1.0:
				lignes.append("%s : %s × %s" % [Catalogue.obtenir_pnj(id)["nom"], reglages["ennemi"][valeur]["nom"], _dire(_sortes[id][valeur])])
	if vise != null and not _qu_on_change(vise).is_empty():
		lignes.append("%s : %s" % [vise.personnage.obtenir_nom(), ", ".join(_qu_on_change(vise).map(func(v: String) -> String:
			return "%s %s%s" % [reglages["ennemi"][v]["nom"], _lire(vise, v), "" if v == "degats" else " (× %s)" % _dire(vise.essai[v])]))])
	if lignes.is_empty():
		return _oui("Aucun ennemi n'est changé. /ennemi vie 2 change celui que tu as choisi, /ennemi vitesse 0.5 squelettes toute une sorte.")
	return _oui(" ; ".join(lignes))


## Les identifiants du catalogue que désigne ce mot : « squelettes », « golem », « tous ».
func sortes(mot: String) -> Array:
	var cherche := _singulier(mot)
	var hostiles := _hostiles()
	if Mots.simple(mot) in TOUS:
		return hostiles.map(func(p: Dictionary) -> String: return p["id"])
	for juge: Callable in [
			func(p: Dictionary) -> bool: return cherche in [Mots.simple(p["id"]), _singulier(p["nom"]), _singulier(p["famille"])],
			# L'identifiant aussi : le golem s'affiche « Brute draugr » (apparences_ennemis.json).
			func(p: Dictionary) -> bool: return cherche.length() >= 3 and (_singulier(p["nom"]).contains(cherche) or _singulier(p["id"]).contains(cherche)),
			func(p: Dictionary) -> bool: return maxf(Mots.ressemblance(cherche, _singulier(p["nom"])), Mots.ressemblance(cherche, _singulier(p["famille"]))) >= Mots.PRESQUE_PAREIL]:
		var trouves := hostiles.filter(juge)
		if not trouves.is_empty():
			return trouves.map(func(p: Dictionary) -> String: return p["id"])
	return []


static func _singulier(texte: String) -> String:
	return " ".join(Array(Mots.simple(texte).split(" ", false)).map(func(m: String) -> String: return m.trim_suffix("s")))


static func _hostiles() -> Array:
	return Catalogue.lister_pnjs().filter(func(p: Dictionary) -> bool: return p["attitude"] != "amical")


static func _familles() -> Array:
	var noms := []
	for p: Dictionary in _hostiles():
		if p["famille"] != "" and p["famille"] not in noms:
			noms.append(p["famille"])
	return noms


func _valeur(mot: String) -> String:
	for valeur: String in reglages["ennemi"]:
		if Mots.ressemblance(_singulier(mot), _singulier(valeur)) >= Mots.PRESQUE_PAREIL:
			return valeur
	return ""


func _presents() -> Array:
	return get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.get("id_pnj") != null)


static func _qu_on_change(ennemi: Node) -> Array:
	return ennemi.valeurs_d_essai() if ennemi.has_method("valeurs_d_essai") else []


func _appliquer(ennemi: Node, valeur: String, facteur: float) -> bool:
	if valeur not in _qu_on_change(ennemi):
		return false
	if ennemi.essai[valeur] != facteur:
		ennemi.regler_l_essai(valeur, facteur)
	return true


static func _lire(ennemi: Node, valeur: String) -> String:
	if valeur not in _qu_on_change(ennemi):
		return "?"
	match valeur:
		"vie": return "%d" % ennemi.pv_max
		"vitesse": return "%.1f m/s" % ennemi.vitesse
	return "× %s" % _dire(ennemi.essai[valeur])


# Ceux qui arrivent : on n'écoute l'arbre que si une sorte est changée.
func _suivre_les_arrivees() -> void:
	var arbre := get_tree()
	if _sortes.is_empty() == arbre.node_added.is_connected(_sur_arrivee):
		if _sortes.is_empty():
			arbre.node_added.disconnect(_sur_arrivee)
		else:
			arbre.node_added.connect(_sur_arrivee)


func _sur_arrivee(noeud: Node) -> void:
	if not noeud is CharacterBody3D or not noeud.has_method("regler_l_essai"):
		return
	# Sa vague le renforce juste après son arrivée : passer derrière elle.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(noeud) or not noeud.is_inside_tree() or not _sortes.has(noeud.id_pnj):
		return
	for valeur: String in _sortes[noeud.id_pnj]:
		_appliquer(noeud, valeur, _sortes[noeud.id_pnj][valeur])


# --- La lumière --------------------------------------------------------------------

## L'exposition de l'image : personne d'autre ne la règle, pas même le ciel des dragons
## (ciel_sombre.gd), qui garde donc ses effets.
func eclairer(facteur: float, par: String) -> Dictionary:
	var refus := _hors_bornes(reglages["lumiere"], facteur)
	if refus != "":
		return _non(refus)
	var ciel := get_viewport().find_world_3d().environment
	if ciel == null:
		return _non("Pas de lumière à régler ici")
	if ciel != _ciel:
		_rendre_la_lumiere()
		_ciel = ciel
		_exposition = ciel.tonemap_exposure
	var avant := _lumiere
	_lumiere = facteur
	ciel.tonemap_exposure = _exposition * facteur
	_noter("la lumière : × %s -> × %s, par %s" % [_dire(avant), _dire(facteur), par])
	return _oui("La lumière est comme avant." if facteur == 1.0 else "C'est fait : la lumière passe de × %s à × %s. /lumiere 1 la remet." % [_dire(avant), _dire(facteur)])


func _rendre_la_lumiere() -> void:
	if _ciel != null:
		_ciel.tonemap_exposure = _exposition
	_ciel = null
	_lumiere = 1.0


# --- Dire --------------------------------------------------------------------------

static func _hors_bornes(regle: Dictionary, facteur: float) -> String:
	if facteur >= regle["min"] and facteur <= regle["max"]:
		return ""
	return "Pour %s, un nombre de %s à %s : 2 pour le double, 0.5 pour la moitié, 1 pour revenir" % [regle["nom"], _dire(regle["min"]), _dire(regle["max"])]


static func _dire(nombre: float) -> String:
	return String.num(nombre, 2)


func _qui(ennemi: Node) -> String:
	return get_node("/root/Debug").id_de(ennemi)


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("valeurs", texte)


static func _oui(texte: String) -> Dictionary:
	return {"ok": true, "texte": texte}


static func _non(texte: String) -> Dictionary:
	return {"ok": false, "texte": texte}
