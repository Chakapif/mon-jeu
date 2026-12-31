class_name ExamenDegats
extends Node
## =============================================================================
## examen_degats.gd — « Montre ce que tu sais faire » : 80 % d'un joueur parfait
## =============================================================================
##     var examen := ExamenDegats.new()
##     add_child(examen)
##     examen.fini.connect(func(reussi): ...)
##     examen.ouvrir(cible, 8.0)                             # un miniboss
##     examen.ouvrir(sorcier, 10.0, ReglagesBossFinal.SORCIER)
##
## Le seuil vient des vraies attaques du jeu, enchaînées sans faute avec l'arme de
## référence (rare contre un miniboss, épique contre le Sorcier) au niveau du combat,
## niveau_du_combat() : il suit donc tout changement de leurs dégâts. Le chrono part tout de suite : le
## trajet et les esquives comptent.
##
## vie_pour() donne la vie d'un combattant avec la même référence.
##
## La cible perd sa vie normalement et ne la regagne jamais : raté, ce qui est fait
## reste fait. Elle doit avoir « personnage » (comme les ennemis) ou le signal
## blesse(degats). Des fissures lumineuses la couvrent à l'approche du seuil.

## À la fin du temps, ou dès que la cible meurt (réussi).
signal fini(reussi: bool)
## Le seuil vient d'être passé : pour qui veut conclure sans attendre (fermer()).
signal seuil_atteint

const Resistances := preload("res://scripts/resistances.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Butin := preload("res://scripts/butin.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Fissures := preload("res://scripts/boss_final/commun/fissures.gd")
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")

var cible: Node3D
var seuil := 1.0
var infliges := 0.0
var restant := 0.0

var _ouvert := false
var _pv := 0
var _fissures := Fissures.new()


func ouvrir(la_cible: Node3D, duree_s: float, adversaire := ReglagesBossFinal.MINIBOSS) -> void:
	if _ouvert:
		_fermer_les_yeux()
	cible = la_cible
	restant = duree_s
	infliges = 0.0
	seuil = maxf(seuil_pour(self, duree_s, adversaire, Resistances.de(cible)), 1.0)
	_ouvert = true
	if cible.has_signal("blesse"):
		cible.connect("blesse", _compter)
	else:
		_pv = cible.personnage.obtenir_pv()
		cible.personnage.pv_change.connect(_sur_pv)
	_fissurer()


func ouvert() -> bool:
	return _ouvert


## 0 : rien ; 1 : le seuil est atteint.
func avance() -> float:
	return clampf(infliges / seuil, 0.0, 1.0)


## Termine tout de suite, avec le résultat du moment.
func fermer() -> void:
	if not _ouvert:
		return
	_fermer_les_yeux()
	fini.emit(avance() >= 1.0)


## Termine sans résultat (combat interrompu).
func annuler() -> void:
	if _ouvert:
		_fermer_les_yeux()


## Ce qu'il faut infliger en [param duree_s] secondes, tous joueurs réunis.
## [param resistances] : celles de la cible, pour que le joueur parfait les subisse aussi.
static func seuil_pour(noeud: Node, duree_s: float, adversaire := ReglagesBossFinal.MINIBOSS,
		resistances := {}) -> float:
	return _joueurs(noeud) * float(_reglages()["part"]) \
		* degats_parfaits(_heros_attendu(noeud), duree_s, adversaire, resistances)


## La vie d'un combattant qui doit tenir [param duree_s] secondes face à des joueurs
## moyens (vie_selon_niveau.json), avec l'équipement de référence. À remplacer par
## VieSelonNiveau.vie_pour(joueur, duree, rareté) quand elle prendra une rareté.
static func vie_pour(noeud: Node, duree_s: float, adversaire := ReglagesBossFinal.MINIBOSS,
		resistances := {}) -> int:
	return maxi(roundi(_joueurs(noeud) * _degats(_heros_attendu(noeud), duree_s, adversaire,
		VieSelonNiveau.reglage("part_reelle"), VieSelonNiveau.reglage("part_contact"), resistances)
		* _suit_les_sorts(noeud)), 1)


# La vie suit la force des sorts (vie_suit_les_sorts.gd) : 1.0 tant que la règle est éteinte.
# Seule une vie se multiplie : un seuil (seuil_pour) est ce qu'on doit faire dans une fenêtre
# de quelques secondes, et une ouverture entière n'y tient plus depuis que les sorts se
# rechargent plus lentement (la foudre en 7,6 s au lieu de 3) ; multiplié, le Ver devient
# imbattable (essai 040052 contre 040092).
static func _suit_les_sorts(noeud: Node) -> float:
	if not VieSuitLesSorts.actif():
		return 1.0
	return VieSuitLesSorts.facteur_du_heros(noeud.get_node("/root/Joueur"), niveau_du_combat(noeud))


## Dégâts d'un joueur parfait du niveau de [param personnage], avec l'arme de
## référence.
static func degats_parfaits(personnage: Object, duree_s: float, adversaire := ReglagesBossFinal.MINIBOSS,
		resistances := {}) -> float:
	return _degats(personnage, duree_s, adversaire, 1.0, 1.0, resistances)


## Le niveau que le combat attend. Dans le vrai : « reference.niveau » (commun.json), quel que soit
## celui du héros. Dans un essai, ou sans combat autour : celui du héros.
static func niveau_du_combat(noeud: Node) -> int:
	var attendu := int(ReglagesBossFinal.lire("commun")["reference"]["niveau"])
	var combat := noeud.get_tree().get_first_node_in_group("boss_final")
	if attendu > 0 and combat != null and combat.get("essai") != null and not combat.essai.en_essai:
		return attendu
	return noeud.get_node("/root/Joueur").personnage.obtenir_niveau()


# De la classe du héros, au niveau du combat : ici, rien d'autre ne compte.
static func _heros_attendu(noeud: Node) -> Personnage:
	var heros: Personnage = noeud.get_node("/root/Joueur").personnage
	var niveau := niveau_du_combat(noeud)
	return heros if niveau == heros.obtenir_niveau() else Personnage.depuis_classe("Attendu", heros.obtenir_classe(), niveau)


static func _joueurs(noeud: Node) -> int:
	return maxi(noeud.get_tree().get_nodes_in_group("joueur").size(), 1)


# [param part_sorts] : part de l'enchaînement parfait vraiment faite ; [param contact] :
# part du temps où l'attaque automatique touche. Le plus petit des styles : personne
# n'est désavantagé.
static func _degats(personnage: Object, duree_s: float, adversaire: String, part_sorts: float, contact: float,
		resistances: Dictionary) -> float:
	var resultat := INF
	for style: Dictionary in _reglages()["styles"]:
		var possible := _enchainement(personnage, style, duree_s, ReglagesBossFinal.rarete(adversaire), contact,
			resistances)
		resultat = minf(resultat, part_sorts * possible.x + contact * possible.y)
	return resultat


static func _reglages() -> Dictionary:
	return ReglagesBossFinal.lire("commun")["examen"]


# x : les sorts et les coups ; y : l'attaque automatique, si elle touchait toujours.
static func _enchainement(personnage: Object, style: Dictionary, duree_s: float, rarete: String, contact: float,
		resistances: Dictionary) -> Vector2:
	var niveau: int = personnage.obtenir_niveau() if Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU) else 1
	var arme := int(Catalogue.obtenir_objet(Butin.cle(style["arme"], rarete, niveau))["degats"])
	# Avec les caractéristiques, l'arme seule ne dit plus tout : les seize pièces comptent.
	var complet: bool = Caracteristiques.actif() and personnage is Personnage
	var fiches: Array = []
	for id: String in style["attaques"]:
		var fiche := Catalogue.obtenir_capacite(id).duplicate()
		fiche["degats"] = _coup(personnage, int(fiche["degats"]), arme) if not complet \
			else RegleDegats.coup_de_reference(personnage, int(fiche["degats"]), rarete, fiche, style["arme"])
		fiches.append(fiche)
	var auto := 0
	var intervalle := 0.0
	if Catalogue.systeme_actif("auto_attaque_joueur"):
		# Le tir automatique n'a ses propres dégâts qu'avec la règle des dégâts.
		var propre: String = style["automatique"] if personnage.has_method("degats_de") else ""
		var base := int(Catalogue.reglage("auto_attaque_degats" + propre))
		auto = _coup(personnage, base, arme) if not complet \
			else RegleDegats.coup_de_reference(personnage, base, rarete, {}, style["arme"])
		intervalle = Catalogue.reglage("auto_attaque_intervalle%s_s" % style["automatique"])
	var compte := {}
	for fiche: Dictionary in fiches:
		fiche["degats"] = Resistances.appliquer(resistances, fiche["degats"], fiche.get("element", ""))
	var barre := VieSelonNiveau.enchainer(fiches, duree_s, compte, contact * auto / intervalle if auto > 0 else 0.0)
	return Vector2(barre, VieSelonNiveau.auto_attaques(auto, intervalle, duree_s - compte.get("incantation_s", 0.0)))


