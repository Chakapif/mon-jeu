class_name Punitions
extends Node
## =============================================================================
## punitions.gd — Ce que coûte une erreur, et l'esprit qui l'explique
## =============================================================================
##     Punitions.pour(self).appliquer(joueur, "air", "chute")
##
## Esprit déjà acquis : MINEURE (15 % de vie, rattrapable). Pas encore acquis :
## MAJEURE (25 %, 5 s sans agir). Les nombres sont dans commun.json. L'esprit parle
## (voix_esprits.gd) : un indice de plus en plus clair à chaque fois.
##
## Jamais deux punitions à la fois. Après chacune, « protection_s » secondes sans
## aucune autre. appliquer() renvoie alors faux : rien n'est perdu.
##
## Ce script ne DÉPLACE personne : remonter, reposer ou porter le joueur est au
## module, sur le signal commencee. Même quand appliquer() a renvoyé faux, un
## joueur tombé doit être reposé quelque part.

signal commencee(joueur: Node3D, esprit: String, erreur: String, majeure: bool)
signal terminee(joueur: Node3D)

const GROUPE := &"punitions_boss_final"
## Tomber n'est pas un coup : le bouclier magique n'y peut rien.
const CHUTES := ["chute", "ilot_effondre", "bord", "trou", "dos",
	"sol_efface", "bascule", "rayon", "regard", "implosion"]  # contre Sauron
const Etourdissement := preload("res://scripts/etourdissement.gd")

## Les éléments posés dans le Néant.
var acquis: Array = []:
	set(valeur):
		acquis = valeur
		if voix != null:
			voix.acquis = valeur
var voix: VoixEsprits

var _etats := {}          # joueur -> {"reste": s, "protection": s}
var _fois := {}           # "air.chute" -> nombre d'erreurs
var _particulieres := {}  # "eau.touche" -> réglages qui remplacent les communs


## Celles du combat en cours ; sinon de nouvelles, posées sous [param noeud].
static func pour(noeud: Node) -> Punitions:
	var trouvees := noeud.get_tree().get_first_node_in_group(GROUPE) as Punitions
	if trouvees == null:
		trouvees = Punitions.new()
		trouvees.name = "Punitions"
		noeud.add_child(trouvees)
	return trouvees


func _init() -> void:
	add_to_group(GROUPE)
	add_to_group(Etourdissement.SANS_TEXTE)  # des étoiles, aucun mot
	voix = VoixEsprits.new()
	voix.name = "Voix"
	add_child(voix)


## Une erreur qui ne coûte pas comme les autres : regler("eau", "touche",
## {"etourdi_s": 2.0}). Les réglages non cités restent les communs.
func regler(esprit: String, erreur: String, reglages: Dictionary) -> void:
	_particulieres[esprit + "." + erreur] = reglages


## Punit [param joueur], jusqu'à le tuer s'il n'a plus de quoi payer (15 % de vie
## pour une mineure, 25 % pour une majeure). Faux, sans rien faire, s'il est mort, déjà puni ou
## encore protégé.
##
## Au journal de combat, l'attaque s'appelle « air/chute ». [param qui] : le nœud qui
## frappe, ou un nom.
func appliquer(joueur: Node3D, esprit: String, erreur: String, qui = "boss_final") -> bool:
	if not esprit in ReglagesBossFinal.ELEMENTS:
		push_error("punitions.gd : esprit inconnu « %s »" % esprit)
		return false
	var combat := joueur.get_node("CombatJoueur")
	if not combat.est_vivant() or en_cours(joueur) or protege(joueur):
		return false
	# Le bouclier magique (sorts_talents.gd) prend la punition à sa place, et éclate.
	if combat.sorts_talents != null:
		if erreur in CHUTES:
			combat.sorts_talents.ceder()
		elif combat.sorts_talents.arrete_le_coup():
			_etats[joueur] = {"reste": 0.0, "protection": float(ReglagesBossFinal.lire("commun")["punitions"]["protection_s"])}
			return false
	var majeure := not esprit in acquis
	var fiche := _fiche(esprit, erreur, majeure)
	var cle := esprit + "." + erreur
	_fois[cle] = _fois.get(cle, 0) + 1
	voix.dire(esprit, erreur, _fois[cle])
	# La vie d'abord. S'il en reste moins que le prix, on meurt, de la mort normale
	# du jeu : l'esprit ne sauve pas. Ni armure ni bouclier : c'est un prix, pas un
	# coup. Un bijou de vie ne l'augmente pas.
	var personnage: Personnage = get_node("/root/Joueur").personnage
	annoncer(qui, esprit + "/" + erreur)
	combat.stats.blesser(ceili(personnage.pv_max_sans_equipement() * float(fiche["part_vie"])))
	noter("punition %s %s/%s, vie %d" % ["majeure" if majeure else "mineure", esprit, erreur, personnage.obtenir_pv()])
	if not combat.est_vivant():
		return true
	_etats[joueur] = {"reste": float(fiche["duree_s"]), "protection": 0.0}
	if float(fiche["etourdi_s"]) > 0.0:
		combat.interrompre()  # bouclier baissé, sinon l'étourdissement ne prend pas
		Etourdissement.appliquer(joueur, float(fiche["etourdi_s"]))
	commencee.emit(joueur, esprit, erreur, majeure)
	return true


