extends Node
## =============================================================================
## coup_automatique.gd — L'arme frappe seule, comme dans WoW
## =============================================================================
## Posé par combat_joueur.gd quand le système "auto_attaque_joueur" est allumé.
## Attaque engagée, cible à portée d'épée et devant : un coup toutes les
## "auto_attaque_intervalle_s" secondes (× le rythme de l'arme), sans touche ni
## mana. Il ne bloque aucune capacité ; dû pendant le geste de l'une d'elles, il
## part juste après.
## Avec un arc ou une arbalète, c'est le tir simple : une flèche à la portée de
## l'arme (celle des tirs), de "auto_attaque_degats_distance", toutes les
## "auto_attaque_intervalle_distance_s" secondes (data/reglages.json).
## Système « combats_dynamiques » : les coups sont plus serrés et le geste remplit
## l'intervalle. Chacun fait d'autant moins de dégâts : le total ne change pas.
## Système « sorts_en_pourcentage » : ce coup serré est le même partout, boss compris.
##
## Choisir une cible n'engage pas l'attaque. Ce qui l'engage : le clic droit sur
## elle, ou une attaque physique (coup, tir, poignards) lancée sur elle ; pas un
## sort magique. Elle passe alors d'une cible à l'autre (clic gauche, Tab), sauf
## vers une créature neutre : celle-là, il faut la vouloir. Elle s'arrête quand
## la cible meurt ou est perdue, et à la mort du héros.
##
## Avec le système « styles », seules certaines armes le font (Styles.frappe_seule),
## et choisir la cible suffit, sauf pour une créature neutre.

