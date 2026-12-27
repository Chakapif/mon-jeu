extends "res://scripts/combat_joueur.gd"
## =========================================================================
## combat_action.gd — Le combat de la carte de jeu (#90)
## =========================================================================
## Remplace combat_joueur.gd sur le nœud CombatJoueur quand le système
## "combat_action" est actif (data/systemes.json) : voir installer(), que main.gd
## appelle. Rien ne part tout seul : le joueur se place, frappe, esquive, bloque.
##
##   barre             1 épée, 2 coup puissant, 3 poignards
##   "esquiver" (Maj)  dans la direction tenue, au souffle
##   "bloquer" (R)     maintenue : à l'abri du bouclier ; tapée brièvement : coup de
##                     bouclier
##
## Aucun coût en mana : chaque action a sa recharge, sauf le coup puissant, chargé
## par les coups d'épée qui touchent. Le bouclier arrête tout ce qui vient de devant
## le héros (son cap) ; le reste fait moins mal tant qu'il est levé. Les nombres sont dans
## capacites.json (une entrée par action) et reglages.json. Les améliorations
## choisies en jeu les changent (AMELIORATIONS).
##
## Un CONTRE : frapper un ennemi pendant qu'il prépare son coup (il brille) avec
## une capacité qui a un "multiplicateur_contre".
##
## Pour comparer avec l'épée qui frappe seule : "attaque_automatique": true dans
## data/systemes.json.

## Recharge de n'importe quelle action, bouclier compris, en secondes.
signal recharge_action_change(id: String, restant: float, totale: float)
## La recharge d'une action vient de finir.
signal action_prete(id: String)
signal souffle_change(souffle: float, maximum: float, assez: bool)
## Coups d'épée qui ont touché, sur ceux qu'il faut pour un coup puissant.
signal charge_change(charge: int, totale: int)
signal esquive_refusee
signal blocage_change(actif: bool)
signal contre_possible_change(possible: bool)

const EnnemiAnnonce := preload("res://scripts/ennemi_annonce.gd")
const EffetsCombat := preload("res://scripts/effets_combat.gd")
const MeleeEnnemis := preload("res://scripts/melee_ennemis.gd")
const BarreCombat := preload("res://scripts/barre_combat.gd")
const AlerteCombat := preload("res://scripts/alerte_combat.gd")
const Geste := preload("res://scripts/geste_combat.gd")

const ARME := "coup_rapide"
const PUISSANT := "coup_puissant"
const BOUCLIER := "coup_bouclier"
const BLOCAGE := "blocage"
const ESQUIVE := "esquive"
## Capacité -> champ -> nom de l'amélioration (scripts/ameliorations.gd).
const AMELIORATIONS := {
	ARME: {"degats": "degats_arme", "portee": "portee_arme", "delai_recharge": "cadence_arme"},
	PUISSANT: {"degats": "degats_puissant", "charge": "charge_puissant"},
	BOUCLIER: {"degats": "degats_bouclier", "delai_recharge": "recharge_bouclier"},
	BLOCAGE: {"reduction": "reduction_blocage"},
	ESQUIVE: {"cout_souffle": "cout_esquive"},
}
## Un appui un peu trop tôt est gardé ce temps-là (s).
const MEMOIRE_APPUI := 0.3
## Marge sur la portée au moment de l'impact : la cible a pu bouger (m).
const TOLERANCE := 0.3
## Écart entre deux poignards lancés ensemble (radians).
const ECART_POIGNARDS := 0.16
## En deçà, le héros et un ennemi sont l'un dans l'autre : il s'écarte (m, m/s).
const CONTACT := 0.72
const VITESSE_ECART := 3.0
## Recul du héros quand il bloque un coup (s, m/s).
const DUREE_RECUL := 0.12
const VITESSE_RECUL := 2.5
const COUCHES_SOL := 1       # décor seulement : il traverse les ennemis
const COUCHES_NORMALES := 3  # décor et ennemis

var souffle := 100.0
var geste: Geste
var effets: EffetsCombat