## Une attaque parée. Derrière un bouclier : rien. Avec une arme à deux mains, une
## petite part du prix de l'erreur évitée (« part_deux_mains » de commun.json), une
## seule fois par garde levée : ni étourdissement, ni voix, ni protection. À appeler
## juste après un bloque_le_coup() réussi.
func payer_la_parade(joueur: Node3D, esprit: String, erreur: String, qui = "boss_final") -> void:
	payer_une_part(joueur, float(_fiche(esprit, erreur, not esprit in acquis)["part_vie"]), esprit + "/" + erreur, qui)


## La même chose pour un coup qui n'est pas une punition : [param part_vie], ce qu'il coûte sans parade.
func payer_une_part(joueur: Node3D, part_vie: float, attaque: String, qui = "boss_final") -> void:
	var combat := joueur.get_node("CombatJoueur")
	if not combat.est_vivant() or combat.part_subie() <= 0.0 or combat.parade_payee:
		return
	combat.parade_payee = true
	var part := part_vie * float(ReglagesBossFinal.lire("commun")["punitions"]["part_deux_mains"])
	annoncer(qui, attaque + " (parée)")
	combat.stats.blesser(ceili(get_node("/root/Joueur").personnage.pv_max_sans_equipement() * part))
	noter("parade avec l'arme, %s, vie %d" % [attaque, combat.stats.pv_courants])


## Donne son nom à un coup dans le journal de combat, sinon « origine inconnue ».
## appliquer() le fait déjà. Ne l'appeler que pour un coup qui n'est pas une punition,
## juste avant de blesser :
##     Punitions.annoncer(self, "brulure")
##     combat.recevoir_degats(degats)
static func annoncer(qui, attaque: String) -> void:
	var debug := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Debug")
	# Tant que Debug.annoncer_attaque() n'est pas arrivée (#325), rien.
	if debug != null and debug.has_method("annoncer_attaque"):
		debug.annoncer_attaque(qui, attaque)


## Une ligne « [boss final] » dans le journal de partie (--debug).
static func noter(message: String) -> void:
	var debug := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Debug")
	if debug != null:
		debug.noter("boss final", message)


func en_cours(joueur: Node3D) -> bool:
	return _etats.has(joueur) and _etats[joueur]["reste"] > 0.0


func protege(joueur: Node3D) -> bool:
	return _etats.has(joueur) and _etats[joueur]["protection"] > 0.0


## Tout s'arrête (fin d'un passage, mort) : personne n'est plus puni ni protégé.
## Les erreurs déjà faites restent comptées, pour les indices.
func tout_lever() -> void:
	for joueur in _etats.keys():
		var puni: bool = _etats[joueur]["reste"] > 0.0
		_etats.erase(joueur)
		if puni and is_instance_valid(joueur):
			terminee.emit(joueur)


func _fiche(esprit: String, erreur: String, majeure: bool) -> Dictionary:
	var communes: Dictionary = ReglagesBossFinal.lire("commun")["punitions"]
	return communes["majeure" if majeure else "mineure"].merged(
		_particulieres.get(esprit + "." + erreur, {}), true)


func _physics_process(delta: float) -> void:
	for joueur in _etats.keys():
		if not is_instance_valid(joueur):
			_etats.erase(joueur)
			continue
		var etat: Dictionary = _etats[joueur]
		if etat["reste"] > 0.0:
			etat["reste"] = maxf(etat["reste"] - delta, 0.0)
			if etat["reste"] <= 0.0:
				etat["protection"] = float(ReglagesBossFinal.lire("commun")["punitions"]["protection_s"])
				terminee.emit(joueur)
		else:
			etat["protection"] -= delta
			if etat["protection"] <= 0.0:
				_etats.erase(joueur)
