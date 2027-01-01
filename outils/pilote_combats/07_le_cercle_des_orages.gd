extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 07_le_cercle_des_orages.gd — Quête 7 : le gardien des orages, pour le pilote de l'alpha
## =============================================================================
## Écrit pour le cercle refait (chantier-camp-et-etoiles-8 : lances à planter, la lance allumée,
## l'éclair en main) ; sur un cercle plus ancien, il ne prend pas l'étape (debut rend faux).
## L'idée du pilote du test (scripts/lieux/orages/pilote_orages.gd, « lances », arme « arc »),
## refaite avec les touches seulement, dans le même ordre : seule la foudre fend le gardien.
## La lance allumée par la foudre, il la prend (F tout près) ; une lance en main, il la plante
## près de lui quand elle grésille et qu'il est pris dans son geste (F), s'écarte ; sa roche
## fendue, il la lance (le blocage de la barre). Fendu, ou l'éclair en main (son premier coup
## le fend) : il tire (clic droit pour l'engager, la barre, la touche 1), à 6–12 m. Sinon il
## entame l'armure. Ce qui s'annonce : il en sort de côté
## (W, S, Q, E sans tourner), pare s'il se pare (le blocage de la barre), fuit la zone de la
## foudre ; A et D le gardent tourné vers lui.

const REACTION := 0.35
const MARGE := 0.8
const DE_LOIN_M := [6.0, 12.0]
## Sans vue sur lui depuis tant de secondes (la tour de guet au sud-ouest, une pierre levée) :
## ses tirs n'arrivent plus, et l'onde passe les murs. Il revient vers le milieu par la carte des
## chemins, jusqu'à l'avoir revu REVU_S.
const CACHE_S := 0.5
const REVU_S := 0.4

const Chemin := preload("res://outils/pilote_combats/chemin.gd")

var _lieu: Node3D
var _etat := -1
var _vu_a := 0.0
var _f_a := -100.0
var _fait := ""
var _chemin := Chemin.new()
var _vu_le := -1.0      # dernière fois qu'il l'a vu, rien entre eux
var _cache_le := -1.0   # dernière fois qu'il ne le voyait pas
var _contourne := false


func debut(p, etape: Dictionary) -> bool:
	au_but = false
	var id := str(etape.get("id", ""))
	if id == "elephant":
		# Une chose sur le chemin (en_chemin.gd), qui ne retient jamais l'histoire : laissée dès
		# que le héros est « à la suite » (« depasse » de la fiche). Comme un joueur pressé, il va
		# droit au cercle des orages ; il ne se bat qu'avec ce qui le touche ou l'approche.
		var cercle := lieu_vivant(p, "orages")
		if cercle == null:
			return false
		aller_au_but(p, cercle, Vector3.INF, 20.0, "orages, la bête d'Aldric laissée : droit au cercle")
		return true
	if id in ["nuage", "voix"]:
		# « nuage » : fait à « rayon_m » du cercle (aller_au_lieu.gd) ; « voix » : elle ne parle
		# qu'au héros resté à « rayon_m » (voix_dans_l_orage.gd). Il y va, il y reste.
		var lieu := lieu_vivant(p, str(etape.get("lieu_vivant", "orages")))
		var point := Vector3.INF
		if etape.get("lieu") is Array:
			point = Vector3(float(etape["lieu"][0]), 0.0, float(etape["lieu"][2]))
		if lieu == null and point == Vector3.INF:
			p._noter("orages, %s : ni lieu ni point, le pilote commun joue l'étape" % id)
			return false
		var rayon := float(etape.get("rayon_m", 26.0)) * (0.6 if id == "nuage" else 0.45)
		aller_au_but(p, lieu, point, rayon, "orages, %s : sous le nuage" % id)
		return true
	if id != "gardien":
		return false
	_lieu = _le_cercle(p)
	if _lieu == null:
		p._noter("orages : pas de lieu « orages » sur la carte, le pilote commun joue l'étape")
		return false
	if not _lieu.has_method("_en_main") or _lieu.get("lances") == null:
		p._noter("orages : un cercle sans lances à planter, le pilote commun joue l'étape")
		return false
	var depuis: float = p._temps
	while not vivant(_lieu.get("gardien")) and p._temps - depuis < 20.0:
		await attendre(p, 0.25)
	if not vivant(_lieu.get("gardien")):
		p._noter("orages : pas de gardien debout en %d s (étape du lieu « %s »)" % [roundi(p._temps - depuis), _lieu.get("etape")])
		return false
	viser(p, _lieu.gardien, "le gardien des orages, étape du lieu « %s », %d lances" % [_lieu.etape, _lieu.lances.size()])
	return true