var _chevalier: Node3D
var _camera: Node3D
var _pivot_clavier := 0.0
var _coups_d_epee := 0
var _charge := 0
var _ennemi_proche: Node3D     # le plus proche à portée d'épée
var _contres := []             # ennemis surpris en pleine préparation
var _esquive := {}
var _esquive_reste := 0.0
var _esquive_vitesse := Vector3.ZERO
var _invulnerable := 0.0
var _pause_souffle := 0.0
var _bloque := false
var _blocage_demande := false  # la touche (ou la case) est tenue
var _tenu_au_clavier := false
var _tenu_depuis := 0.0
var _recul_reste := 0.0
var _recul := Vector3.ZERO
var _demandes := {}            # id -> temps restant pour honorer un appui en avance
var _contre_possible := false
var _teinte: ShaderMaterial
var _pieces: Array[Node] = []
var _teinte_arme: ShaderMaterial
var _pieces_arme: Array[Node] = []
var _temps := 0.0


## Prépare la carte [param monde] à ce combat. À appeler avant que ses nœuds ne
## soient prêts (main.gd, _enter_tree).
static func installer(monde: Node3D) -> void:
	monde.get_node("Player/CombatJoueur").set_script(load("res://scripts/combat_action.gd"))
	for ennemi in monde.get_node("Ennemis").get_children():
		var id: String = ennemi.id_pnj
		ennemi.set_script(EnnemiAnnonce)
		ennemi.id_pnj = id
	for script in [EffetsCombat, MeleeEnnemis]:
		monde.add_child(script.new())


func _ready() -> void:
	super()
	_chevalier = _joueur.get_node("Knight")
	_camera = _joueur.get_node("CameraPivot")
	_pivot_clavier = _camera.vitesse_pivot_clavier
	effets = get_tree().get_first_node_in_group("effets_combat")
	effets.camera = _camera.get_node("PitchPivot/SpringArm3D/Camera3D")
	souffle = _souffle_max()

	var squelette: Skeleton3D = _chevalier.find_children("*", "Skeleton3D", true, false)[0]
	_pieces = squelette.find_children("*", "MeshInstance3D", true, false)
	_teinte = effets.creer_teinte()
	geste = Geste.new()
	squelette.add_child(geste)
	_teinte_arme = effets.creer_teinte()
	_tenir_de_base("arme", "handslot.r", Catalogue.obtenir_capacite(ARME)["modele"])
	_tenir_de_base("bouclier", "handslot.l", Catalogue.obtenir_capacite(BLOCAGE)["modele"])


## Relie ce combat à l'écran.
func raccorder(hud: CanvasLayer) -> void:
	var barre := BarreCombat.new()
	add_child(barre)
	barre.configurer(self, hud)
	add_child(AlerteCombat.new())
	effets.prechauffer(_joueur.global_position + HAUTEUR_TIR)


# Les gestes sont joués par geste_combat.gd, par-dessus la course : les
# animations de combat_joueur.gd, qui arrêtent les jambes, ne servent pas ici.
func _preparer_animation() -> void:
	pass


# Sans arme ni bouclier trouvés, il tient ceux de base : ni mains nues, ni abri
# invisible. Les objets équipés sont accrochés par butin_joueur.gd.
func _tenir_de_base(emplacement: String, os: String, chemin: String) -> void:
	var attache := BoneAttachment3D.new()
	attache.name = "Base_" + emplacement
	attache.bone_name = os
	geste.get_parent().add_child(attache)
	attache.add_child((load(chemin) as PackedScene).instantiate())
	var equipement: Equipement = get_node("/root/Joueur").personnage.equipement
	var actualiser := func() -> void:
		attache.visible = equipement.obtenir(emplacement) == ""
		_relever_l_arme.call_deferred()  # après butin_joueur.gd
	equipement.change.connect(actualiser)
	actualiser.call()


# Ce qu'il tient dans la main droite : l'épée brille à mesure qu'elle se charge.
func _relever_l_arme() -> void:
	effets.teinter(_teinte_arme, _pieces_arme.filter(is_instance_valid), Color(0, 0, 0, 0))
	_pieces_arme.clear()
	for attache: BoneAttachment3D in geste.get_parent().find_children("*", "BoneAttachment3D", false, false):
		if attache.visible and attache.bone_name == "handslot.r":
			_pieces_arme.append_array(attache.find_children("*", "MeshInstance3D", true, false))


