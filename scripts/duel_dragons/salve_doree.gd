extends Node
## =============================================================================
## salve_doree.gd — La salve de runes qui suit le héros : on dashe, ou on pare
## =============================================================================
## Contre les deux dragons (système « runes_a_parer »), les cinq runes allumées
## (runes_boss.gd) se changent en or, la couleur de tout ce qui se pare, quittent leur dragon,
## suivent le héros et le touchent à coup sûr. Elles clignotent de plus en plus vite ; quand
## l'or devient plein, il reste « fenetre_s » secondes :
##   PARADE  bouclier levé pendant l'or plein : la salve repart et blesse son dragon ;
##   DASH    parti pendant l'or plein : elle passe à côté.
## Plus tôt ou plus tard, courir, sauter, se cacher : une seule erreur, pour les cinq runes.
##
## Elle ne part que si une réponse reste possible (peut_partir()) : le dash ou le bouclier
## sera revenu, et aucune autre attaque ne tombe au même moment sans réponse elle aussi.
## Réglages : « doree » de runes_boss.json. Purement au service de runes_boss.gd, qui garde le
## décompte et les signaux.

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const CHEMIN_GESTES := "res://scripts/bdd/data/effets_zone.json"
const FEU := "res://scenes/effets/feu.tscn"
const TROP_TOT := 1000.0  # levé ou parti avant l'or plein
const JAMAIS := -1.0

static var _trop_tot_dit := false  # une fois par partie ouverte

enum Suite { RIEN, PASSE, REVIENT }

var runes: Node3D                 # runes_boss.gd
var duel: Node                    # duel_dragons.gd
var fiche := {}
## Secondes depuis le départ de la dernière salve de ce dragon.
var depuis := INF
var _dash := JAMAIS               # secondes avant l'impact où ce geste a commencé
var _bouclier := JAMAIS
var _dashait := false
var _parait := false
var _phase := 0.0
var _de_pres := false             # au corps à corps : des pierres deux fois plus petites
var _suite := Suite.RIEN
var _temps := 0.0
var _depuis_ou: Array[Vector3] = []
var _vers := Vector3.ZERO
var _or: Color
var _vif: Color
var _lampe := OmniLight3D.new()


func _ready() -> void:
	name = "SalveDoree"
	# La lumière sacrée de toutes les parades : on ne choisit pas une autre couleur ici.
	var parer: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_GESTES))["gestes"]["parer"]
	_or = Color(String(parer["lisere"]))
	_vif = Color(String(parer["vif"]))
	_lampe.top_level = true
	_lampe.light_color = _or
	_lampe.omni_range = float(fiche["lampe_m"])
	_lampe.visible = false
	add_child(_lampe)


func reglage(nom: String) -> float:
	return float(fiche[nom])


func _physics_process(delta: float) -> void:
	depuis += delta


# --- Avant de partir ------------------------------------------------------------------

## Y aura-t-il une réponse ? Sinon les runes restent allumées et réessaient.
func peut_partir(joueur: CharacterBody3D) -> bool:
	for autres: Node in get_tree().get_nodes_in_group(&"runes_boss"):
		if autres.doree != null and (autres.doree.depuis < reglage("ecart_salves_s") or autres.doree.en_suite()):
			return false
	var dans := reglage("annonce_s")
	var combat: Node = joueur.get_node("CombatJoueur")
	# Prêts au début de l'or plein, mana comprise : la vraie recharge du héros, en ce moment.
	var dash := _sera_pret(combat, "dash", dans) and _dash_permis(joueur)
	var bouclier: bool = _sera_pret(combat, "blocage", dans)  # la parade sans bouclier a la même recharge
	bouclier = bouclier and not combat.bouclier_leve() and not _sans_bouclier(combat)
	if not dash and not bouclier:
		return false
	# Le dash seul : il lui faut une direction sans feu sur toute sa longueur.
	if not bouclier and duel.espace != null and duel.espace.pret and not _de_la_place_pour_dasher():
		return false
	var tient := float(Catalogue.obtenir_capacite("blocage").get("duree_blocage", 0.0))
	for menace: Array in duel.menaces_a_venir():
		var ecart: float = menace[0] - dans
		if absf(ecart) > reglage("autre_attaque_s"):
			continue
		if menace[1]:  # rien ne la pare : il faudrait deux dashs
			return false
		# Le bouclier levé pour les runes couvre encore ce qui tombe juste après.
		var couvre: bool = bouclier and ecart >= -reglage("fenetre_s") and ecart <= tient - reglage("fenetre_s")
		if not couvre and not (dash and bouclier):
			return false
	return true


# Une façon de jouer qui n'en a pas (le Tisseombre) : seul le dash lui répond.
func _sans_bouclier(combat: Node) -> bool:
	var facon: Node = combat.get("facon")
	return facon != null and facon.has_method("sans_bouclier") and facon.sans_bouclier()


func _de_la_place_pour_dasher() -> bool:
	var long := float(Catalogue.obtenir_capacite("dash").get("distance", 0.0)) + 0.5
	return Array(duel.espace.libre).any(func(m: float) -> bool: return m >= long)


