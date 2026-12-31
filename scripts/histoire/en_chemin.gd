extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## en_chemin.gd — Une chose qu'on prend sur le chemin, et qui ne retient jamais l'histoire
## =============================================================================
## Une étape « script » de n'importe quelle quête : le loup à sauver, le tremplin, le canon…
## Le moteur la finit seul par sa « trace » (la vraie ligne que le jeu écrit). Ici, le reste,
## tout dans la fiche, sous « en_chemin » :
##   "dit"            phrases dites quand elle commence, si elle est vraiment à faire ;
##   "donne"          {"potion_vie": 1} : reçu au début, une seule fois par héros ; sac plein, dès
##                    qu'il y a une place, tant que l'étape dure ;
##   "deja"           une des choses de deja() : déjà fait avant l'étape, elle passe ;
## Continuer sa route la laisse, d'une de ces façons au moins (test_etapes_qui_attendent) :
##   "depasse"        [x, z, rayon] : le héros est déjà à la suite, il l'a laissée ;
##   "porte"          le monde de l'étape suivante (mondes.json) : il en passe la porte ;
##   "loin_m"         la suite est sur place : venu à moins de « pres_m », il est reparti plus loin ;
##   "parle"          à qui parler pour continuer, « parle_dit » : ce qu'il répond (deroulement.gd ;
##                    sans rien écrire, celui de l'étape suivante, si elle est « parler ») ;
## Une étape où il faut aller chercher quelque chose (pierre, bois) ne prend ni « depasse » sur son
## chemin, ni « loin_m » : partir en chercher n'est pas la laisser. Attendre la laisse aussi :
##   "laisse_apres_s" secondes passées à moins de « pres_m » (25) de son « lieu » sans la faire :
##                    laissée ;
##   "dit_laisse"     phrases dites alors.
## Laissée ou déjà faite : la mémoire du monde le sait, « passe:<quête>/<étape> » = "laissé" ou
## "déjà" ; « phrases_fin » se dit donc avec "si": {"non:passe:01_trois_tas_d_os/loup": true}.
## La carte rouverte, elle recommence : rien n'est donné deux fois.

const PRES_M := 25.0
const VEILLE_S := 0.5

var _regle: Dictionary = {}
var _cle := ""  # <quête>/<étape>, pour la mémoire du monde
var _sur_place_s := 0.0
var _veille := 0.0
var _sac_plein := false
var _venu := false


func _au_debut() -> void:
	_regle = etape.get("en_chemin", {})
	_cle = "%s/%s" % [id_quete, id_etape]
	if _regle.has("porte"):
		PassageMonde.de(self).parti.connect(_sur_une_porte)


func _vivre(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	_donner()
	if deja(str(_regle.get("deja", ""))):
		_passer("déjà")
		return
	_dire_une_fois()
	var plus_loin: Array = _regle.get("depasse", [])
	if plus_loin.size() == 3 and distance_a(Vector3(plus_loin[0], 0.0, plus_loin[1])) <= float(plus_loin[2]):
		_passer("laissé")
		return
	var lieu: Array = etape.get("lieu", [])
	if lieu.size() != 3 or heros() == null:
		return
	var loin := distance_a(Vector3(lieu[0], 0.0, lieu[2]))
	if loin <= float(_regle.get("pres_m", PRES_M)):
		_venu = true
		_sur_place_s += VEILLE_S
		if _regle.has("laisse_apres_s") and _sur_place_s >= float(_regle["laisse_apres_s"]):
			_passer("laissé")
	elif _venu and _regle.has("loin_m") and loin >= float(_regle["loin_m"]):
		_passer("laissé")


# La porte de l'étape suivante, et elle seule : il continue sa route. Mené là par une commande
# (« essai » de passage_monde.gd), ça ne compte pas.
func _sur_une_porte(_qui: Node3D, monde: String) -> void:
	if monde == str(_regle["porte"]) and PassageMonde.de(self).get("essai") != true:
		_passer("laissé")


## Vrai si [param quoi] est déjà fait : l'étape n'a plus rien à demander.
##   "loup"    un compagnon court déjà avec le héros ;
##   "talents" aucun point de talent à placer ;
##   "dragon"  pas de dragon sorti de l'œuf (rien à monter), ou le héros est déjà en selle.
func deja(quoi: String) -> bool:
	var joueur := get_node("/root/Joueur")
	match quoi:
		"loup":
			return not joueur.compagnon.is_empty()
		"talents":
			return joueur.talents == null or joueur.talents.points_restants() <= 0
		"dragon":
			if not str(joueur.dragon.get("etape", "")) in ["petit", "grand"]:
				return true
			return get_tree().get_nodes_in_group("dragon_allie").any(
				func(d: Node) -> bool: return d.get("en_selle") == true)
	return false


func _dire_une_fois() -> void:
	var memoire = deroulement.memoire()
	if memoire.sait("vu:" + _cle):
		return
	memoire.noter("vu:" + _cle)
	dire(_regle.get("dit", []))


func _donner() -> void:
	var memoire = deroulement.memoire()
	var dons: Dictionary = _regle.get("donne", {})
	if dons.is_empty() or memoire.sait("recu:" + _cle):
		return
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	if dons.keys().any(func(cle: String) -> bool: return not sac.peut_recevoir(cle, int(dons[cle]))):
		if not _sac_plein:
			noter("sac plein : %s attend" % ", ".join(dons.keys()))
		_sac_plein = true
		return
	memoire.noter("recu:" + _cle)
	for cle: String in dons:
		sac.ramasser(cle, int(dons[cle]))
		get_node("/root/Debug").noter_objet("reçu", cle, int(dons[cle]), "étape %s" % id_etape)
		noter("reçu : %s ×%d (%s)" % [cle, int(dons[cle]), id_etape])
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _passer(comment: String) -> void:
	if _fini or not a_son_tour():
		return
	noter("étape %s : %s, l'histoire continue" % [id_etape, comment])
	deroulement.memoire().noter("passe:" + _cle, comment)
	if comment == "laissé":
		dire(_regle.get("dit_laisse", []))
	finir()