## Une action, avec les améliorations choisies en jeu ({} si elle n'existe pas).
func action(id: String) -> Dictionary:
	var capacite := Catalogue.obtenir_capacite(id)
	if capacite.is_empty() or not AMELIORATIONS.has(id):
		return capacite
	var modifiee := capacite.duplicate()
	for champ in AMELIORATIONS[id]:
		modifiee[champ] = _valeur(AMELIORATIONS[id][champ], capacite[champ])
	return modifiee


func _valeur(nom: String, base: float) -> float:
	var ameliorations := get_tree().get_first_node_in_group("ameliorations")
	return ameliorations.valeur(nom, base) if ameliorations != null else base


# --- Commandes ----------------------------------------------------------------

func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_echo():
		return
	if evenement.is_action_pressed("esquiver"):
		esquiver()
	elif evenement.is_action_pressed("bloquer"):
		_tenu_au_clavier = true
		tenir_le_blocage(true)
	elif evenement.is_action_released("bloquer"):
		tenir_le_blocage(false)


## La touche de blocage est enfoncée ou relâchée. Le blocage part tout de suite ;
## relâchée aussitôt, c'était un coup de bouclier.
func tenir_le_blocage(tenu: bool) -> void:
	if tenu == _blocage_demande:
		return
	_blocage_demande = tenu
	if tenu:
		_tenu_depuis = 0.0
		# Se protéger passe avant de frapper. Un coup puissant déjà parti va au bout.
		if _occupe > 0.0 and (_effet_dans < 0.0 or not _est_fort(_en_cours)):
			_annuler()
	else:
		_tenu_au_clavier = false
	_actualiser_le_blocage()
	if not tenu and _tenu_depuis <= Catalogue.reglage("appui_bref"):
		lancer(BOUCLIER)


## Un appui en avance de MEMOIRE_APPUI n'est pas perdu : voir _honorer().
func lancer(id: String) -> bool:
	var capacite := action(id)
	if capacite.is_empty() or not est_vivant() or _en_vol():
		return false
	if recharge_restante(id) > MEMOIRE_APPUI or not _bientot_chargee(capacite):
		capacite_refusee.emit(capacite)
		return false
	if not _peut(capacite):
		_demandes[id] = MEMOIRE_APPUI
		return false
	if _vise_mal(capacite):
		return false
	_annuler()
	if capacite.has("multiplicateur_contre"):
		# Appuyé à temps : le coup de ceux-là ne touchera plus.
		_contres = _dans_l_arc(capacite, _direction_visible()).filter(_prepare)
	if capacite.has("charge"):
		_charger(0)
	_demarrer(capacite)
	_actualiser_le_blocage()
	recharge_action_change.emit(id, _recharges[id], capacite["delai_recharge"])
	return true


func _est_fort(capacite: Dictionary) -> bool:
	return capacite.get("interrompt", false)


# Un coup fort coupe un coup simple ou un lancer ; rien ne coupe une esquive.
func _peut(capacite: Dictionary) -> bool:
	if _esquive_reste > 0.0 or recharge_restante(capacite["id"]) > 0.0 \
			or (capacite["id"] == PUISSANT and not _est_charge()):
		return false
	return _occupe <= 0.0 or (_est_fort(capacite) and not _est_fort(_en_cours))


# Pendant un autre geste, l'appui attend la fin du geste.
func _honorer(delta: float) -> void:
	for id in _demandes.keys():
		if id == ESQUIVE or _libre():
			_demandes[id] -= delta
		if _demandes[id] <= 0.0:
			_demandes.erase(id)
		elif id == ESQUIVE and _peut_esquiver():
			_demandes.erase(id)
			esquiver()
		elif id != ESQUIVE and _peut(Catalogue.obtenir_capacite(id)):
			_demandes.erase(id)
			lancer(id)


## Le coup puissant est-il plein ?
func _est_charge() -> bool:
	return _charge >= _charge_totale()


func _charge_totale() -> int:
	return maxi(roundi(action(PUISSANT)["charge"]), 1)


# Vrai aussi quand le coup d'épée en cours peut donner le dernier cran : l'appui est
# alors gardé.
func _bientot_chargee(capacite: Dictionary) -> bool:
	return not capacite.has("charge") or _est_charge() \
		or (_charge == _charge_totale() - 1 and _effet_dans >= 0.0 and _en_cours["id"] == ARME)


func _charger(charge: int) -> void:
	_charge = charge
	annoncer_la_charge()


func annoncer_la_charge() -> void:
	charge_change.emit(_charge, _charge_totale())


