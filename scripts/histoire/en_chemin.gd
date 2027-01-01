extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## en_chemin.gd — Une chose à faire sur le chemin : elle attend qu'on la fasse, jamais sans issue
## =============================================================================
## Une étape « script » de n'importe quelle quête : le loup à sauver, le tremplin, le canon…
## Le moteur la finit par sa « trace » (la vraie ligne que le jeu écrit), et rien d'autre : ni aller
## plus loin, ni prendre une porte, ni parler, ni attendre. Ici, le reste, sous « en_chemin » :
##   "dit"         phrases dites quand elle commence, si elle est vraiment à faire ;
##   "donne"       {"potion_vie": 1} : reçu au début, une seule fois par héros ; sac plein, dès
##                 qu'il y a une place, tant que l'étape dure ;
##   "deja"        une des choses de deja() : vraiment fait avant l'étape, elle passe ;
##   "besoin"      {"potion_vie": 1} : ce qu'elle consomme. Il en manque, le héros à moins de
##                 « pres_m » (25) du « lieu » : c'est rendu, une fois par RENDU_S. « dit_besoin » ;
##   "demande"     {"systeme": …}, {"lieu_vivant": …} ou {"groupe": …} : ce qui doit être sur la
##                 carte. Absent ABSENT_S de suite, elle est impossible : elle se ferme sans un mot au
##                 joueur, ni dans son journal ; le nôtre écrit pourquoi ;
##   "montre_aussi" [x, y, z] : un second repère sur les deux cartes, le but d'après (le phare, que le
##                 canon vise), en plus de celui de l'étape ;
##   "consignes"   {"lac": {"journal", "ou"}} : l'objectif d'un de ses temps (consigne()).
## Un script qui en hérite redéfinit _suivre(), deja(), _manque_sur_la_carte().
## Déjà faite ou impossible : la mémoire du monde le sait, « passe:<quête>/<étape> » = "déjà" ou
## "impossible" ("laissé" : une partie d'avant, quand on pouvait la laisser) ; « phrases_fin » se dit
## donc avec "si": {"non:passe:01_trois_tas_d_os/loup": true}.
## La carte rouverte, elle recommence : rien n'est donné deux fois.

const Refaire := preload("res://scripts/histoire/refaire_la_quete.gd")
const PRES_M := 25.0
const VEILLE_S := 0.5
const RENDU_S := 60.0    # entre deux fois où ce qui manque est rendu
const ABSENT_S := 30.0   # la carte met du temps à se poser
const REPERE_M := 2.0    # le repère bouge de moins que ça : il reste
const CHAMPS := ["journal", "ou", "repere", "ici"]
const GROUPE_BUT := "but_histoire"  # ecran_histoire.gd
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")

var _regle: Dictionary = {}
var _cle := ""  # <quête>/<étape>, pour la mémoire du monde
var _veille := 0.0
var _sac_plein := false
var _rendu_dans := 0.0
var _absent_s := 0.0
var _fiche_d_avant := {}   # ce que consigne() et montrer() changent, rendu en partant
var _consigne := ""
var _aussi: Node3D          # « montre_aussi », tant que l'étape dure


func _au_debut() -> void:
	_regle = etape.get("en_chemin", {})
	_cle = "%s/%s" % [id_quete, id_etape]