# Avec la règle des dégâts (regle_degats.gd), l'arme compte en proportion.
static func _coup(personnage: Object, base: int, arme: int) -> int:
	if personnage.has_method("degats_de"):
		return personnage.degats_de(base, arme)
	return personnage.degats_au_niveau(base) + arme


func _compter(degats: int) -> void:
	var avant := avance()
	infliges += degats
	_montrer()
	if avant < 1.0 and avance() >= 1.0:
		seuil_atteint.emit()


func _sur_pv(pv: int, _pv_max: int) -> void:
	var perdus := _pv - pv
	_pv = pv
	if perdus > 0:
		_compter(perdus)


func _physics_process(delta: float) -> void:
	if not _ouvert:
		return
	restant -= delta
	if not is_instance_valid(cible) or cible.has_method("est_vivant") and not cible.est_vivant():
		_fermer_les_yeux()
		fini.emit(true)
	elif restant <= 0.0:
		fermer()


func _exit_tree() -> void:
	annuler()


func _fermer_les_yeux() -> void:
	_ouvert = false
	_fissures.retirer()
	if not is_instance_valid(cible):
		return
	if cible.has_signal("blesse"):
		if cible.is_connected("blesse", _compter):
			cible.disconnect("blesse", _compter)
	elif cible.personnage.pv_change.is_connected(_sur_pv):
		cible.personnage.pv_change.disconnect(_sur_pv)


# --- Les fissures ---------------------------------------------------------------

func _fissurer() -> void:
	_fissures.poser(cible.get("apparence") if cible.get("apparence") is Node else cible,
		Color(_reglages()["fissures"]["couleur"]))


func _montrer() -> void:
	_fissures.montrer(avance())
