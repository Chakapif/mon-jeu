extends Node
## =============================================================================
## progression_joueur.gd — Niveaux et expérience du joueur en jeu
## =============================================================================
## Nœud "Progression" de scenes/player.tscn. Il ne stocke ni niveau ni
## expérience (tout est dans Joueur.personnage), il fait les raccords :
##   - un ennemi (groupe "ennemis") qui tombe à 0 PV donne les niveaux et
##     l'expérience écrits dans son entrée de PNJ, une seule fois ;
##   - plus dur (grande vague), il en donne un peu plus : son « gain_en_plus » ;
##   - sa mort compte pour les quêtes en cours, d'après sa famille ;
##   - le bonus de dégâts du niveau est ajouté à l'attaque du joueur ;
##   - le fichier de partie (debug.gd) reçoit les gains, les montées de niveau, les
##     quêtes rendues, les morts du joueur et ce qu'elles coûtent.
##
## Il observe le signal pv_change du Personnage de chaque ennemi : ennemi.gd
## ne distribue rien lui-même.

# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
@onready var _personnage: Personnage = get_node("/root/Joueur").personnage
@onready var _combat: Node = get_node_or_null("../CombatJoueur")

var _ennemis_comptes := {}  # identifiant d'instance -> true
@onready var _mort := not _personnage.est_vivant()


func _ready() -> void:
	_personnage.experience_gagnee.connect(_sur_experience_gagnee)
	_personnage.niveau_monte.connect(_sur_niveau_monte)
	_personnage.pv_change.connect(_sur_pv_joueur)
	get_node("/root/Joueur").quetes.quete_rendue.connect(_sur_quete_rendue)
	get_node("/root/Sauvegarde").manche_commencee.connect(_sur_partie_perdue)
	if _combat != null:
		_personnage.niveau_change.connect(_appliquer_degats)
		_appliquer_degats(_personnage.obtenir_niveau())
		_personnage.equipement.change.connect(
			func() -> void: _appliquer_degats(_personnage.obtenir_niveau()))
	get_tree().node_added.connect(_sur_noeud_ajoute)
	# Différé : les ennemis placés après le joueur dans la scène ne sont pas prêts.
	_observer_les_ennemis.call_deferred()


func _observer_les_ennemis() -> void:
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		_observer(ennemi)


# Un ennemi apparu en cours de partie n'est dans son groupe qu'une fois prêt.
func _sur_noeud_ajoute(noeud: Node) -> void:
	if not noeud.is_node_ready():
		noeud.ready.connect(_observer.bind(noeud), CONNECT_ONE_SHOT)


func _observer(noeud: Node) -> void:
	if not noeud.is_in_group("ennemis"):
		return
	var modele: Personnage = noeud.personnage
	var rappel := _sur_pv_ennemi.bind(noeud.get_instance_id(), noeud.niveaux_donnes,
		noeud.experience_donnee, noeud.donnees["famille"])
	if modele.est_vivant() and not modele.pv_change.is_connected(rappel):
		modele.pv_change.connect(rappel)


func _sur_pv_ennemi(pv: int, _pv_max: int, id_ennemi: int, niveaux: int,
		experience: int, famille: String) -> void:
	if pv > 0 or _ennemis_comptes.has(id_ennemi):
		return
	var ennemi := instance_from_id(id_ennemi)
	if ennemi != null and ennemi.get("retenir_mort") == true:
		return  # mort en sursis : rien n'est donné avant achever()
	_ennemis_comptes[id_ennemi] = true
	if ennemi != null and ennemi.get("sans_recompense") == true:
		return
	var ecrits := niveaux
	niveaux = roundi(niveaux * Catalogue.reglage("niveaux_par_ennemi"))  # 0 sur la carte d'essai
	if niveaux < ecrits:
		_journaliser("%s : %d niveau(x) non donné(s), niveaux_par_ennemi" % [famille, ecrits - niveaux])
	_personnage.gagner_niveaux(niveaux)
	# Un squelette donne un niveau entier : la part en plus se compte sur le suivant.
	var en_plus: float = ennemi.gain_en_plus if ennemi != null and "gain_en_plus" in ennemi else 0.0
	_personnage.ajouter_experience(roundi(experience * (1.0 + en_plus)
		+ niveaux * en_plus * _personnage.obtenir_experience_requise()))
	get_node("/root/Joueur").quetes.noter_mort(famille)


func _appliquer_degats(_niveau: int) -> void:
	_combat.bonus_degats = _personnage.bonus_de_degats()


func _sur_experience_gagnee(montant: int) -> void:
	_journaliser("+%d expérience (niveau %d)" % [montant, _personnage.obtenir_niveau()])


func _sur_niveau_monte(niveau: int) -> void:
	_journaliser("niveau %d atteint" % niveau)


func _sur_quete_rendue(id_quete: String, nombre: int) -> void:
	_journaliser("rendue : %s (fois : %d)" % [Catalogue.obtenir_quete(id_quete)["titre"], nombre], "quete")


# Le signal peut revenir à 0 PV : une seule ligne par mort.
func _sur_pv_joueur(pv: int, _pv_max: int) -> void:
	if pv <= 0 and not _mort:
		_journaliser("mort du joueur, %s" % get_node("/root/Debug").possessions(), "combat")
	_mort = pv <= 0


# Le signal part juste avant que le Joueur redevienne neuf.
func _sur_partie_perdue(_manche: int) -> void:
	get_node("/root/Joueur").noter_tout_perdu()


func _journaliser(message: String, categorie := "progression") -> void:
	get_node("/root/Debug").noter(categorie, message)