func _sera_pret(combat: Node, geste: String, dans: float) -> bool:
	var capacite: Dictionary = Catalogue.obtenir_capacite(geste)
	return combat.recharge_restante(geste) <= dans - reglage("fenetre_s") \
			and combat.stats.mana_courante >= float(capacite.get("cout_mana", 0))


func _dash_permis(joueur: Node) -> bool:
	var vol: Node = joueur.get_node_or_null("VolPlane")
	return vol == null or not vol.en_vol_de_combat() or vol.has_method("dash_permis") and vol.dash_permis()


# --- L'annonce ---------------------------------------------------------------------------

func partir() -> void:
	depuis = 0.0
	_dash = JAMAIS
	_bouclier = JAMAIS
	_dashait = false
	_parait = false
	_phase = 0.0
	_suite = Suite.RIEN


## Une image de l'annonce, [param reste] secondes avant l'impact.
func mener(joueur: CharacterBody3D, delta: float, reste: float) -> void:
	_retenir_ses_gestes(joueur, reste)
	var fenetre := reglage("fenetre_s")
	var annonce := reglage("annonce_s")
	var but := joueur.global_position + Vector3.UP
	var postes := eventail(joueur)
	for i in runes._runes.size():
		var poste := postes[i]
		var part := smoothstep(0.0, 1.0, (annonce - reste) / maxf(annonce - fenetre, 0.01))
		var ici: Vector3 = runes._departs[i].lerp(poste, part)
		if reste < fenetre:
			var file := 1.0 - reste / fenetre
			ici = poste.lerp(but, file * file)
		runes._runes[i].global_position = ici
	var plein := reste <= fenetre
	_phase += delta * TAU * lerpf(fiche["clignote_hz"][0], fiche["clignote_hz"][1], clampf((annonce - reste) / (annonce - fenetre), 0.0, 1.0))
	_dorer(1.0 if plein else 0.5 - 0.5 * cos(_phase), plein)


## Où elles attendent avant de foncer, toujours sous les yeux du joueur. En éventail du côté de
## leur dragon s'il est devant la caméra et assez loin ; sinon (au corps à corps, ou le dragon
## dans le dos) au-dessus du héros, de face : ni dans un corps, ni derrière la caméra.
func eventail(joueur: Node3D) -> Array[Vector3]:
	var but := joueur.global_position + Vector3.UP
	var vers: Vector3 = (runes._porteur.global_position - joueur.global_position) * Vector3(1, 0, 1)
	vers = vers.normalized() if vers.length() > 0.5 else Vector3.BACK
	var camera := joueur.get_viewport().get_camera_3d()
	var regard := vers
	if camera != null:
		var plat := -camera.global_basis.z * Vector3(1, 0, 1)
		regard = plat.normalized() if plat.length() > 0.1 else vers
	var devant: bool = regard.dot(vers) > 0.6 and runes.distance(joueur) > reglage("approche_m") + 2.0
	var cote := (vers if devant else regard).cross(Vector3.UP)
	var postes: Array[Vector3] = []
	for i in runes._runes.size():
		var rang: float = i - (runes._runes.size() - 1) / 2.0
		if devant:
			postes.append(but + vers * reglage("approche_m") + cote * rang * 1.5 + Vector3.UP * (1.6 - absf(rang) * 0.35))
		else:
			# Écartées sur les côtés, celle du milieu basse : on voit la gueule du dragon et ce qu'il annonce.
			var large := rang * 0.7 + signf(rang) * 1.7
			postes.append(_hors_du_corps(but + cote * large + Vector3.UP * (1.4 if rang == 0.0 else 2.3 - absf(rang) * 0.5), camera))
	_de_pres = not devant
	return postes


# Collé à son dragon, une place peut tomber dans son corps : elle glisse vers la caméra jusqu'à en
# sortir, ou à l'opposé quand il est dans le dos du héros, donc du côté de la caméra. À l'écran,
# elle ne bouge pas ; elle n'est plus cachée.
func _hors_du_corps(poste: Vector3, camera: Camera3D) -> Vector3:
	if camera == null or runes._porteur.distance_bord(poste) > 0.6:
		return poste
	var oeil := camera.global_position
	var devant: bool = runes._porteur.distance_bord(oeil) > runes._porteur.distance_bord(poste)
	var pas := poste.direction_to(oeil) * (0.25 if devant else -0.25)
	for i in 24:
		if runes._porteur.distance_bord(poste) > 0.6 or devant and poste.distance_to(oeil) < 2.5:
			break
		poste += pas
	return poste


## Il a répondu trop tôt : un mot, la première fois seulement.
func expliquer_trop_tot(joueur: Node) -> void:
	var ciblage := joueur.get_node_or_null("Ciblage")
	if _trop_tot_dit or ciblage == null or _dash != TROP_TOT and _bouclier != TROP_TOT:
		return
	_trop_tot_dit = true
	ciblage.message("Trop tôt : attends que l'or cesse de clignoter", 3.0)


