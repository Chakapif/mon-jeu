extends Node
## =============================================================================
## coups_dragons.gd — Qui est touché, et ce que ça lui coûte
## =============================================================================
## LA règle du combat à deux, la même pour toutes les attaques des deux dragons :
## qui se trouve dans la zone dessinée est touché, joueur ou dragon.
##
##   coups.frapper("cethiel", "souffle", dedans)    dedans(point) -> bool : la zone
##   coups.bruler("mur de feu")                     le joueur est dans un feu qui dure
##
## Le joueur paie une part de sa vie, 25 % pour une erreur majeure, 15 % pour une
## mineure, comme contre le boss final. Un dragon perd une part de la sienne, garde
## une plaie qui brûle, et retient le coup : au troisième, « dispute » est émis.
## Réglages : « attaques » et « entre_eux » de duel_dragons.json.

signal dispute
## Un dragon a reçu un coup de l'autre ([param victime] : « cethiel » ou « vorndrak »).
signal entre_eux(victime: String, auteur: String, attaque: String)
signal joueur_touche(auteur: String, attaque: String)

const Etourdissement := preload("res://scripts/etourdissement.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Styles := preload("res://scripts/styles.gd")
const PLAIE := "res://scenes/effets/feu.tscn"
const NOMS := { "cethiel": "Cethiel", "vorndrak": "Vorndrak" }
## Les attaques qui durent plusieurs images : une seule touche par coup.
const QUI_DURENT := ["souffle", "charge"]
## Un double saut passe au-dessus, là où les styles le permettent.
const QU_ON_SAUTE := ["météorite", "piqué"]
const COUPS_AVANT_DISPUTE := 3

var duel: Node               # duel_dragons.gd
var compte := 0              ## coups échangés depuis la dernière dispute
var _touches := {}           # "souffle/joueur" -> vrai, tant que ce souffle dure
var _dans_le_feu := {}       # "mur de feu/joueur" -> {"vu": heure, "paye": heure}
var _feu_dans := 0.0
var _axe_avant := PackedVector3Array()  # Cethiel, au dernier contrôle du feu
var _plaies := {}            # victime -> {"noeud", "reste"}
var _heure := 0.0


func vivre(delta: float) -> void:
	_heure += delta
	var boss: Node3D = duel.cethiel
	if boss == null or boss.phase != boss.Phase.SOUFFLE:
		_oublier("souffle")
	if boss == null or boss.phase != boss.Phase.CHARGE:
		_oublier("charge")
	_feu_dans -= delta
	if _feu_dans <= 0.0:
		_feu_dans = float(duel.reglages["entre_eux"]["feu_tous_les_s"])
		_cethiel_dans_le_feu()
	_entretenir_les_plaies(delta)


func fiche(attaque: String) -> Dictionary:
	return duel.reglages["attaques"][attaque]


## Part de sa vie que le joueur perd.
func prix(attaque: String) -> float:
	return float(ReglagesBossFinal.lire("commun")["punitions"][fiche(attaque)["prix"]]["part_vie"])


## Le coup de [param auteur] tombe : tous ceux qui sont dans la zone le reçoivent, sauf
## lui. Vrai si le joueur est touché.
func frapper(auteur: String, attaque: String, dedans: Callable) -> bool:
	var touche := false
	if duel.joueur != null and dedans.call(duel.joueur.global_position) \
			and not (attaque in QU_ON_SAUTE and Styles.saute_par_dessus(duel.joueur)):
		touche = toucher_le_joueur(auteur, attaque)
	for victime: String in NOMS:
		if victime != auteur and duel.est_la(victime) and points_de(victime).any(func(p: Vector3) -> bool: return dedans.call(p)):
			toucher_un_dragon(victime, auteur, attaque)
	if not touche:
		CoupEvite.juger(get_tree(), dedans, duel.corps(auteur), attaque)
	return touche


## Vrai si le joueur vient de perdre de la vie.
func toucher_le_joueur(auteur: String, attaque: String) -> bool:
	if _deja(attaque, "joueur"):
		return false
	var combat: Node = duel.joueur.get_node("CombatJoueur")
	var stats: Node = combat.stats
	if not combat.est_vivant():
		return false
	get_node("/root/Debug").annoncer_attaque(duel.corps(auteur), attaque)
	var avant: int = stats.pv_courants
	var nom := "%s de %s" % [attaque, NOMS[auteur]]
	# En vol, il frappe de plus en plus fort (vol_vorndrak.gd).
	var part: float = prix(attaque) * (duel.vol.force() if auteur == "vorndrak" else 1.0)
	if fiche(attaque).get("imparable", false):
		if combat.intouchable:
			return false
		combat.derniere_attaque = nom
		stats.blesser(roundi(stats.pv_max * part))
	else:
		combat.recevoir_part_de_vie(part, nom)
	if stats.pv_courants >= avant:
		return false  # bouclier, esquive ou /immortel
	_retenir(attaque, "joueur")
	# Vorndrak seul, Cethiel jamais vue : la place autour du joueur n'est pas mesurée.
	var place: String = "" if duel.espace == null else ", sorties libres %d, place libre %d %%" % [
			duel.espace.sorties(float(duel.reglages["fermer"]["sortie_m"])), roundi(duel.espace.part() * 100.0)]
	duel.noter("%s touche le joueur, vie %d sur %d%s" % [nom, stats.pv_courants, stats.pv_max, place])
	if stats.pv_courants > 0 and fiche(attaque).has("etourdit_s"):
		Etourdissement.appliquer(duel.joueur, float(fiche(attaque)["etourdit_s"]))
	joueur_touche.emit(auteur, attaque)
	return true


## Le joueur est dans un feu qui dure : il paie en entrant, puis s'il y reste. Une attaque qui
## ne dure pas (sans « passage_s ») : un coup, comme un autre.
func bruler(attaque: String) -> bool:
	if fiche(attaque).has("passage_s") and not _nouveau_passage(attaque, "joueur"):
		return false
	return toucher_le_joueur("vorndrak", attaque)


## Elle se blesse toute seule : [param part] de sa vie, jamais jusqu'à en mourir.
func se_blesser(victime: String, part: float, attaque: String) -> void:
	_retirer(victime, part, victime, attaque)


## Un dragon encaisse un coup de l'autre.
func toucher_un_dragon(victime: String, auteur: String, attaque: String) -> void:
	if _deja(attaque, victime):
		return
	_retenir(attaque, victime)
	var sa_fiche := fiche(attaque)
	_retirer(victime, float(sa_fiche["entre_eux"]), auteur, attaque)
	_ouvrir_une_plaie(victime, auteur)
	duel.reagir(victime, sa_fiche)
	duel.noter("%s de %s touche %s" % [attaque, NOMS[auteur], NOMS[victime]])
	entre_eux.emit(victime, auteur, attaque)
	if duel.en_dispute():
		return
	compte += 1
	if compte >= COUPS_AVANT_DISPUTE:
		compte = 0
		dispute.emit()


## Les points du corps que l'on compare à la zone : tout le tour de Cethiel et son dos,
## le corps à frapper de Vorndrak. En l'air, il est trop haut pour une zone au sol.
func points_de(victime: String) -> Array:
	var points := []
	if victime == "cethiel":
		var boss: Node3D = duel.cethiel
		for p: Vector3 in boss._contour(0.0):
			points.append(boss.global_position + p)
		for part: float in [0.0, 0.5, 1.0]:
			points.append(boss.global_position + boss.avant() * lerpf(
					boss.reglages["corps_arriere"], boss.reglages["corps_avant"], part))
		return points
	var cible: Node3D = duel.combat.cible
	points.append(cible.global_position)
	for i in 8:
		points.append(cible.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * cible.rayon_corps)
	return points


func tout_oublier() -> void:
	compte = 0
	_touches.clear()
	_dans_le_feu.clear()
	_axe_avant.clear()
	for victime: String in _plaies.keys():
		_fermer_la_plaie(victime)


# --- Une seule fois par coup ----------------------------------------------------

## Ce souffle ou cette charge a-t-il déjà touché [param victime] ?
func a_touche(attaque: String, victime: String) -> bool:
	return _deja(attaque, victime)


func _deja(attaque: String, victime: String) -> bool:
	return _touches.has(attaque + "/" + victime)


func _retenir(attaque: String, victime: String) -> void:
	if attaque in QUI_DURENT:
		_touches[attaque + "/" + victime] = true


func _oublier(attaque: String) -> void:
	for victime: String in ["joueur", "cethiel", "vorndrak"]:
		_touches.erase(attaque + "/" + victime)


# Vrai en entrant dans le feu, puis toutes les « repete_s » pour le joueur seulement.
func _nouveau_passage(attaque: String, victime: String) -> bool:
	var cle := attaque + "/" + victime
	var passage: Dictionary = _dans_le_feu.get(cle, {"vu": -1000.0, "paye": -1000.0})
	var dehors: bool = _heure - passage["vu"] > float(fiche(attaque)["passage_s"])
	passage["vu"] = _heure
	_dans_le_feu[cle] = passage
	if dehors or victime == "joueur" and _heure - passage["paye"] >= float(fiche(attaque)["repete_s"]):
		passage["paye"] = _heure
		return true
	return false


# --- Cethiel et les feux de Vorndrak ----------------------------------------------

# Elle se brûle en traversant, et laisse un trou derrière elle : la brèche.
func _cethiel_dans_le_feu() -> void:
	if not duel.est_la("cethiel"):
		_axe_avant.clear()
		return
	var boss: Node3D = duel.cethiel
	var axe := PackedVector3Array()
	for part: float in [0.0, 0.5, 1.0]:
		axe.append(boss.global_position + boss.avant() * lerpf(
				boss.reglages["corps_arriere"], boss.reglages["corps_avant"], part))
	var avant := _axe_avant if _axe_avant.size() == axe.size() else axe
	_axe_avant = axe
	var attaques: Node = duel.attaques
	for feux: Array in [[attaques.arcs, "mur de feu"], [attaques.flaques, "flammes du piqué"]]:
		for arc in feux[0]:
			if arc.libre() or not _pres_du_feu(arc, boss.global_position):
				continue
			for i in axe.size():
				if arc.touche(avant[i], axe[i], attaques._horloge, 0.0, 0.0, float(attaques.reglages["mur"]["hauteur_feu_m"])):
					_traverser(arc, feux[1], axe[i])
					break


func _traverser(arc: Node3D, attaque: String, ou: Vector3) -> void:
	var boss: Node3D = duel.cethiel
	arc.percer(ou, float(duel.reglages["entre_eux"]["breche_m"]))
	arc.avancer(duel.attaques._horloge)
	var passage := _nouveau_passage(attaque, "cethiel")
	# Les flammes du piqué qui vient de la toucher : c'est le même coup.
	if not passage or duel.attaques._horloge - arc.debut < float(duel.reglages["entre_eux"]["meme_coup_s"]):
		return
	duel.noter("brèche de Cethiel dans le feu")
	if boss.phase == boss.Phase.CHARGE:
		duel.ouvrir_la_roche(float(duel.reglages["entre_eux"]["breche_en_charge_ouvre_s"]), "charge dans le feu")
	toucher_un_dragon("cethiel", "vorndrak", attaque)


func _pres_du_feu(arc: Node3D, ici: Vector3) -> bool:
	for i in range(0, arc.points.size(), 3):
		if Vector2(arc.points[i].x - ici.x, arc.points[i].z - ici.z).length() < 14.0:
			return true
	return false


# --- Ce que perd un dragon -----------------------------------------------------------

func _retirer(victime: String, part: float, auteur: String, attaque: String) -> void:
	var corps: Node3D = duel.corps(victime)
	var personnage: Personnage = corps.personnage
	var pv_max: int = personnage.obtenir_pv_max()
	var plancher := ceili(pv_max * float(duel.reglages["entre_eux"]["plancher_part"]))
	if victime == "vorndrak":
		plancher = maxi(plancher, maxi(corps.plancher, ceili(pv_max * float(duel.reglages["duel_en_vol"]["plancher_part"]))))
	var perte := mini(roundi(pv_max * part), personnage.obtenir_pv() - plancher)
	if perte <= 0:
		return
	get_node("/root/Debug").annoncer_attaque(duel.corps(auteur), attaque)
	personnage.modifier_pv(-perte)
	if victime == "cethiel":
		corps._barre.actualiser(personnage.obtenir_pv())


# Du feu qui sort du corps, tant qu'elle brûle : lisible sans un mot, sur tout modèle.
func _ouvrir_une_plaie(victime: String, auteur: String) -> void:
	_fermer_la_plaie(victime)
	var reste := float(duel.reglages["entre_eux"]["blessure_s"])
	var effets: GDScript = duel.effets_dragons("plaie")
	if effets != null:
		var corps: Node3D = duel.cethiel if victime == "cethiel" else duel.attaques._dragon.corps()
		var dessin: Node = effets.plaie(corps, auteur, corps.global_transform.affine_inverse() * _ou_saigner(victime), reste)
		if dessin != null:
			_plaies[victime] = {"noeud": dessin, "reste": reste, "suit": true}
			return
	var plaie := Node3D.new()
	plaie.name = "Plaie"
	var feu := (load(PLAIE) as PackedScene).instantiate() as Node3D
	feu.scale = Vector3.ONE * 5.0
	plaie.add_child(feu)
	var lueur := OmniLight3D.new()
	lueur.light_color = Color(1.0, 0.35, 0.1)
	lueur.light_energy = 3.0
	lueur.omni_range = 7.0
	plaie.add_child(lueur)
	add_child(plaie)
	plaie.top_level = true
	_plaies[victime] = {"noeud": plaie, "reste": reste, "suit": false}
	_placer_la_plaie(victime)


func _entretenir_les_plaies(delta: float) -> void:
	for victime: String in _plaies.keys():
		_plaies[victime]["reste"] -= delta
		if _plaies[victime]["reste"] <= 0.0 or not duel.est_la(victime):
			_fermer_la_plaie(victime)
		elif not _plaies[victime]["suit"]:
			_placer_la_plaie(victime)


func _placer_la_plaie(victime: String) -> void:
	(_plaies[victime]["noeud"] as Node3D).global_position = _ou_saigner(victime)


func _ou_saigner(victime: String) -> Vector3:
	if victime == "vorndrak":
		return duel.attaques._dragon.corps().global_position
	var boss: Node3D = duel.cethiel
	return boss.global_position + Vector3.UP * boss.hauteur_visee * 0.6 \
			+ boss.avant().cross(Vector3.UP) * boss.rayon_corps * 0.8


func _fermer_la_plaie(victime: String) -> void:
	if _plaies.has(victime):
		if is_instance_valid(_plaies[victime]["noeud"]):
			_plaies[victime]["noeud"].queue_free()
		_plaies.erase(victime)
