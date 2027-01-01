extends Node
## =============================================================================
## territoire.gd — Où Cethiel et Vorndrak se battent, et ce qui se passe quand on s'en va
## =============================================================================
## Enfant de duel_dragons.gd (« territoire » de duel_dragons.json).
##   CETHIEL   défend le lac et l'accès aux îles : un cercle, sans la cour du château. Le héros dehors,
##             elle finit son coup, revient à sa place et fait face (boss.gd). Un coup parti de
##             l'extérieur ne lui fait rien, et ses blessures remontent aussitôt.
##   VORNDRAK  suit le héros partout (dragon_attaques.gd), sauf dans la cour (« zones_sures » de
##             dragon_attaques.json) : là, il se tient au loin dans le ciel, et reprend dès la sortie.
## Hors combat, la vie des deux remonte (soin_hors_combat.gd) ; jamais tant que le héros se bat au lac. La première fois qu'un héros poursuivi
## entre dans la cour, quelqu'un le dit, une seule fois dans la partie.

const Soin := preload("res://scripts/soin_hors_combat.gd")
const DIT := "vu:le_chateau_protege"

var duel: Node
## Le héros est sorti de la zone de Cethiel : elle ne le combat plus.
var dehors := false
## Le héros est dans la cour : Vorndrak ne l'attaque plus.
var au_chateau := false

var _soin_d_elle := Soin.new()
var _soin_de_lui := Soin.new()
var _attaque_il_y_a := INF  # secondes depuis la dernière attaque de Vorndrak


func _ready() -> void:
	duel.attaque_choisie.connect(func(_nom: String) -> void: _soin_d_elle.coup())
	duel.vol.attaque_lancee.connect(func(_nom: String) -> void: _sur_attaque_de_vorndrak())
	duel.attaques.attaque_annoncee.connect(func(_genre: String) -> void: _sur_attaque_de_vorndrak())


func reglage(nom: String) -> Variant:
	return duel.reglages["territoire"][nom]


func _sur_attaque_de_vorndrak() -> void:
	_soin_de_lui.coup()
	_attaque_il_y_a = 0.0


## Par duel_dragons.gd, à chaque image.
func suivre(delta: float) -> void:
	var ici: Vector3 = duel.joueur.global_position
	var y_est: bool = duel.attaques.en_zone_sure(ici)
	if y_est != au_chateau:
		au_chateau = y_est
		if _engage():
			duel.noter("le héros %s" % ("est au château : Vorndrak se tient au loin" if y_est else "sort du château : Vorndrak reprend"))
	var sorti := not dans_sa_zone(ici, -float(reglage("retour_m")) if dehors else 0.0)
	if sorti != dehors:
		dehors = sorti
		if duel.est_la("cethiel"):
			duel.noter("le héros %s la zone de Cethiel, à %.0f m du lac, en %s" % ["sort de" if dehors else "revient dans", _loin(ici), ici.snappedf(1.0)])
	_attaque_il_y_a += delta
	_soigner(delta)
	if au_chateau and _attaque_il_y_a < float(reglage("poursuivi_s")):
		_dire_l_abri()


func _loin(point: Vector3) -> float:
	var centre: Array = reglage("centre")
	return Vector2(point.x - float(centre[0]), point.z - float(centre[1])).length()


## [param marge] : mètres en plus, ou en moins.
func dans_sa_zone(point: Vector3, marge := 0.0) -> bool:
	return _loin(point) <= float(reglage("rayon_m")) + marge and not duel.attaques.en_zone_sure(point)


## Cethiel vient de recevoir un coup parti de l'extérieur : ses blessures remontent tout de suite.
func coup_de_trop_loin() -> void:
	_soin_d_elle.calme_s = INF


func _engage() -> bool:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	return evenement != null and evenement._cycle_ouvert()


func _soigner(delta: float) -> void:
	if not _engage():
		return
	# Le héros dans sa zone, Cethiel debout : c'est le combat, pour les deux. Vorndrak retiré, blessé,
	# n'y revient qu'à la mort de Cethiel (duel_dragons.gd) : il ne se remet pas pendant ce temps.
	if duel.est_la("cethiel") and not dehors:
		_soin_d_elle.coup()
		_soin_de_lui.coup()
	if duel.est_la("cethiel") and duel.cethiel.has_meta("vie_reglee") \
			and _soin_d_elle.avancer(delta, duel.cethiel.personnage):
		duel.cethiel._barre.actualiser(duel.cethiel.personnage.obtenir_pv())
	var combat: Node = duel.combat
	if combat.situation == combat.Situation.VIVANT and is_instance_valid(combat.cible):
		_soin_de_lui.avancer(delta, combat.cible.personnage, au_chateau)


func _dire_l_abri() -> void:
	var memoire: Variant = get_node("/root/Joueur").histoire
	if memoire.sait(DIT) or not _engage() or not duel.est_la("vorndrak"):
		return
	var histoire: Node = load("res://scripts/histoire/histoire.gd").ici(self)
	var phrase: Dictionary = reglage("phrase_du_chateau")
	if histoire == null or histoire.deroulement == null or memoire.est_mort(str(phrase["qui"])):
		return
	memoire.noter(DIT)
	histoire.deroulement.dire([phrase])