const Projectile := preload("res://scripts/projectile.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
## La mêlée : sa portée, son dénivelé et son geste sont repris tels quels.
const PORTEE_DE := "coup_puissant"
const GESTE_DE := "coup_rapide"
## Le tir simple reprend la flèche, la portée et le son de cette capacité.
const TIR_DE := "tir_rapide"
## Demi-angle, devant le héros, où la cible doit se trouver.
const DEMI_ANGLE := 90.0
const DELAI_IMPACT := 0.2
## Durée du geste : le clip est accéléré pour finir avant le coup suivant.
const DUREE_GESTE := 0.6
## Panneau d'essai « sans attente » : plus long que DELAI_IMPACT, sinon le coup
## suivant remplace le précédent avant qu'il porte.
const INTERVALLE_SANS_ATTENTE := 0.25

## Un coup vient de porter.
signal frappe(cible: Node, degats: int)

## L'arme frappe la cible dès qu'elle le peut.
var engagee := false

var _combat: Node  # combat_joueur.gd
var _joueur: CharacterBody3D
var _attente := 0.0   # secondes avant le prochain coup
var _impact := -1.0   # secondes avant que le coup parti porte
var _part := 1.0      # celle du coup parti (combats_dynamiques.gd)
var _serre := 1.0     # part de l'intervalle normal : un coup plus serré pousse moins loin
var _cible: Node3D
var _arme_notee := ""


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()
	_combat.capacite_lancee.connect(_sur_capacite_lancee)
	_combat.stats.pv_change.connect(func(pv: int, _pv_max: int) -> void:
		engagee = engagee and pv > 0)
	var ciblage := _joueur.get_node_or_null("Ciblage")
	if ciblage != null:
		ciblage.attaque_demandee.connect(func(_ennemi: Node3D) -> void: engagee = true)
		ciblage.cible_perdue.connect(func() -> void: engagee = false)
		ciblage.cible_changee.connect(_sur_cible_changee)


func _sur_cible_changee(ennemi: Node3D) -> void:
	if ennemi.has_method("est_neutre") and ennemi.est_neutre():
		engagee = false


func _sur_capacite_lancee(capacite: Dictionary) -> void:
	# Coupé par une esquive, le coup simple repart juste après elle.
	if _impact >= 0.0 and capacite.get("effet", "") in CombatsDynamiques.ESQUIVES and CombatsDynamiques.rythme_vif(get_tree()):
		_impact = -1.0
		_attente = 0.0
	# Un coup simple déjà levé tuerait la proie avant la mise à mort.
	if capacite.get("acheve", false):
		_impact = -1.0
	# Un coup lourd finit de tomber : sinon l'arme repartirait seule en plein élan.
	if capacite.has("retombee_s"):
		_attente = maxf(_attente, float(capacite.get("delai_impact", 0.0)) + float(capacite["retombee_s"]))
	if capacite.get("type", "") == "physique" and capacite.has("degats") \
			and _combat._cible_designee and _combat._cible == _combat._cible_du_clic():
		engagee = true


## Secondes avant le prochain coup.
func attente() -> float:
	return _attente


## Voir combat_joueur.gd, etirer_les_recharges().
func etirer_l_attente(fois: float) -> void:
	_attente *= fois


func _physics_process(delta: float) -> void:
	_attente = maxf(_attente - delta, 0.0)
	if _impact >= 0.0:
		_impact -= delta
		if _impact < 0.0:
			_porter()
	if not _voulue() or _attente > 0.0 or _empeche() or not _atteint(_combat._cible_du_clic()):
		return
	_cible = _combat._cible_du_clic()
	var tir := _tir()
	var joueur := get_node("/root/Joueur")
	var rythme := {"delai_recharge": _coup()["delai_recharge"] if tir.is_empty()
		else _talents().valeur("tir_auto.intervalle", Catalogue.reglage("auto_attaque_intervalle_distance_s"))}
	rythme = joueur.personnage.presser(rythme)
	if _combat.sans_recharge:
		_attente = INTERVALLE_SANS_ATTENTE
	elif _combat.pouvoirs != null:
		_attente = _combat.pouvoirs.recharge(rythme.merged({"effet": "projectile"}))
	else:
		_attente = Styles.valeur(joueur, "cadence_arc", rythme["delai_recharge"])
	var duree := DUREE_GESTE
	_part = 1.0
	_serre = 1.0
	if ForceDesSorts.actif():  # un seul coup partout, boss compris : sa force est dans son tableau
		if CombatsDynamiques.actifs() and not _combat.sans_recharge:
			_serre = ForceDesSorts.serre("contact" if tir.is_empty() else "distance")
			_attente *= _serre
			duree = _attente
	elif CombatsDynamiques.rythme_vif(get_tree()) and not _combat.sans_recharge:
		_part = CombatsDynamiques.reglages()["coup_simple"]["part_epee" if tir.is_empty() else "part_distance"]
		_serre = _part
		_attente *= _part
		duree = _attente
	if joueur.attaque_fixee > 0:
		_part = 1.0  # /degats 1000 : chaque coup fait 1000, au même rythme
	_impact = minf(DELAI_IMPACT, _attente * 0.8)  # une dague pressée porte avant le coup suivant
	_combat._jouer((Catalogue.obtenir_capacite(GESTE_DE).merged(_coup(), true) if tir.is_empty() else tir).get("animation", ""),
		duree)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("auto_attaque" if tir.is_empty() else tir.get("son", ""), _joueur.global_position)


# Avec les styles, choisir un ennemi suffit ; une créature neutre, il faut la vouloir.
func _voulue() -> bool:
	if engagee or not Styles.actif():
		return engagee
	var cible: Node3D = _combat._cible_du_clic()
	return cible != null and not (cible.has_method("est_neutre") and cible.est_neutre())


# Le coup simple de l'arme de mêlée en main : les talents, puis le rythme de l'arme.
func _coup() -> Dictionary:
	var melee := Catalogue.obtenir_capacite(PORTEE_DE)
	return Catalogue.au_rythme_de_l_arme({"id": "auto_attaque", "effet": "frappe", "automatique": true,
		"degats": roundi(_talents().valeur("frappe_auto.degats", Catalogue.reglage("auto_attaque_degats"))),
		"delai_recharge": _talents().valeur("frappe_auto.intervalle", Catalogue.reglage("auto_attaque_intervalle_s")),
		"portee": melee["portee"], "hauteur_max": melee.get("hauteur_max", _combat.HAUTEUR_MELEE)},
		get_node("/root/Joueur").personnage.equipement.obtenir("arme"))


# Ce que tire l'arme à distance en main ; vide avec une arme de mêlée.
func _tir() -> Dictionary:
	var arme: String = get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	var fiche := Catalogue.capacite_selon_arme("coup_rapide", arme)
	if fiche.get("id") != TIR_DE:
		return {}
	return _talents().capacite(fiche.merged({"id": "auto_attaque", "charge": false,
		"degats": roundi(get_node("/root/Joueur").base_automatique(false))}, true), "tir_auto")


func _talents() -> RefCounted:
	return get_node("/root/Joueur").talents


# Mort, étourdi, bouclier levé, vol plané, ou geste d'une capacité (dont
# l'incantation).
func _empeche() -> bool:
	return not Styles.frappe_seule(get_node("/root/Joueur").personnage.equipement.obtenir("arme")) \
		or _combat.pouvoirs != null and _combat.pouvoirs.ultime_en_cours() == "pluie_fleches" \
		or not _combat.est_vivant() or _combat._en_mort() or _combat.en_action() \
		or _combat.has_method("bouclier_leve") and _combat.bouclier_leve() \
		or Etourdissement.est_etourdi(_joueur) \
		or _combat._vol_interdit(Catalogue.obtenir_capacite(PORTEE_DE))


func _en_selle() -> bool:
	var vol := _joueur.get_node_or_null("VolPlane")
	return vol != null and vol.has_method("frappe_en_selle") and vol.frappe_en_selle()


func _atteint(cible: Node3D) -> bool:
	if cible == null or not cible.est_vivant():
		return false
	var tir := _tir()
	var capacite := _coup()
	var vers := cible.global_position - _joueur.global_position
	vers.y = 0.0
	# Sous les pieds ou sur la tête (vol), il n'y a pas de dos ; à cheval non plus : on frappe des deux côtés.
	if vers.length() > 0.5 and not _en_selle() and vers.normalized().dot(_joueur.devant()) < cos(deg_to_rad(DEMI_ANGLE)):
		return false
	if not tir.is_empty():
		return _combat._refus_de_visee(cible, tir) == ""
	return _combat._a_portee(cible, capacite["portee"], capacite.get("hauteur_max", _combat.HAUTEUR_MELEE))


func _porter() -> void:
	_impact = -1.0
	# Mort, étourdi, bouclier levé ou incantation entre le geste et l'impact,
	# ou cible partie : rien.
	if not _combat.est_vivant() or Etourdissement.est_etourdi(_joueur) or _combat.incante() \
			or _combat.has_method("bouclier_leve") and _combat.bouclier_leve() \
			or not is_instance_valid(_cible) or not _atteint(_cible):
		return
	var tir := _tir()
	if not tir.is_empty():
		# La flèche part par le même chemin que les tirs, avec le niveau et le
		# bonus d'arme. Une capacité lancée entre le geste et l'impact attend son
		# propre effet : ce qu'elle a préparé est rendu tel quel.
		var en_cours: Dictionary = _combat._en_cours
		var visee: Node3D = _combat._cible
		var designee: bool = _combat._cible_designee
		_combat._en_cours = tir.merged({"part_du_coup": _part})
		_combat._cible = _cible
		_combat._cible_designee = true
		_combat._tirer()
		if _combat.sorts_talents != null:
			_combat.sorts_talents.arc.compter_une_simple(_combat._en_cours, _cible)
		_combat._en_cours = en_cours
		_combat._cible = visee
		_combat._cible_designee = designee
		return
	var joueur := get_node("/root/Joueur")
	var heros: Personnage = joueur.personnage
	var coup := _coup()
	_noter_le_rythme(coup)
	if coup.has("recul"):  # des coups plus serrés poussent chacun moins loin
		coup["recul"] *= _serre
	# L'arme répartit l'attaque du héros : un coup plus lent frappe plus fort. Fixée par
	# /degats, chaque coup la fait entière, quelle que soit l'arme.
	var entiers: int = joueur.attaque_automatique() if joueur.attaque_fixee > 0 or ForceDesSorts.actif() \
		else heros.degats_portes(coup["degats"], heros.bonus_de_degats(), heros.caracteristique_de({}))
	var facteur := float(_combat._demander(&"facteur", ["auto_attaque"], 1.0))
	var degats := CombatsDynamiques.part(roundi(entiers * facteur), _part)
	if _combat.sorts_talents != null:
		degats = _combat.sorts_talents.epee.force("auto_attaque", _cible, degats)
	var ecart := _joueur.global_position.distance_to(_cible.global_position)
	get_node("/root/Debug").annoncer_coup("auto_attaque")
	var donnes := CoupDonne.porter(_cible, degats)
	Controles.appliquer(_cible, coup, _cible.global_position - _joueur.global_position)
	var touches: Array = [[_cible, donnes, ecart]] + _combat.balayer(_cible, coup, degats)
	Projectile.journaliser(get_tree(), "auto_attaque", _cible, touches)
	var regeneration := _joueur.get_node_or_null("Regeneration")
	if regeneration != null:
		regeneration.signaler_combat()
	frappe.emit(_cible, donnes)
	for t: Array in touches:
		_combat.coup_porte.emit(t[0], t[1])


# Au journal de partie, au premier coup de chaque arme prise en main : son rythme
# explique les nombres qui suivent.
func _noter_le_rythme(coup: Dictionary) -> void:
	var arme: String = get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	if not coup.has("balayage") or arme == _arme_notee:
		return
	_arme_notee = arme
	get_node("/root/Debug").noter("combat", "rythme de l'arme : %s, un coup toutes les %.1f s, balayage %d %%" % [
		arme, coup["delai_recharge"] * _part, roundi(coup["balayage"] * 100.0)])