func _retenir_ses_gestes(joueur: CharacterBody3D, reste: float) -> void:
	var combat: Node = joueur.get_node("CombatJoueur")
	var dash: bool = combat.en_dash() or combat.pouvoirs != null and combat.pouvoirs.en_esquive()
	var bouclier: bool = combat.bouclier_leve()
	var a := reste if reste <= reglage("fenetre_s") else TROP_TOT
	if dash and not _dashait:
		_dash = a
	if bouclier and not _parait:
		_bouclier = a
	_dashait = dash
	_parait = bouclier


## L'impact : « paree », « dash » ou « touche ».
func verdict(joueur: CharacterBody3D) -> String:
	_retenir_ses_gestes(joueur, 0.0)
	var fenetre := reglage("fenetre_s")
	if joueur.get_node("CombatJoueur").bouclier_leve() and _bouclier >= 0.0 and _bouclier <= fenetre:
		return "paree"
	return "dash" if _dash >= 0.0 and _dash <= fenetre else "touche"


## Pour le journal : quand il a répondu.
func raconter() -> String:
	var dit := []
	for geste: Array in [["bouclier", _bouclier], ["dash", _dash]]:
		if geste[1] == TROP_TOT:
			dit.append("%s trop tôt" % geste[0])
		elif geste[1] >= 0.0:
			dit.append("%s %.2f s avant" % geste)
	return ", ".join(dit) if not dit.is_empty() else "aucune réponse"


# --- Après l'impact ------------------------------------------------------------------------

func en_suite() -> bool:
	return _suite != Suite.RIEN


## La salve continue tout droit derrière lui, ou repart sur son dragon.
func continuer(joueur: CharacterBody3D, renvoyee: bool) -> void:
	_suite = Suite.REVIENT if renvoyee else Suite.PASSE
	_temps = 0.0
	_depuis_ou.clear()
	for rune: Node3D in runes._runes:
		_depuis_ou.append(rune.global_position)
	var fuit: Vector3 = (joueur.global_position - runes._porteur.global_position) * Vector3(1, 0, 1)
	_vers = joueur.global_position + (fuit.normalized() if fuit.length() > 0.5 else Vector3.FORWARD) * 9.0 + Vector3.UP * 0.5


## Vrai quand elle est arrivée.
func suivre(delta: float) -> bool:
	_temps += delta
	var part := _temps / reglage("retour_s")
	var ou: Vector3 = _vers
	if _suite == Suite.REVIENT:
		ou = runes._porteur.global_position + Vector3.UP * float(runes._porteur.hauteur_visee)
	for i in runes._runes.size():
		runes._runes[i].global_position = _depuis_ou[i].lerp(ou, minf(part * part, 1.0))
	_dorer(1.0, true)
	if part < 1.0:
		return false
	EffetsSorts.explosion(runes.get_tree().get_first_node_in_group("joueur").get_parent(), ou, float(runes._reglages["rayon_m"]), FEU)
	var revient := _suite == Suite.REVIENT
	eteindre()
	if revient:
		duel.recevoir_ses_runes("cethiel" if runes._porteur == duel.cethiel else "vorndrak")
		runes.salve_renvoyee.emit()
	return true


# --- L'or ----------------------------------------------------------------------------------

# [param force] : de 0 à 1, où en est le clignotement ; [param plein] : l'instant de répondre.
func _dorer(force: float, plein: bool) -> void:
	var milieu := Vector3.ZERO
	for i in runes._runes.size():
		var gravure: ShaderMaterial = runes._gravures[i]
		# C'est le signe qui brille, pas la pierre : l'or reste de l'or, et la rune se lit.
		gravure.set_shader_parameter("braise", _or)
		gravure.set_shader_parameter("coeur", _or.lerp(_vif, 0.35))
		gravure.set_shader_parameter("chaud", lerpf(reglage("or_eteint"), reglage("or_vif"), force))
		var grandeur := (lerpf(1.15, 1.35, force) if not plein else 1.5) * (0.5 if _de_pres else 1.0)
		runes._runes[i].scale = Vector3.ONE * float(runes._reglages["taille_m"]) * grandeur
		var halo: MeshInstance3D = runes._halos[i]
		halo.visible = true
		halo.material_override.albedo_color = Color(_or, lerpf(0.04, 0.12, force) if not plein else 0.18)
		runes._braises[i].emitting = true
		runes._braises[i].mesh.material.albedo_color = Color(_vif, 0.95)
		milieu += runes._runes[i].global_position / runes._runes.size()
	_lampe.visible = true
	_lampe.global_position = milieu
	_lampe.light_energy = reglage("lampe") * force


## La braise revient, et le dragon garde ses runes éteintes.
func eteindre() -> void:
	_suite = Suite.RIEN
	_lampe.visible = false
	for i in runes._runes.size():
		for nom: String in ["braise", "coeur"]:
			runes._gravures[i].set_shader_parameter(nom, null)  # la valeur du dessin
		runes._halos[i].material_override.albedo_color = Color(runes.LUEUR, 0.6)
		runes._braises[i].mesh.material.albedo_color = Color(1.0, 0.54, 0.235, 0.95)
	runes._peindre()