func _libre() -> bool:
	return _occupe <= 0.0 and _esquive_reste <= 0.0


## Arrête tout ce qui est en cours : esquive, coup, tir pas encore parti.
func interrompre() -> void:
	_annuler()


func _annuler() -> void:
	_effet_dans = -1.0
	_occupe = 0.0
	_cible = null
	_esquive_reste = 0.0
	_contres = []
	_camera.vitesse_pivot_clavier = _pivot_clavier


# --- Esquive et souffle ----------------------------------------------------------

func _souffle_max() -> float:
	return _valeur("souffle_max", Catalogue.reglage("souffle_max"))


func _assez_de_souffle() -> bool:
	return souffle >= Catalogue.reglage("souffle_minimum")


func _peut_esquiver() -> bool:
	return _esquive_reste <= 0.0 and _assez_de_souffle()


# Secondes avant d'avoir assez de souffle.
func _souffle_dans() -> float:
	return maxf(_pause_souffle, 0.0) \
		+ (Catalogue.reglage("souffle_minimum") - souffle) / Catalogue.reglage("souffle_remontee")


## Interrompt n'importe quelle autre action.
func esquiver() -> bool:
	if not est_vivant() or _en_vol():
		return false
	if not _peut_esquiver():
		if _assez_de_souffle() or _souffle_dans() <= MEMOIRE_APPUI:
			_demandes[ESQUIVE] = MEMOIRE_APPUI
		else:
			effets.texte(_au_dessus(), "À bout de souffle", Color(0.75, 0.8, 0.9), 44)
			esquive_refusee.emit()
		return false
	_annuler()
	_esquive = action(ESQUIVE)
	_esquive_reste = _esquive["duree"]
	_invulnerable = _esquive["invulnerable"]
	souffle = maxf(souffle - float(_esquive["cout_souffle"]), 0.0)
	_pause_souffle = Catalogue.reglage("souffle_pause")
	souffle_change.emit(souffle, _souffle_max(), _assez_de_souffle())

	var avant := _devant()
	var droite := avant.cross(Vector3.UP)
	var direction := avant
	var clip := "Dodge_Forward"
	if Input.is_action_pressed("pivoter_gauche") or Input.is_action_pressed("pas_gauche"):
		direction = -droite
		clip = "Dodge_Left"
	elif Input.is_action_pressed("pivoter_droite") or Input.is_action_pressed("pas_droite"):
		direction = droite
		clip = "Dodge_Right"
	elif Input.is_action_pressed("reculer"):
		direction = -avant
		clip = "Dodge_Backward"
	_esquive_vitesse = direction * (float(_esquive["distance"]) / float(_esquive["duree"]))
	geste.jouer(clip, 0.0, 0.40 / float(_esquive["duree"]), 0.40, true)
	_camera.vitesse_pivot_clavier = 0.0  # il garde son cap, même en tenant A ou D
	effets.poussiere(_joueur.global_position)
	_actualiser_le_blocage()
	capacite_lancee.emit(_esquive)
	return true


## Appelée par player.gd : l'esquive, ou le recul d'un coup bloqué.
func vitesse_imposee(delta: float) -> Vector3:
	if _esquive_reste > 0.0:
		# Départ vif, arrivée douce ; la moyenne vaut 1.
		var part := 1.0 - (_esquive_reste - delta * 0.5) / float(_esquive["duree"])
		return _esquive_vitesse * (1.6 - 1.2 * clampf(part, 0.0, 1.0))
	return _recul if _recul_reste > 0.0 else Vector3.ZERO


# En l'air ou pendant l'esquive, il traverse les ennemis : un saut sort d'un
# encerclement. Il ne reste jamais sur une tête ni dans un corps, il glisse à côté.
func _gerer_les_collisions(delta: float) -> void:
	var traverse := _esquive_reste > 0.0 or not _joueur.is_on_floor()
	if not traverse:
		var genants := _ennemis_a(CONTACT)
		if not genants.is_empty():
			traverse = true
			var ecart := -_vers(genants[0])
			if ecart.length() < 0.01:
				ecart = _devant()
			_joueur.move_and_collide(ecart.normalized() * VITESSE_ECART * delta)
	_joueur.collision_mask = COUCHES_SOL if traverse else COUCHES_NORMALES


# --- Blocage -----------------------------------------------------------------------

