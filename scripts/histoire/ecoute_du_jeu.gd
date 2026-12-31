extends Node
## =============================================================================
## ecoute_du_jeu.gd — Les vrais signaux du jeu, pour l'histoire (jamais le journal)
## =============================================================================
## Enfant de histoire.gd. Chaque nœud qui entre dans l'arbre est reconnu à ses signaux, et ce
## qu'il fait devient deroulement.sur_evenement(nom, sujet), que l'option --debug soit là ou non :
##   ennemi_mort    ennemi.gd, « mort » (la mort en sursis compte quand elle est achevée)
##                  sujet : son id (pnjs.json, « squelette_hache ») ; c'est ce que lit « cible »
##   lieu_gagne     lieu_vivant.gd, « engage_change » fini sur « gagné » ; sujet : l'id du lieu
##   garm_vaincu    mondes/garm/garm.gd, « vaincu »
##   (un duel)      mondes/benkei/benkei.gd, mondes/talos/talos.gd, « vaincu » : sur_duel_gagne(), pas
##                  un « quand » ; l'étape finit au retour (acte3/derriere_la_porte.gd)
##   dragon_tue     dragon_combat.gd, « dragon_tue » (Vorndrak)
##   vague_finie    vagues.gd, « vague_finie » ; sujet : son numéro
##   siege_tenu     grand_siege/nuit.gd, « finie » avec la nuit tenue
##   carte_ouverte  histoire.gd, carte_ouverte() ; sujet : la carte (« essai »)
## Une fiche les attend par « quand » : "lieu_gagne:orages", ["garm_vaincu", "ennemi_mort:garm"].

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")

var deroulement  # deroulement.gd


func _ready() -> void:
	get_tree().node_added.connect(_suivre)
	for noeud: Node in get_tree().root.find_children("*", "", true, false):
		_suivre(noeud)


func dire(nom: String, sujet := "") -> void:
	if deroulement != null:
		deroulement.sur_evenement(nom, sujet)


# Rejoué par le bouton « Y aller » (lieu_vivant.gd, REJOUE), ou un monde où une commande a mené
# (passage_monde.gd, « essai ») : l'histoire ne l'entend pas.
static func rejoue(noeud: Node) -> bool:
	while noeud != null:
		if noeud.has_meta(&"rejoue_par_le_bouton"):
			return true
		noeud = noeud.get_parent()
	return false


func _suivre(noeud: Node) -> void:
	if noeud.has_signal(&"mort") and "retenir_mort" in noeud:
		_brancher(noeud, &"mort", _mort.bind(noeud))
	if noeud.has_signal(&"engage_change") and "fiche" in noeud:
		_brancher(noeud, &"engage_change", func(engage: bool, issue: String) -> void:
			if not engage and issue == "gagné" and not rejoue(noeud):
				dire("lieu_gagne", str(noeud.get("id"))))
	if noeud.has_signal(&"vaincu") and noeud.has_signal(&"recouche"):  # Garm est aussi un ennemi
		_brancher(noeud, &"vaincu", func() -> void:
			if not rejoue(noeud):
				dire("garm_vaincu", "garm"))
	if noeud.has_signal(&"vaincu") and "essai" in noeud and "cible" in noeud:  # un duel, derrière une porte
		_brancher(noeud, &"vaincu", func() -> void:
			if deroulement != null and not rejoue(noeud):
				deroulement.sur_duel_gagne(PassageMonde.de(noeud).nom, noeud.get("essai")))
	if noeud.has_signal(&"dragon_tue"):
		_brancher(noeud, &"dragon_tue", dire.bind("dragon_tue", "vorndrak"))
	if noeud.has_signal(&"vague_finie") and noeud.has_signal(&"serie_arretee"):
		_brancher(noeud, &"vague_finie", func(numero: int) -> void: dire("vague_finie", str(numero)))
	if noeud.has_signal(&"finie") and noeud.has_signal(&"acte_change"):
		_brancher(noeud, &"finie", func(tenu: bool) -> void:
			if tenu:
				dire("siege_tenu"))


# Une seule fois par nœud et par signal : il peut être retiré puis remis dans l'arbre (la bulle des
# ennemis).
func _brancher(noeud: Node, signal_: StringName, quoi: Callable) -> void:
	var marque := StringName("histoire_ecoute_" + signal_)
	if noeud.has_meta(marque):
		return
	noeud.set_meta(marque, true)
	noeud.connect(signal_, quoi)


func _mort(ennemi: Node) -> void:
	if not is_instance_valid(ennemi) or rejoue(ennemi):
		return
	if ennemi.get("_en_sursis") == true:
		# Peut-être relevé : la mort compte quand elle est achevée (ennemi.gd, achever()).
		ennemi.set_meta(&"histoire_sursis", true)
		if not ennemi.has_meta(&"histoire_achevee"):
			ennemi.set_meta(&"histoire_achevee", true)
			ennemi.personnage.pv_change.connect(_achevee.bind(ennemi))
		return
	ennemi.remove_meta(&"histoire_sursis")
	dire("ennemi_mort", _sorte(ennemi))


func _achevee(pv: int, _pv_max: int, ennemi: Node) -> void:
	if pv <= 0 and is_instance_valid(ennemi) and ennemi.has_meta(&"histoire_sursis") and ennemi.get("_en_sursis") != true \
			and ennemi.get("etat") == ennemi.Etat.MORT and not rejoue(ennemi):  # achevé ; pas le coup qui le tue de nouveau, relevé
		ennemi.remove_meta(&"histoire_sursis")
		dire("ennemi_mort", _sorte(ennemi))


static func _sorte(ennemi: Node) -> String:
	var donnees: Variant = ennemi.get("donnees")
	return str(donnees.get("id", "")) if donnees is Dictionary else ""