func image(p, _etape: Dictionary) -> bool:
	battement(p, "le combat de l'étape")
	if au_but:
		return tenir_le_but(p)
	if not heros_vivant(p) or not is_instance_valid(_lieu) or not vivant(_lieu.get("gardien")):
		lacher(p)
		return false
	if _lieu.etape == "calme":
		lacher(p)
		return false
	_pv_min = mini(_pv_min, vie(p))
	var lui: Node3D = _lieu.gardien
	p._orienter(lui.global_position - p._joueur.global_position)
	if _lieu.etape != "combat":
		if not _fuir_la_foudre(p):
			_vers(p, lui.global_position)
		return true
	if lui.fait_quoi != _etat:
		_etat = lui.fait_quoi
		_vu_a = p._temps
	_engager(p, lui)
	if p._temps - _vu_a >= REACTION and _sortir_des_coups(p, lui):
		_dire(p, "sort de ses coups")
		return true
	if _fuir_la_foudre(p):
		_dire(p, "fuit la foudre")
		return true
	if _revenir_en_vue(p, lui):
		_dire(p, "caché par un mur : revient au milieu")
		return true
	if lui.fait_quoi == lui.Gardien.FENDU or _lieu.get("eclair_du_heros") != null:
		_dire(p, "tire : fendu, ou l'éclair en main")
		_tirer(p, lui)
		return true
	var allumee := _lance_allumee()
	if allumee != null and _lieu._en_main() == null:
		_dire(p, "va prendre la lance allumée")
		_aller_prendre(p, allumee)
	elif _lieu._en_main() != null:
		_dire(p, "se sert de la lance")
		_se_servir_de_la_lance(p, lui)
	else:
		_dire(p, "entame l'armure")
		_tirer(p, lui)
	return true


func fin(p, _etape: Dictionary) -> void:
	lacher(p)
	if au_but:
		p._noter("orages, au but : %s" % chiffres(p))
		return
	p._noter("orages, gardien : %s ; étape du lieu « %s »" % [chiffres(p), _lieu.get("etape") if is_instance_valid(_lieu) else "?"])


func _le_cercle(p) -> Node3D:
	for n: Node in p.get_nodes_in_group(&"lieux_vivants"):
		if str(n.get("id")) == "orages" and (n as Node3D).is_inside_tree():
			return n
	return null


## Ce qu'il fait, au journal quand ça change (au plus une ligne par changement).
func _dire(_p, quoi: String) -> void:
	if quoi != _fait:
		_fait = quoi
		_compter(quoi)


func _engager(p, lui: Node3D) -> void:
	if p._temps - _clic_a <= CLIC_S or _engagee(p):
		return
	_clic_a = p._temps
	_clics += 1
	var ecran: Vector3 = lui.global_position + Vector3.UP * 1.5
	if not p._camera.is_position_behind(ecran):
		p._clic(p._camera.unproject_position(ecran), MOUSE_BUTTON_RIGHT)


## F, au plus toutes les 0,3 s (prendre une lance, la planter).
func _f(p) -> void:
	if p._temps - _f_a < 0.3:
		return
	_f_a = p._temps
	_compter("F")
	p._appuyer(KEY_F)