func _vivre(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	_montrer_aussi()
	_donner()
	if deja(str(_regle.get("deja", ""))) or deroulement.memoire().sait(Refaire.faite(_cle)):
		_passer("déjà")
		return
	_dire_une_fois()
	var manque := _manque_sur_la_carte()
	_absent_s = _absent_s + VEILLE_S if manque != "" else 0.0
	if _absent_s >= ABSENT_S:
		_passer("impossible", manque)
	if manque != "":
		return
	_rendu_dans -= VEILLE_S
	_rendre_ce_qui_manque()
	_suivre()


## À redéfinir : deux fois par seconde, tant que l'étape est à faire et possible.
func _suivre() -> void:
	if str(_regle.get("deja", "")) == "talents":
		_attendre_son_premier_point()


# Arrivé avant son premier point de talent : l'objectif dit comment le gagner (« sans_point » des
# « consignes »), puis redevient le sien.
func _attendre_son_premier_point() -> void:
	var talents: RefCounted = get_node("/root/Joueur").talents
	if talents.points_gagnes() == 0:
		consigne("sans_point")
	elif _consigne == "sans_point":
		_rendre_la_fiche()
		noter("étape %s : son premier point est là, l'objectif dit « %s »" % [id_etape, etape["journal"]])
		deroulement.change.emit()


## Vrai si [param quoi] est vraiment fait : l'étape n'a plus rien à demander.
##   "loup"    un compagnon est déjà avec le héros ;
##   "talents" des points mis, et aucun à placer ; avant son premier point, rien n'est fait.
func deja(quoi: String) -> bool:
	var joueur := get_node("/root/Joueur")
	match quoi:
		"loup":
			return not joueur.compagnon.is_empty()
		"talents":
			return joueur.talents == null or not joueur.talents.actif() \
				or joueur.talents.points_gagnes() > 0 and joueur.talents.points_restants() <= 0
	return false


## Ce qui manque sur cette carte pour que l'étape se fasse, en clair ; "" : tout y est.
func _manque_sur_la_carte() -> String:
	var demande: Dictionary = _regle.get("demande", {})
	if demande.has("systeme") and not Catalogue.systeme_actif(str(demande["systeme"])):
		return "« %s » est éteint ici" % demande["systeme"]
	if demande.has("lieu_vivant") and lieu_vivant(str(demande["lieu_vivant"])) == null:
		return "le lieu « %s » n'est pas sur la carte" % demande["lieu_vivant"]
	if demande.has("groupe") and get_tree().get_first_node_in_group(str(demande["groupe"])) == null:
		return "rien du groupe « %s » sur la carte" % demande["groupe"]
	return ""


## Le héros à moins de « pres_m » du « lieu » de l'étape.
func sur_place() -> bool:
	var lieu: Array = etape.get("lieu", [])
	return lieu.size() == 3 and distance_a(Vector3(lieu[0], 0.0, lieu[2])) <= float(_regle.get("pres_m", PRES_M))


# --- L'objectif et le repère --------------------------------------------------

## L'objectif dit ce temps-là de l'étape (« consignes » de la fiche) ; un nom qu'elle n'a pas : le sien.
func consigne(temps: String) -> void:
	if temps == _consigne:
		return
	_consigne = temps
	_garder_la_fiche()
	var dite: Dictionary = _regle.get("consignes", {}).get(temps, _fiche_d_avant)
	for champ: String in ["journal", "ou"]:
		etape[champ] = str(dite.get(champ, _fiche_d_avant[champ])).replace("{premier_point}", str(int(Catalogue.arbre_talents().get("niveaux_par_point", 1))))
	if dite.has("repere"):
		montrer(vecteur(dite["repere"]))
	noter("étape %s : l'objectif dit « %s »" % [id_etape, etape["journal"]])
	deroulement.change.emit()


## Le repère sur [param ou].
func montrer(ou: Vector3) -> void:
	var avant: Variant = etape.get("repere")
	if avant is Array and vecteur(avant).distance_to(ou) < REPERE_M:
		return
	_garder_la_fiche()
	etape["repere"] = [snappedf(ou.x, 0.1), snappedf(ou.y, 0.1), snappedf(ou.z, 0.1)]
	etape["ici"] = false
	deroulement.change.emit()


# Les deux cartes montrent tout ce qui est dans le groupe du but (vue_carte.gd). Dans un autre
# monde, ce but n'existe pas.
func _montrer_aussi() -> void:
	var ou: Array = _regle.get("montre_aussi", [])
	var passage: Node = PassageMonde.de(heros()) if heros() != null else null
	if ou.size() != 3 or passage != null and passage.ailleurs():
		_cacher_aussi()
		return
	if is_instance_valid(_aussi):
		return
	_aussi = Node3D.new()
	_aussi.name = "AussiHistoire"
	_aussi.add_to_group(GROUPE_BUT)
	get_tree().current_scene.add_child(_aussi)
	_aussi.global_position = vecteur(ou)
	noter("repère : un second, en x %.0f z %.0f (%s)" % [ou[0], ou[2], id_etape])


func _cacher_aussi() -> void:
	if is_instance_valid(_aussi):
		_aussi.queue_free()
	_aussi = null


# La fiche reste en mémoire d'une carte à l'autre : elle est rendue telle quelle.
func _garder_la_fiche() -> void:
	if _fiche_d_avant.is_empty():
		for champ: String in CHAMPS:
			_fiche_d_avant[champ] = etape.get(champ)


func _rendre_la_fiche() -> void:
	for champ: String in _fiche_d_avant:
		if typeof(_fiche_d_avant[champ]) == TYPE_NIL:
			etape.erase(champ)
		else:
			etape[champ] = _fiche_d_avant[champ]
	_fiche_d_avant = {}
	_consigne = ""


func _a_la_fin() -> void:
	_cacher_aussi()
	_rendre_la_fiche()


func _exit_tree() -> void:
	_cacher_aussi()
	_rendre_la_fiche()


# --- Ce qu'il reçoit ----------------------------------------------------------

func _dire_une_fois() -> void:
	var memoire = deroulement.memoire()
	if memoire.sait("vu:" + _cle):
		return
	memoire.noter("vu:" + _cle)
	dire(_regle.get("dit", []))


func _donner() -> void:
	var dons: Dictionary = _regle.get("donne", {})
	if dons.is_empty() or deroulement.memoire().sait("recu:" + _cle):
		return
	if mettre_au_sac(dons, "reçu"):
		deroulement.memoire().noter("recu:" + _cle)


# Vendu, bu, jeté : ce que l'étape consomme se retrouve sur place, sinon elle n'aurait plus d'issue.
func _rendre_ce_qui_manque() -> void:
	if _rendu_dans > 0.0 or not sur_place():
		return
	var manque := {}
	var besoin: Dictionary = _regle.get("besoin", {})
	for cle: String in besoin:
		var reste := int(besoin[cle]) - combien(cle)
		if reste > 0:
			manque[cle] = reste
	if not manque.is_empty() and mettre_au_sac(manque, "rendu"):
		_rendu_dans = RENDU_S
		dire(_regle.get("dit_besoin", []))


## Combien il en a, au sac et sur lui.
func combien(cle: String) -> int:
	var joueur := get_node("/root/Joueur")
	var portes := Catalogue.lister_emplacements().filter(func(e: Dictionary) -> bool:
		return joueur.personnage.equipement.a_lui(str(e["id"])) == cle)
	return int(joueur.inventaire.compter(cle)) + portes.size()


## Vrai si tout est entré dans le sac ; plein, il le dit une fois et l'étape réessaie.
func mettre_au_sac(dons: Dictionary, comment: String) -> bool:
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	if dons.keys().any(func(cle: String) -> bool: return not sac.peut_recevoir(cle, int(dons[cle]))):
		if not _sac_plein:
			_sac_plein = true
			noter("sac plein : %s attend" % ", ".join(dons.keys()))
			dire([{"qui": "", "texte": "Ton sac est plein. Fais une place.", "voix": ""}])
		return false
	_sac_plein = false
	for cle: String in dons:
		sac.ramasser(cle, int(dons[cle]))
		get_node("/root/Debug").noter_objet(comment, cle, int(dons[cle]), "étape %s" % id_etape)
		noter("%s : %s ×%d (%s)" % [comment, cle, int(dons[cle]), id_etape])
		PiecesDesQuetes.montrer_un_don(get_node("/root/Joueur"), cle, int(dons[cle]))
	get_node("/root/Sauvegarde").demander_sauvegarde()
	return true


# Sans la faire : « déjà » vraiment faite, ou « impossible ». Rien d'autre ne la ferme.
func _passer(comment: String, pourquoi := "") -> void:
	if _fini or not a_son_tour():
		return
	noter("étape %s : %s%s, l'histoire continue" % [id_etape, comment, " (%s)" % pourquoi if pourquoi != "" else ""])
	deroulement.memoire().noter("passe:" + _cle, comment)
	finir()