func bloque() -> bool:
	return _bloque


func frein() -> float:
	return float(Catalogue.obtenir_capacite(BLOCAGE)["part_vitesse"]) if _bloque else 1.0


# Une esquive, un saut ou un coup en sortent aussitôt ; il reprend si la touche
# est encore tenue.
func _actualiser_le_blocage() -> void:
	var actif := _blocage_demande and est_vivant() and _libre() and _joueur.is_on_floor() \
		and not _en_vol()
	if actif and (not _bloque or not geste.occupe()):
		geste.jouer(Catalogue.obtenir_capacite(BLOCAGE)["animation"], 0.0, 1.0, 1.0, false, true)
	geste.accroupi = actif
	if actif == _bloque:
		return
	_bloque = actif
	if not actif and _libre():
		geste.arreter()
	blocage_change.emit(actif)


## Le bouclier levé couvre un arc devant le héros : son cap, pas l'ennemi qu'il vise.
func _arrive_sur_le_bouclier(venant_de: Vector3) -> bool:
	var a_plat := Vector3(venant_de.x, 0.0, venant_de.z)
	return _bloque and a_plat.length() > 0.01 \
		and rad_to_deg(_devant().angle_to(a_plat)) <= float(Catalogue.obtenir_capacite(BLOCAGE)["arc"]) / 2.0


## Bouclier levé, ce qui passe à côté fait moins mal ; l'armure s'y ajoute, dans la
## limite commune.
func reduction_armure() -> float:
	var armure := super()
	if not _bloque:
		return armure
	return minf(armure + float(action(BLOCAGE)["reduction"]),
		float(Catalogue.reglages_butin()["reduction_armure_max"]))


func recevoir_degats(montant: int, venant_de := Vector3.ZERO, source: Node3D = null) -> void:
	if not est_vivant() or (source != null and source in _contres):
		return
	if _invulnerable > 0.0:
		coup_evite()
	elif _arrive_sur_le_bouclier(venant_de):
		_recul = -Vector3(venant_de.x, 0.0, venant_de.z).normalized() * VITESSE_RECUL
		_recul_reste = DUREE_RECUL
		geste.jouer("Block_Hit", 0.0, 1.6, 0.4)
		effets.coup_bloque(_joueur.global_position, -_recul.normalized())
		get_node("/root/Sons").jouer("blocage")
	else:
		effets.joueur_touche()
		super(montant)


## Un coup est passé à côté grâce à l'esquive ou au saut.
func coup_evite() -> void:
	effets.texte(_au_dessus(), "Esquivé", Color(0.6, 0.85, 1.0), 48)


# --- Coups ------------------------------------------------------------------------------

# Les coups d'épée alternent plusieurs gestes. L'arme portée ajoute ses dégâts
# (bonus_degats) ; un arc remplacerait ici l'effet "balayage" par "projectile".
func _jouer(clip: String) -> void:
	var reglage: Dictionary = _en_cours.get("geste", {})
	var gestes: Array = _en_cours.get("gestes", [])
	if not gestes.is_empty():
		reglage = gestes[_coups_d_epee % gestes.size()]
		clip = reglage["animation"]
		_coups_d_epee += 1
	if clip == "":
		return
	# Accélère ou ralentit le clip pour que son impact tombe au bon moment.
	var delai := float(_en_cours.get("delai_impact", 0.0))
	var debut := float(reglage.get("debut", 0.0))
	var impact := float(reglage.get("impact", debut + delai))
	geste.jouer(clip, debut, (impact - debut) / delai if delai > 0.0 else 1.0,
		float(reglage.get("fin", 10.0)))


func _appliquer_effet() -> void:
	match _en_cours.get("effet", ""):
		"balayage":
			_effet_dans = -1.0
			capacite_appliquee.emit(_en_cours)
			_balayer(_en_cours)
			_contres = []
		"projectile":
			_effet_dans = -1.0
			capacite_appliquee.emit(_en_cours)
			var nombre := roundi(_valeur("nombre_poignards", 1.0))
			for i in nombre:
				_tirer((i - (nombre - 1) / 2.0) * ECART_POIGNARDS)
		_:
			super()


