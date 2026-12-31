extends "res://outils/facons_pilote/arc.gd"
## =============================================================================
## tisseombre.gd — La façon « Tisseombre » du pilote de l'alpha
## =============================================================================
## Chargée par outils/pilote_alpha.gd (facon=res://outils/facons_pilote/tisseombre.gd), avec
## les mêmes appels que arc.gd : au_depart, combattre, apres_combat, relacher, aides.
##
## Sans /facon ni aucune commande : il devient Tisseombre comme un joueur, en mettant ses
## points dans la branche « tisseombre » de ses talents (N, l'onglet, un clic sur la case ;
## tisseombre.gd, _sur_l_arbre : un point de sa branche l'éveille). Ses choix, toujours les
## mêmes : Perçant, Contagion, Éclatement, La barre, Tenir, puis la première case permise.
## Avant son premier point (niveau 1), il se bat avec ce qu'il a en main, comme arc.gd.
##
## Au combat, de 5 à 12 m : la malédiction sur une cible qui n'en a pas, Dernier mot sur une
## cible sous le tiers de sa vie (il coûte de sa vie si elle survit), le trait sinon ; la forme
## du Vide devant un grand ennemi ou trois autour, mana au-dessus de 60 %. Jamais L'Abandon :
## la touche de la forme n'est jamais tenue, et jamais appuyée une fois dans la forme. Un coup
## annoncé tout près : Dispersion si elle est sur sa barre et prête, sinon un pas de côté.

const CHOIX := ["tisseombre_trait_percant", "tisseombre_etendre_contagion", "tisseombre_eclater_eclatement",
	"tisseombre_nourrir_barre", "tisseombre_forme_tenir"]
const MAUDIT_S := 6.0
const DERNIER_MOT_SOUS := 0.33
const FORME_MANA := 0.6

var _maudits := {}  # ennemi -> heure de jeu de la malédiction
var _t: Node


func _init(p) -> void:
	super(p)
	nom = "tisseombre"


func _tisseombre() -> Node:
	if _t == null or not is_instance_valid(_t):
		_t = pilote._scene.get_node_or_null("FaconsDeJouer/Tisseombre") if pilote._scene != null else null
		if _t != null and not _t.maudit.is_connected(_sur_maudit):
			_t.maudit.connect(_sur_maudit)
	return _t


func _sur_maudit(cible: Node3D) -> void:
	_maudits[cible] = pilote._temps


## Rien en main : un bâton du sac, sinon une épée (il garde ce qu'il tient déjà).
func au_depart() -> void:
	for id in ["baton", "epee"]:
		if str(pilote._personnage().equipement.obtenir("arme")) == "":
			await _prendre_l_arme(id)
	await placer_les_points()


func _choisir(talents) -> String:
	for id in CHOIX:
		if talents.rang(id) <= 0 and talents.refus(id) == "":
			return id
	for t in talents.talents("tisseombre"):
		var id := str(t.get("id", ""))
		if talents.refus(id) == "":
			return id
	for t in talents.talents():
		var id := str(t.get("id", ""))
		if talents.refus(id) == "":
			return id
	return ""


func placer_les_points() -> void:
	await super()
	var t := _tisseombre()
	if t != null and t.get("_combat") != null and t._combat.facon == t:
		return
	var talents = pilote._joueur_commun.get("talents")
	if talents != null and talents.points_mis("tisseombre") > 0:
		noter("un point dans sa branche, mais pas éveillé")


func _pas(distance: float) -> String:
	if distance < 5.0:
		return "reculer"
	if distance > 12.0:
		return "avancer"
	return ""


func _part_de_vie_de(cible: Node3D) -> float:
	for paire in [["obtenir_pv", "obtenir_pv_max"], ["get_pv", "get_pv_max"]]:
		if cible.has_method(paire[0]) and cible.has_method(paire[1]):
			return float(cible.call(paire[0])) / maxf(1.0, float(cible.call(paire[1])))
	if cible.get("pv") != null and cible.get("pv_max") != null:
		return float(cible.get("pv")) / maxf(1.0, float(cible.get("pv_max")))
	return 1.0


func _mana() -> float:
	var p = pilote._personnage()
	if p.has_method("obtenir_mana") and p.has_method("obtenir_mana_max"):
		return float(p.obtenir_mana()) / maxf(1.0, float(p.obtenir_mana_max()))
	return 0.0


func _autour(rayon: float) -> int:
	var n := 0
	for e in pilote.get_nodes_in_group("ennemis"):
		if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and pilote._distance(e) < rayon:
			n += 1
	return n


func _sort_a_lancer(cible: Node3D, barre: Array) -> Key:
	var t := _tisseombre()
	var combat: Node = _heros().get_node_or_null("CombatJoueur")
	if t == null or combat == null or t.get("_combat") == null or combat.facon != t:
		return super(cible, barre)  # pas encore éveillé : ce qu'il a en main
	if combat.en_action() or (t.has_method("disperse") and t.disperse()):
		return KEY_NONE
	var voulus: Array[String] = []
	var maudit: bool = _maudits.has(cible) and pilote._temps - float(_maudits[cible]) < MAUDIT_S
	if not t.en_forme() and _mana() >= FORME_MANA and (cible.is_in_group("boss") or _autour(12.0) >= 3):
		voulus.append("forme_du_vide")
	if not maudit:
		voulus.append("malediction")
	if _part_de_vie_de(cible) < DERNIER_MOT_SOUS:
		voulus.append("dernier_mot")
	voulus.append("trait_du_vide")
	for id in voulus:
		var i := barre.find(id)
		if i < 0 or not _pret(combat, id):
			continue
		if id == "forme_du_vide" and t.en_forme():
			continue
		return (KEY_1 + i) as Key
	return KEY_NONE


func _esquiver() -> void:
	var t := _tisseombre()
	var combat: Node = _heros().get_node_or_null("CombatJoueur")
	var barre := _barre()
	var i := barre.find("dispersion")
	if t != null and combat != null and combat.facon == t and i >= 0 and _pret(combat, "dispersion"):
		pilote._appuyer(KEY_1 + i)
		return
	super()