func _se_servir_de_la_lance(p, lui: Node3D) -> void:
	var loin := _a_plat(lui.global_position - p._joueur.global_position).length()
	if _lieu.sa_roche_est_fendue():
		if loin > 11.0:
			_vers(p, lui.global_position)
		elif loin < 5.5:
			_vers(p, p._joueur.global_position * 2.0 - lui.global_position)
		else:
			aller_dans(p, Vector3.ZERO)
			if not lui.fait_quoi in [lui.Gardien.LEVE, lui.Gardien.LANCE] or float(lui._reste) < 0.6:
				barre(p, ["blocage"], "lancer la lance")
		return
	if not _elle_gresille():
		if loin < 7.0:
			_vers(p, _au_large(p, lui.global_position))
		else:
			aller_dans(p, Vector3.ZERO)
		return
	if lui.fait_quoi in [lui.Gardien.LEVE, lui.Gardien.SOUFFLE] and loin < 5.5:
		aller_dans(p, Vector3.ZERO)
		_f(p)  # la planter
	elif loin > 4.5:
		_vers(p, lui.global_position)
	else:
		aller_dans(p, Vector3.ZERO)


func _elle_gresille() -> bool:
	return float(_lieu.get("_prochaine")) <= 0.0


func _au_large(p, de_lui: Vector3) -> Vector3:
	var ici: Vector3 = p._joueur.global_position
	var fuite := _a_plat(ici - de_lui).normalized()
	var milieu := _a_plat(ici - _lieu.global_position)
	if milieu.length() > float(_lieu.fiche.get("rayon_m", 20.0)) - 5.0:
		fuite = (milieu.normalized().cross(Vector3.UP) - milieu.normalized() * 0.4).normalized()
	return ici + fuite * 4.0


## Les lances allumées (le cercle refait seulement ; ailleurs, aucune).
func _chargees() -> Dictionary:
	var c: Variant = _lieu.get("chargees")
	return c if c is Dictionary else {}


func _lance_allumee() -> Node3D:
	for lance: Variant in _chargees():
		if is_instance_valid(lance) and lance.libre() and lance.prenable:
			return lance as Node3D
	return null


func _aller_prendre(p, lance: Node3D) -> void:
	if distance(p, lance) > 2.0:
		_vers(p, lance.global_position)
	else:
		aller_dans(p, Vector3.ZERO)
		_f(p)


func _fuir_la_foudre(p) -> bool:
	var zone: Dictionary = _lieu.get("zone") if _lieu.get("zone") is Dictionary else {}
	if zone.is_empty():
		return false
	var ici: Vector3 = p._joueur.global_position
	var rayon := float(zone.get("rayon_heros", zone.get("rayon", 4.0)))
	var reste := float(zone.get("reste", 0.0))
	if zone.get("sur") == p._joueur and zone.has("fige_s") and reste > float(zone["fige_s"]) \
			and _a_plat(ici - _lieu.global_position).length() < float(_lieu.fiche["rayon_m"]):
		return false  # elle le suit encore : il attend qu'elle se fige
	var ecart := _a_plat(ici - (zone.get("point", ici) as Vector3))
	if ecart.length() > rayon + MARGE:
		return false
	if (rayon + MARGE - ecart.length()) / 9.0 < reste - 0.35 \
			and _lieu.gardien.fait_quoi == _lieu.gardien.Gardien.FENDU:
		return false  # il finit ses coups tant qu'il a le temps de sortir
	_vers(p, ici + (ecart.normalized() if ecart.length() > 0.2 else Vector3.RIGHT) * 4.0)
	return true