# Frappe tout ce qui est dans l'arc, celui que la traînée montre à l'écran. Un coup
# simple part vers l'ennemi le plus proche, même en courant ; un coup fort part là
# où regarde le chevalier.
func _balayer(coup: Dictionary) -> void:
	var fort := _est_fort(coup)
	var direction := _direction_visible()
	var proche := _plus_proche(coup["portee"] + TOLERANCE)
	if not fort and proche != null:
		direction = _vers(proche)
	var touches := _dans_l_arc(coup, direction)
	touches.sort_custom(func(a, b): return _distance(a) < _distance(b))
	touches = touches.slice(0, coup.get("cibles_max", touches.size()))
	var contre := false
	for ennemi in touches:
		var degats := roundi(coup["degats"]) + bonus_degats
		var etourdi := float(coup.get("etourdissement", 0.0))
		if coup.has("multiplicateur_contre"):
			if ennemi in _contres or _prepare(ennemi):
				contre = true
				degats = roundi(degats * float(coup["multiplicateur_contre"]))
			else:
				etourdi = 0.0  # seul un contre étourdit
		if ennemi.has_method("encaisser"):
			ennemi.encaisser(degats, _vers(ennemi).normalized() * float(coup["recul"]), fort, etourdi)
		else:
			ennemi.subir_degats(degats)
	effets.balayage(_joueur.global_position, atan2(direction.x, direction.z), coup["arc"], coup["portee"],
		Color(1.0, 0.85, 0.2, 1.0) if contre else Color(1.0, 0.75, 0.35, 0.8) if fort \
		else Color(0.85, 0.93, 1.0, 0.5), 0.45 if contre else 0.28 if fort else 0.16)
	if fort:
		effets.coup_fort(_joueur.global_position, touches.size(), contre)
	elif not touches.is_empty():
		geste.figer(effets.ARRET_ARME)
		# Plusieurs ennemis touchés comptent pour un seul coup.
		if not _est_charge():
			_charger(_charge + 1)
			if _est_charge():
				action_prete.emit(PUISSANT)


# En courant, seul le buste se tourne (_regarder_l_ennemi).
func _tourner_vers(direction: Vector3) -> void:
	if not _joueur.en_deplacement:
		super(direction)


# --- À chaque image -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_faire_descendre_les_recharges(delta)
	_invulnerable = maxf(_invulnerable - delta, 0.0)
	_recul_reste -= delta
	_tenu_depuis += delta
	if _tenu_au_clavier and not Input.is_action_pressed("bloquer"):
		tenir_le_blocage(false)  # relâchement jamais reçu (fenêtre quittée)
	if not est_vivant() or _en_vol():
		geste.torsion = 0.0
		_actualiser_le_blocage()
		return

	_reprendre_son_souffle(delta)
	_avancer_l_action(delta)
	_ennemi_proche = _plus_proche(action(ARME)["portee"])
	if Catalogue.systeme_actif("attaque_automatique") and _ennemi_proche != null \
			and not _blocage_demande and _peut(action(ARME)):
		lancer(ARME)
	_honorer(delta)
	_actualiser_le_blocage()
	_gerer_les_collisions(delta)
	_regarder_l_ennemi(delta)
	_annoncer_le_contre()
	effets.teinter(_teinte, _pieces, Color(0.35, 0.65, 1.0, 0.45) if _invulnerable > 0.0 \
		else Color(1.0, 0.1, 0.05, effets.rouge * 0.6))
	_faire_briller_l_epee(delta)


# De plus en plus à chaque cran, puis elle palpite quand le coup puissant est prêt.
func _faire_briller_l_epee(delta: float) -> void:
	_temps += delta
	var part := float(_charge) / _charge_totale()
	var alpha := 0.65 + 0.2 * sin(_temps * 7.0) if part >= 1.0 else part * 0.45
	effets.teinter(_teinte_arme, _pieces_arme, Color(1.0, 0.85, 0.35, alpha))


func _avancer_l_action(delta: float) -> void:
	if _libre():
		return
	if _esquive_reste > 0.0:
		_esquive_reste -= delta
	else:
		_occupe -= delta
		if _effet_dans >= 0.0:
			_effet_dans -= delta
			if _effet_dans < 0.0:
				_appliquer_effet()
	if _libre():
		_annuler()


func _faire_descendre_les_recharges(delta: float) -> void:
	for id in _recharges.keys():
		if _recharges[id] <= 0.0:
			continue
		_recharges[id] = maxf(_recharges[id] - delta, 0.0)
		_signaler_recharge(id)
		recharge_action_change.emit(id, _recharges[id], action(id)["delai_recharge"])
		if _recharges[id] <= 0.0:
			action_prete.emit(id)