## Un mur entre eux : il le contourne au lieu de marcher droit dedans. Rend vrai tant qu'il marche.
func _revenir_en_vue(p, lui: Node3D) -> bool:
	if _vu_le < 0.0:
		_vu_le = p._temps
	if _en_vue(p, lui):
		_vu_le = p._temps
	else:
		_cache_le = p._temps
	if _contourne:
		_contourne = p._temps - _cache_le < REVU_S
	elif p._temps - _vu_le >= CACHE_S:
		_contourne = true
		p._noter("orages : gardien caché par un mur, à %.0f m du milieu ; il revient en vue" % distance(p, _lieu))
	if not _contourne:
		return false
	_vers(p, _chemin.pas(p._joueur, _lieu.global_position))
	return true


func _en_vue(p, lui: Node3D) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(p._joueur.global_position + Vector3.UP * 1.0, lui.global_position + Vector3.UP * 1.5)
	rayon.exclude = [p._joueur.get_rid()]
	var choc: Dictionary = p._joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	return choc.is_empty() or choc["collider"] == lui or choc["collider"] is CharacterBody3D


func _sortir_des_coups(p, lui: Node3D) -> bool:
	var ici: Vector3 = p._joueur.global_position
	if not lui.fait_quoi in [lui.Gardien.LEVE, lui.Gardien.LANCE] or not lui.est_dans_la_zone(ici):
		return false
	var combat: Node = p._joueur.get_node("CombatJoueur")
	if lui.se_pare() and _lieu._en_main() == null:
		aller_dans(p, Vector3.ZERO)
		if float(lui._reste) < 0.3 and not combat.bouclier_leve():
			barre(p, ["blocage"], "parer le gardien")
		return true
	var pied: Vector3 = lui._pied
	var sens: Vector3 = lui._sens
	var coup: Dictionary = lui.coup
	var ecart := _a_plat(ici - pied)
	var sortie := ici
	if coup["forme"] == "rond":
		sortie += (ecart.normalized() if ecart.length() > 0.2 else -sens) * (float(coup["portee_m"]) - ecart.length() + MARGE)
	else:
		var cote: Vector3 = sens.cross(Vector3.UP)
		var travers := ecart.dot(cote)
		sortie += cote * (signf(travers) if absf(travers) > 0.05 else 1.0) * (float(coup["largeur_m"]) / 2.0 - absf(travers) + MARGE)
	if _lieu._en_main() != null and _elle_gresille() and not _lieu.sa_roche_est_fendue() and float(lui._reste) > 0.5 \
			and _a_plat(lui.global_position - ici).length() < 5.5:
		_f(p)  # pris dans son geste : la lance plantée avant de partir
	_vers(p, sortie)
	if sortie.distance_to(ici) / 10.0 > float(lui._reste) - 0.1:
		barre(p, ["dash", "roulade"], "sortir d'un coup du gardien")
	return true


## De loin (6 à 12 m du bord de son corps) : il tire, tourné vers lui.
func _tirer(p, lui: Node3D) -> void:
	var rayon_corps: float = float(lui.get("rayon_corps")) if lui.get("rayon_corps") != null else 1.0
	var loin := _a_plat(lui.global_position - p._joueur.global_position).length() - rayon_corps
	var combat: Node = p._joueur.get_node("CombatJoueur")
	if combat.has_method("incante") and combat.incante():
		aller_dans(p, Vector3.ZERO)
		return
	var contact := portee(p) < PORTEE_TIR
	if contact:
		if loin > 1.6:
			_vers(p, lui.global_position)
		else:
			aller_dans(p, Vector3.ZERO)
	elif loin > float(DE_LOIN_M[1]):
		_vers(p, lui.global_position)
	elif loin < float(DE_LOIN_M[0]):
		_vers(p, p._joueur.global_position * 2.0 - lui.global_position)
	else:
		aller_dans(p, Vector3.ZERO)
	if not attaquer_de_la_barre(p) and p._temps - _un_a > TOUCHE_1_S:
		_un_a = p._temps
		p._appuyer(KEY_1)


func _vers(p, point: Vector3) -> void:
	aller_dans(p, point - p._joueur.global_position)


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