func _reprendre_son_souffle(delta: float) -> void:
	_pause_souffle -= delta
	var maximum := _souffle_max()
	if _pause_souffle <= 0.0 and souffle != maximum:
		souffle = minf(souffle + Catalogue.reglage("souffle_remontee") * delta, maximum)
		souffle_change.emit(souffle, maximum, _assez_de_souffle())


# À l'arrêt, le chevalier se tourne vers l'ennemi. En courant, il garde sa route
# et seul son buste se tourne.
func _regarder_l_ennemi(delta: float) -> void:
	geste.en_course = _joueur.en_deplacement or not _joueur.is_on_floor()
	var vu := _ennemi_regarde()
	var torsion := 0.0
	if vu != null and _esquive_reste <= 0.0:
		var angle := atan2(_vers(vu).x, _vers(vu).z)
		if vise_un_ennemi():
			_chevalier.rotation.y = lerp_angle(_chevalier.rotation.y, angle, minf(18.0 * delta, 1.0))
		elif _occupe > 0.0 and not _est_fort(_en_cours):
			torsion = clampf(angle_difference(_chevalier.rotation.y, angle), -1.4, 1.4)
	geste.torsion = lerpf(geste.torsion, torsion, minf(14.0 * delta, 1.0))


# La cible d'un lancer en cours, sinon l'ennemi à portée d'épée.
func _ennemi_regarde() -> Node3D:
	if _occupe > 0.0 and _valide(_cible):
		return _cible
	return _ennemi_proche if _valide(_ennemi_proche) else null


## Lue par player.gd : faux = il ramène le chevalier dans le cap du héros.
func vise_un_ennemi() -> bool:
	return not _joueur.en_deplacement and not _bloque and _esquive_reste <= 0.0 \
		and _ennemi_regarde() != null


# La case du coup puissant s'allume quand un contre est possible.
func _annoncer_le_contre() -> void:
	var possible: bool = _est_charge() \
		and _dans_l_arc(Catalogue.obtenir_capacite(PUISSANT), _direction_visible()).any(_prepare)
	if possible != _contre_possible:
		_contre_possible = possible
		contre_possible_change.emit(possible)


func _sur_pv_change(pv: int, pv_max: int) -> void:
	super(pv, pv_max)
	if pv > 0 or geste == null:
		return
	_annuler()
	_demandes.clear()
	_actualiser_le_blocage()
	geste.arreter()


# --- Petits outils ------------------------------------------------------------------------

func _au_dessus() -> Vector3:
	return _joueur.global_position + Vector3.UP * 2.2


# Là où regarde le chevalier : c'est ce que voit le joueur.
func _direction_visible() -> Vector3:
	return Vector3(sin(_chevalier.rotation.y), 0.0, cos(_chevalier.rotation.y))


func _vers(ennemi: Node3D) -> Vector3:
	var vers := ennemi.global_position - _joueur.global_position
	return Vector3(vers.x, 0.0, vers.z)


# Sans type : un ennemi mort a pu être supprimé entre-temps.
func _valide(ennemi) -> bool:
	return is_instance_valid(ennemi) and ennemi.est_vivant()


func _prepare(ennemi) -> bool:
	return _valide(ennemi) and ennemi.has_method("prepare_un_coup") and ennemi.prepare_un_coup()


func _ennemis_a(portee: float) -> Array:
	return get_tree().get_nodes_in_group("ennemis").filter(func(ennemi):
		return ennemi.est_vivant() and _a_portee(ennemi, portee))


# Un mur protège des coups.
func _dans_l_arc(coup: Dictionary, direction: Vector3) -> Array:
	return _ennemis_a(coup["portee"] + TOLERANCE).filter(func(ennemi):
		return rad_to_deg(direction.angle_to(_vers(ennemi))) <= coup["arc"] / 2.0 and _en_vue(ennemi))


func _plus_proche(portee: float) -> Node3D:
	var meilleur: Node3D = null
	for ennemi in _ennemis_a(portee):
		if (meilleur == null or _distance(ennemi) < _distance(meilleur)) and _en_vue(ennemi):
			meilleur = ennemi
	return meilleur
