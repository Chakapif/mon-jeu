extends Node
## =============================================================================
## dragon_combat.gd — Combattre le dragon volant
## =============================================================================
## Enfant "Combat" de scenes/dragon_volant.tscn ; valeurs dans
## bdd/data/dragon_combat.json.
##
## Il se frappe pendant le vol de combat du joueur et la descente (il vient alors
## au contact, face à lui, la tête à portée d'épée) et pendant ses piqués.
## Pendant le vol de combat seulement, il mord au contact et crache des boules de
## feu de loin, jamais les deux à la fois. Sa vie reste entamée d'une fois sur l'autre.
## Paliers, en sixièmes de sa vie : il faut au moins trois vols. En vol, on
## descend au plus à 4, puis 2, puis 0 ; au sol (piqué), à la moitié du tiers en
## cours : 5, 3, 1. Trois vols faits, le sol le laisse à 1 point de vie : il meurt
## en l'air. Le palier atteint en vol, il se bat toujours, sa vie ne bouge plus.
##
## Système "dragon_toujours_ciblable" : il se cible tout le temps et les sorts à
## portée le blessent même haut dans le ciel, avec les mêmes paliers hors vol de
## combat. Personne ne le blesse pendant la scène du sorcier.
##
## Système "dragon_sur_l_ile" : rien de tout cela. Ni vol de combat, ni palier : il se
## pose sur la dernière île (dragon_ile.gd) et se bat au sol.

const Cible := preload("res://scripts/dragon_cible.gd")
const CibleLongue := preload("res://scripts/dragon_cible_longue.gd")
const Ile := preload("res://scripts/dragon_ile.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const Butin := preload("res://scripts/butin.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Projectile := preload("res://scripts/projectile.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Runes := preload("res://scripts/runes_boss.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Metiers := preload("res://scripts/metiers.gd")
## Le dragon vient de mourir (il tombe). Il reviendra : voir revenu.
signal dragon_tue
signal revenu
## Il annonce une « morsure » ou un « crachat » en plein duel, une « mâchoire » au sol.
signal geste_commence(genre: String)
signal coup_porte(genre: String, degats: int)

const CHEMIN_REGLAGES := "res://scripts/bdd/data/dragon_combat.json"
const MESSAGE_AU_SOL := "Il faut l'attaquer en vol"
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")
const MESSAGE_EN_VOL := "Il se posera sur la dernière île"
const MESSAGE_HORS_DE_L_ILE := "Remonte sur l'île pour le toucher"

enum Situation { VIVANT, CHUTE, CADAVRE, DISPARU }

var reglages: Dictionary
var situation := Situation.VIVANT
var cible: CharacterBody3D
var tirage := RandomNumberGenerator.new()
## Son combat au sol (dragon_ile.gd) ; null : il se combat en vol.
var ile: Ile

var _dragon: Path3D
var _attaques: Node
var duel: Node             ## le combat à deux avec Cethiel (duel_dragons.gd), ou null
var _joueur: CharacterBody3D
var _barre: CanvasLayer
var _ancre := Node3D.new()
var _poids := 0.0          ## 0 : sur son cercle
var _duel := false         ## au contact du joueur en l'air
var _transit := 1.0        ## part faite du trajet vers le duel ou vers le cercle
var _depart_transit := Transform3D.IDENTITY
var _poste := Vector3.ZERO ## où il tient sa tête, sans les petits écarts
var _tete := Vector3.ZERO  ## où est sa tête pendant le duel
var _allure := Vector3.ZERO
var _cap := 0.0
var _roulis := 0.0
var _temps_duel := 0.0
var _sans_sol := false   # duel en vol : rien à moins de 80 m sous lui, au journal une fois
var _squelette: Skeleton3D
var _os_tete := -1
var _tete_locale := Vector3.ZERO ## la tête, vue du milieu du corps
var _geste := ""           ## "", "morsure" ou "crachat" : l'annonce en cours
var _geste_temps := 0.0
var _attente_geste := 0.0
var _recul := 0.0          ## de 0 à 1 : tête en arrière
var _decalage_recul := Vector3.ZERO  ## recul de la tête dans la pose en cours
var _visee = null          ## Vector3 : où partira la boule
var _boules: Array[Node3D] = []
var _lueur: Node3D
var _cratere: Node3D       ## où son corps s'écrase
var _palier_note := false  ## le journal a déjà dit que ce vol a atteint le palier
var _touchable_avant := false
var _tir_arrive := ""      ## capacité du projectile qui touche en ce moment
var _image_du_tir := -1
var _pose := Transform3D.IDENTITY
var _sans_coup := 0.0
var _pv_vus := 0
var _temps := 0.0          ## depuis la mort
var _vols := 0             ## vols de combat terminés
var _volait := false
var _depart_chute := Transform3D.IDENTITY
## Pour dire qui a tué : « piqué du dragon vert », ou son nom.
var de_lui := "du dragon vert"
var _effondre_s := 0.0  # posé sur l'île : le temps de s'effondrer
## Tenu par un évènement : ni soin, ni retour après sa mort.
var sans_soin := false
## Mort dans l'évènement, qui l'aurait retiré : son corps reste à fouiller, puis il ne revient pas seul.
var sans_retour := false
## Faux : pour lui, le vol en cours n'en est pas un. Il n'y vient pas, sa vie
## s'arrête au palier du sol, et ce vol n'est pas compté.
var vol_compte := true
## Manche plus forte que la première : multiplient sa vie (paliers compris) et
## ses coups.
var renfort_vie := 1.0
var force := 1.0
var _sol_chute := Vector3.ZERO
var _fin_du_corps := 0.0   ## en secondes depuis la mort ; INF : une fois fouillé


func _ready() -> void:
	add_to_group("dragon_combat")
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	if Catalogue.systeme_actif("dragon_nomme"):
		reglages["nom"] = reglages["nom_propre"]
		de_lui = "de " + String(reglages["nom_propre"])
	tirage.randomize()
	_dragon = get_parent() as Path3D
	_attaques = _dragon.get_node("Attaques")
	if Catalogue.systeme_actif("dragon_sur_l_ile"):
		ile = Ile.new(_dragon, _attaques)
		add_child(ile)
	set_physics_process(false)
	await get_tree().process_frame
	if not is_inside_tree():
		return  # la carte s'est refermée aussitôt
	if ile != null:
		_dragon.teindre(ile.reglages["couleurs"], ile.reglages["lueur"])
	_joueur = get_tree().get_first_node_in_group(_dragon.GROUPE_JOUEUR) as CharacterBody3D
	if _joueur == null:
		return
	_ancre.top_level = true
	add_child(_ancre)
	_barre = BarreBoss.new()
	add_child(_barre)
	_barre.rapetisser(reglages["id"], func() -> Node3D: return cible)
	_creer_la_cible()
	_trouver_la_tete()
	# La gueule qui rougeoie avant un crachat.
	_lueur = EffetsDragons.boule("vorndrak", 0.6, Vector3.ZERO) if EffetsDragons.actif() else _sphere_de_feu(0.9, Color(1.0, 0.25, 0.05, 0.75))
	var eclat := OmniLight3D.new()
	eclat.light_color = Color(EffetsDragons.matiere_de("vorndrak")["feu"]) if EffetsDragons.actif() else Color(1.0, 0.35, 0.1)
	eclat.light_energy = 4.0
	eclat.omni_range = 9.0
	_lueur.add_child(eclat)
	_lueur.visible = false
	_ancre.add_child(_lueur)
	get_tree().node_added.connect(_suivre_un_tir)
	set_physics_process(true)


func _creer_la_cible() -> void:
	cible = Cible.new(reglages) if ile == null else CibleLongue.new(reglages, ile.reglages["corps"])
	cible.set_meta("origine", "en vol")  # fichier de partie
	cible.toujours_ciblable = ile == null and Catalogue.systeme_actif("dragon_toujours_ciblable")
	cible.mort.connect(_mourir)
	cible.coup_dans_le_vide.connect(_dire_qu_il_faut_voler)
	cible.blesse.connect(func(degats: int) -> void:
		_noter("touché par %s : %d dégâts" % [_capacite_qui_frappe(), degats]))
	cible.bloque_par_le_palier.connect(func(degats: int) -> void:
		_noter("coup de %s (%d dégâts) bloqué par le palier de vie" % [_capacite_qui_frappe(), degats])
		# En vol, le coup touche quand même : on l'entend.
		if en_vol_de_combat():
			_attaques._jouer_son("impact", cible.global_position + Vector3.UP))
	add_child(cible)
	Runes.poser(cible, "dragon_volant", func() -> bool: return en_vol_de_combat() or _attaques.est_au_sol())
	if not _attaques.attaque_annoncee.is_connected(_raconter_l_annonce):
		_attaques.attaque_annoncee.connect(_raconter_l_annonce)
	cible.add_collision_exception_with(_joueur)
	_joueur.add_collision_exception_with(cible)
	_pv_vus = cible.personnage.obtenir_pv()
	_barre.definir(cible.personnage.obtenir_nom(), _pv_vus)
	_suivre_le_corps()


func _vol() -> Node:
	return get_tree().get_first_node_in_group("vol_plane")


## Le joueur est en l'air après le tremplin de combat : vol, puis descente,
## jusqu'à ce qu'il touche le sol.
func en_vol_de_combat() -> bool:
	var vol := _vol()
	if vol == null or not vol_compte or ile != null:
		return false
	if vol.has_method("attaques_permises"):
		return vol.attaques_permises()
	return vol.has_method("en_vol_de_combat") and vol.en_vol_de_combat()


func _physics_process(delta: float) -> void:
	match situation:
		Situation.VIVANT:
			_combattre(delta)
		Situation.CHUTE:
			_chuter(delta)
		Situation.CADAVRE, Situation.DISPARU:
			_attendre(delta)


func _combattre(delta: float) -> void:
	if ile == null:
		_combattre_en_vol(delta)
	else:
		ile.avancer(_joueur, delta)
		cible.au_sol = ile.pose()
		_rendre_touchable(ile.se_frappe())
	_suivre_le_corps()
	_suivre_la_vie(delta)


func _rendre_touchable(oui: bool) -> void:
	cible.touchable = oui
	if oui and not _touchable_avant:
		_regler_la_vie()
	_touchable_avant = oui


func _combattre_en_vol(delta: float) -> void:
	var en_vol := en_vol_de_combat()
	cible.au_sol = _attaques.est_au_sol()
	_rendre_touchable(not _scene_en_cours() and not Coulisses.y_est(_dragon) if cible.toujours_ciblable
			else en_vol or _attaques.est_au_sol())
	if _volait != en_vol:
		_noter("début du vol" if en_vol else "fin du vol")
	if _volait and not en_vol:
		_vols += 1
	_volait = en_vol
	var sixiemes: Array = reglages["paliers_en_vol_sixiemes" if en_vol else "paliers_au_sol_sixiemes"]
	cible.plancher = roundi(cible.personnage.obtenir_pv_max()
			* float(sixiemes[mini(_vols, sixiemes.size() - 1)]) / 6.0)
	cible.prochaine_etape = "quand il se sera posé" if en_vol else "quand il aura décollé"
	if not en_vol:
		cible.plancher = maxi(cible.plancher, 1)
	if duel != null:
		cible.plancher = duel.plancher_de_vorndrak()  # aucun palier : chaque coup compte
		cible.fois = float(duel.reglages["duel_en_vol"]["en_vol_fois"]) if en_vol else 1.0
	var au_palier: bool = en_vol and cible.plancher > 0 \
			and cible.personnage.obtenir_pv() <= cible.plancher
	if au_palier and not _palier_note:
		_noter("au palier de vie de ce vol")
	_palier_note = au_palier
	var vol := _vol()
	# Il vient dès le décollage, avant qu'on puisse le frapper.
	_affronter(en_vol or vol_compte and vol != null and vol.has_method("en_l_air_pour_combattre")
			and vol.en_l_air_pour_combattre(), delta)
	_attaquer(delta)


func _suivre_la_vie(delta: float) -> void:
	var pv: int = cible.personnage.obtenir_pv()
	if pv < _pv_vus:
		_sans_coup = 0.0
		_attaques.dragon_touche.emit(_pv_vus - pv, pv, cible.personnage.obtenir_pv_max())
	_pv_vus = pv
	var pv_max: int = cible.personnage.obtenir_pv_max()
	_sans_coup += delta
	if not sans_soin and not (duel != null and duel.retire()) and pv < pv_max and _sans_coup >= reglages["soin_apres_s"]:
		get_node("/root/Debug").annoncer_soin(cible.personnage, "retour au calme")
		cible.personnage.definir_pv(pv_max)
		_vols = 0
		_pv_vus = pv_max
		pv = pv_max
	_barre.actualiser(pv)
	if ile != null:
		_barre.visible = ile.pose()
		return
	var ciblage := _joueur.get_node_or_null("Ciblage")
	_barre.visible = cible.touchable if not cible.toujours_ciblable else en_vol_de_combat() \
			or _attaques.est_au_sol() or ciblage != null and ciblage.cible_actuelle() == cible


## Ce qu'il faut garder d'une partie à l'autre : [vie, vols de combat finis].
## Vide tant qu'il n'est pas là ou qu'il est mort.
func vie_gardee() -> Array:
	if situation != Situation.VIVANT or not is_instance_valid(cible):
		return []
	return [cible.personnage.obtenir_pv(), _vols]


## La part de sa vie qui lui reste (1 : intact), et la lui rendre. Une part ne se fausse
## pas quand le niveau du héros, et donc sa vie, a changé entre-temps.
func part_de_vie() -> float:
	return float(cible.personnage.obtenir_pv()) / cible.personnage.obtenir_pv_max()


func reprendre_part(part: float) -> void:
	reprendre_vie()  # sa vie entière pour ce niveau, d'abord
	reprendre_vie(roundi(cible.personnage.obtenir_pv_max() * clampf(part, 0.0, 1.0)))


## Lui rend la vie gardée ; [param pv] négatif : toute sa vie.
func reprendre_vie(pv := -1, vols := 0) -> void:
	if situation != Situation.VIVANT or not is_instance_valid(cible):
		return
	_regler_la_vie()
	var pv_max: int = cible.personnage.obtenir_pv_max()
	_pv_vus = pv_max if pv < 0 else clampi(pv, 1, pv_max)
	get_node("/root/Debug").annoncer_soin(cible.personnage, "vie reprise")
	cible.personnage.definir_pv(_pv_vus)
	_vols = vols
	_sans_coup = 0.0
	_barre.actualiser(_pv_vus)


# Pendant que le joueur est en l'air, il quitte son cercle pour venir au contact ;
# à l'atterrissage, il y retourne. Toujours en volant vers l'avant ou en battant
# des ailes face au joueur : ni glissade à l'envers, ni demi-tour net.
func _affronter(en_l_air: bool, delta: float) -> void:
	var fiche: Dictionary = reglages["vol"]
	if en_l_air != _duel:
		_duel = en_l_air
		_depart_transit = _dragon.corps().global_transform.orthonormalized()
		_cap = atan2(_depart_transit.basis.z.x, _depart_transit.basis.z.z)
		_transit = 0.0
		_allure = Vector3.ZERO
		_temps_duel = 0.0
		_decalage_recul = Vector3.ZERO
		if _duel:
			_tete_locale = _mesurer_la_tete(fiche)
			var devant: Vector3 = _joueur.devant() if _joueur.has_method("devant") \
					else -_joueur.global_basis.z
			_poste = _joueur.global_position + devant * float(fiche["distance_m"])
	elif not _duel and _poids <= 0.0:
		return
	_transit = minf(_transit + delta / float(fiche["rejoint_en_s" if _duel else "repart_en_s"]), 1.0)
	_poids = 1.0
	if _duel:
		_tete_locale = _tete_locale.lerp(_mesurer_la_tete(fiche), minf(2.0 * delta, 1.0))
		var but := _but_du_duel(delta, fiche)
		if duel != null and _transit >= 1.0 and duel.vol.mener(delta):
			_dragon.imposer(_pose, _poids)  # il charge : vol_vorndrak.gd le conduit
			return
		if _transit < 1.0:
			var vers := _joueur.global_position - but
			var face := Basis(Vector3.UP, atan2(vers.x, vers.z))
			_voler_vers(Transform3D(face, but - face * _tete_locale), delta, fiche)
			_tete = _pose * _tete_locale
		else:
			_tenir_face_au_joueur(but, delta, fiche)
	else:
		var cercle: Transform3D = _dragon._suiveur.global_transform \
				* Transform3D(Basis(Vector3.BACK, deg_to_rad(_dragon.inclinaison_deg)))
		_voler_vers(cercle.orthonormalized(), delta, fiche)
		if _transit >= 1.0:
			_poids = 0.0
	_dragon.imposer(_pose, _poids)


# Où tenir sa tête : il ne fuit pas quand on approche, il suit quand on
# s'éloigne (moins vite que le joueur), et se balance un peu de côté.
func _but_du_duel(delta: float, fiche: Dictionary) -> Vector3:
	var joueur := _joueur.global_position
	var ecart := Vector3(_poste.x - joueur.x, 0.0, _poste.z - joueur.z)
	var distance := ecart.length()
	var voulue := clampf(distance, float(fiche["distance_min_m"]),
			float(fiche["distance_m"]) + float(fiche["tolerance_m"]))
	var sens := ecart / distance if distance > 0.01 else Vector3.BACK
	_poste = joueur + sens * voulue
	_temps_duel += delta
	var but := _poste + Vector3.UP.cross(sens) * float(fiche["ecart_lateral_m"]) \
			* sin(TAU * _temps_duel / float(fiche["periode_ecart_s"]))
	but.y = joueur.y + 1.0 - (duel.vol.plus_bas() if duel != null else 0.0)
	# Rien à moins de 80 m dessous : aucun sol à garder sous lui. Le prendre pour son propre
	# point le faisait monter de « hauteur_min_m » au-dessus du joueur, hors de portée d'épée,
	# et plus le joueur montait vers lui, plus il montait. Hors du duel, rien ne change.
	var sol: Variant = _attaques.sol_sous(but) if duel != null else _attaques._sol(but)
	if (sol == null) != _sans_sol:
		_sans_sol = sol == null
		if _sans_sol:
			duel.noter("Vorndrak en vol : aucun sol à moins de 80 m sous lui, il reste à la hauteur du joueur")
	if sol != null and sol.y < joueur.y + 5.0:
		but.y = maxf(but.y, sol.y + (duel.vol.reglage("hauteur_min_m") if duel != null else float(fiche["garde_sol_m"])))
	return but


# Trajet courbe : il part dans le sens de sa tête et arrive dans le sens voulu.
func _voler_vers(arrivee: Transform3D, delta: float, fiche: Dictionary) -> void:
	var a := _depart_transit.origin
	var d := arrivee.origin
	var elan := minf(a.distance_to(d) * 0.4, 20.0)
	var b := a + _depart_transit.basis.z * elan
	var c := d - arrivee.basis.z * elan
	var part := smoothstep(0.0, 1.0, _transit)
	var avant := a.bezier_derivative(b, c, d, part)
	if avant.length() < 0.5:
		avant = arrivee.basis.z
	var plat := Vector2(avant.x, avant.z).length()
	_orienter(atan2(avant.x, avant.z), clampf(-atan2(avant.y, plat), -0.6, 0.6),
			0.0, delta, fiche)
	_pose.origin = a.bezier_interpolate(b, c, d, part)
	# La fin du trajet rejoint exactement l'attitude d'arrivée.
	_pose.basis = _pose.basis.slerp(arrivee.basis, smoothstep(0.7, 1.0, _transit))


func _tenir_face_au_joueur(but: Vector3, delta: float, fiche: Dictionary) -> void:
	if _geste != "" or _recul > 0.0:
		_allure = Vector3.ZERO
		_reculer_la_tete()
		return
	_decalage_recul = Vector3.ZERO
	var a_plat := Vector3(but.x - _tete.x, 0.0, but.z - _tete.z)
	_allure = _allure.move_toward((a_plat * 6.0).limit_length(fiche["vitesse_m_s"]), 40.0 * delta)
	_tete += _allure * delta
	_tete.y = move_toward(_tete.y, but.y, float(fiche["vitesse_verticale_m_s"]) * delta)
	var vers := _joueur.global_position - _pose.origin
	# Il s'incline du côté où il se déplace.
	var lateral := _allure.dot(Vector3(cos(_cap), 0.0, -sin(_cap)))
	_orienter(atan2(vers.x, vers.z), deg_to_rad(-float(fiche["cabre_deg"])), -lateral * 0.06,
			delta, fiche)
	_pose.origin = _tete - _pose.basis * _tete_locale


# Tête en arrière et museau levé, selon « _recul ».
func _reculer_la_tete() -> void:
	var fiche: Dictionary = reglages["vol"]
	_pose.basis = Basis(Vector3.UP, _cap) \
			* Basis(Vector3.RIGHT, deg_to_rad(-float(fiche["cabre_deg"]) - 20.0 * _recul))
	var face := Vector3(sin(_cap), 0.0, cos(_cap))
	_decalage_recul = -face * float(fiche["attaques"]["morsure"]["recul_m"]) * _recul
	_pose.origin = _tete - _pose.basis * _tete_locale + _decalage_recul


# --- Attaques en vol ------------------------------------------------------------

func _attaquer(delta: float) -> void:
	var fiches: Dictionary = reglages["vol"]["attaques"]
	var vol := _vol()
	if _geste == "":
		_recul = maxf(_recul - delta / 0.3, 0.0)
	# Ni pendant la montée, ni pendant la descente, ni au sol.
	if not (_duel and _transit >= 1.0 and vol != null and vol.has_method("en_vol_de_combat")
			and vol.en_vol_de_combat()):
		_arreter_les_attaques()
		_attente_geste = float(fiches["premiere_s"])
		if duel != null and (vol == null or not vol.has_method("en_vol_de_combat") or not vol.en_vol_de_combat()):
			duel.vol.arreter()
		return
	_suivre_les_boules(fiches["crachat"])
	if duel != null and duel.vol.occupe() and not duel.vol.crache():
		_geste = ""
		return
	var face := Vector3(sin(_cap), 0.0, cos(_cap))
	if _geste == "":
		if duel != null:
			return  # à deux, vol_vorndrak.gd choisit
		_attente_geste -= delta
		if _attente_geste > 0.0:
			return
		var distance := _joueur.global_position.distance_to(_tete)
		if distance > float(fiches["crachat"]["au_dela_m"]):
			_geste = "crachat"
		elif distance <= float(fiches["morsure"]["portee_m"]):
			_geste = "morsure"
		else:
			return
		_geste_temps = 0.0
		_visee = null
		_dragon.souffler()  # la gueule s'ouvre
		geste_commence.emit(_geste)
	var fiche: Dictionary = fiches[_geste]
	_geste_temps += delta
	var annonce := float(fiche["annonce_s"])
	_recul = minf(_geste_temps / annonce, 1.0)
	if _geste == "crachat":
		if _visee == null and _geste_temps >= annonce - float(fiche["visee_avant_tir_s"]):
			_visee = _joueur.global_position + Vector3.UP if duel == null \
					else duel.vol.ou_viser(_tete, float(fiche["visee_avant_tir_s"]), float(fiche["vitesse_m_s"]))
		_lueur.global_position = _tete
		_lueur.visible = true
	if _geste_temps < annonce:
		return
	if _geste == "morsure":
		_mordre(face, fiche)
	else:
		_cracher(face, fiche)
	_attente_geste = AutoAttaque.intervalle(fiche) - annonce
	var fini := _geste
	_geste = ""
	if duel != null:
		duel.vol.geste_fini(fini)
	_lueur.visible = false
	_dragon.battre()


# Devant lui seulement : reculer ou passer sur le côté suffit.
func _mordre(face: Vector3, fiche: Dictionary) -> void:
	var vers := _joueur.global_position + Vector3.UP - _tete
	var plat := Vector3(vers.x, 0.0, vers.z)
	if plat.length() <= float(fiche["portee_m"]) and absf(vers.y) <= float(fiche["hauteur_m"]) \
			and rad_to_deg(face.angle_to(plat)) <= float(fiche["angle_deg"]):
		_blesser("morsure", fiche)


# La boule file droit : projectile.gd la porte, la zone qui blesse est la sphère
# qu'on voit.
func _cracher(face: Vector3, fiche: Dictionary) -> void:
	var depart := _tete + face * 0.5
	var boule := Projectile.new()
	boule.direction = (Vector3(_visee) - depart).normalized()
	boule.vitesse = fiche["vitesse_m_s"]
	boule.portee = fiche["portee_m"]
	boule.masque = 0
	boule.position = depart
	boule.add_to_group("boules_dragon")
	if EffetsDragons.actif():
		boule.add_child(EffetsDragons.boule("vorndrak", float(fiche["rayon_m"]), boule.direction))
	else:
		boule.add_child(_sphere_de_feu(float(fiche["rayon_m"]), Color(1.0, 0.45, 0.05, 0.8)))
		boule.add_child(_sphere_de_feu(float(fiche["rayon_m"]) * 0.55, Color(1.0, 0.85, 0.3)))
	_joueur.get_parent().add_child(boule)
	_boules.append(boule)
	_attaques._jouer_son("dragon_impact", depart)


func _suivre_les_boules(fiche: Dictionary) -> void:
	for i in range(_boules.size() - 1, -1, -1):
		if not is_instance_valid(_boules[i]) or _boules[i].is_queued_for_deletion():
			_boules.remove_at(i)
		# 0,4 : le corps du joueur touche le bord de la boule.
		elif _boules[i].global_position.distance_to(_joueur.global_position + Vector3.UP) \
				<= float(fiche["rayon_m"]) + 0.4:
			if EffetsDragons.actif():
				EffetsDragons.eclater(_joueur.get_parent(), "vorndrak", _boules[i].global_position, fiche["rayon_m"])
			_boules[i].queue_free()
			_boules.remove_at(i)
			_blesser("crachat", fiche)


# Des auto-attaques : la valeur commune, sauf « degats_part » dans la fiche.
func _blesser(genre: String, fiche: Dictionary) -> void:
	if duel != null:
		var avant: int = _joueur.get_node("StatsVitales").pv_courants
		duel.coups.toucher_le_joueur("vorndrak", genre)
		coup_porte.emit(genre, avant - _joueur.get_node("StatsVitales").pv_courants)
		return
	annoncer_attaque(genre)
	coup_porte.emit(genre, AutoAttaque.frapper(_joueur, _reference(), float(fiche.get("degats_part", -1.0)), force,
		genre + " " + de_lui))


func _arreter_les_attaques() -> void:
	if _geste != "":
		_dragon.battre()
	_geste = ""
	if _lueur != null:
		_lueur.visible = false
	for boule in _boules:
		if is_instance_valid(boule):
			boule.queue_free()
	_boules.clear()


func _sphere_de_feu(rayon: float, couleur: Color) -> MeshInstance3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur
	if couleur.a < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var forme := SphereMesh.new()
	forme.radius = rayon
	forme.height = rayon * 2.0
	forme.material = matiere
	var boule := MeshInstance3D.new()
	boule.mesh = forme
	return boule


# Tourne la tête vers [param cap] sans dépasser « virage_deg_s », en s'inclinant.
func _orienter(cap: float, tangage: float, penche: float, delta: float,
		fiche: Dictionary) -> void:
	var ancien := _cap
	_cap = rotate_toward(_cap, cap, deg_to_rad(fiche["virage_deg_s"]) * delta)
	var roulis := clampf(penche + angle_difference(ancien, _cap) / maxf(delta, 0.001) * 0.25,
			-0.5, 0.5)
	_roulis = lerpf(_roulis, roulis, minf(4.0 * delta, 1.0))
	_pose.basis = Basis(Vector3.UP, _cap) * Basis(Vector3.RIGHT, tangage) \
			* Basis(Vector3.BACK, _roulis)


func _trouver_la_tete() -> void:
	var trouves := _dragon.find_children("*", "Skeleton3D", true, false)
	if trouves.is_empty():
		return
	_squelette = trouves[0]
	var nom: String = reglages["vol"]["os_tete"]
	_os_tete = _squelette.find_bone(nom)
	if _os_tete < 0:
		_os_tete = _squelette.find_bone(nom.replace(".", "_"))


# Le modèle est très long : on vise et on frappe sa tête, pas son milieu.
func _mesurer_la_tete(fiche: Dictionary) -> Vector3:
	if _os_tete < 0:
		var repli: Array = fiche["tete_repli"]
		return Vector3(repli[0], repli[1], repli[2])
	var monde := _squelette.global_transform * _squelette.get_bone_global_pose(_os_tete).origin
	return _dragon.corps().global_transform.affine_inverse() * monde


# L'origine de la cible est 1 m sous ce qu'on frappe : la tête pendant le duel,
# sinon le milieu du corps ; quand il est descendu, elle est au sol, là où l'épée
# et les tirs la cherchent.
func _suivre_le_corps() -> void:
	var corps: Vector3 = _dragon.corps().global_position
	if _duel:
		var tete: Vector3 = _dragon.corps().global_transform * _tete_locale
		# Le point visé ne suit pas le recul de la morsure : l'épée reste à
		# portée pendant tout le geste, sans toucher à l'animation.
		tete -= _decalage_recul
		cible.global_position = corps.lerp(tete, smoothstep(0.0, 1.0, _transit)) + Vector3.DOWN
		return
	if ile != null:
		cible.rotation.y = ile.cap()
		cible.global_position = ile.sol() if ile.pose() else corps + Vector3.DOWN
		return
	var sol: Vector3 = _attaques._sol(corps)
	var y: float = corps.y - 1.0
	if corps.y - sol.y < float(_dragon.hauteur_posee()) + 3.0:
		y = sol.y
	cible.global_position = Vector3(corps.x, y, corps.z)


func _scene_en_cours() -> bool:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	return evenement != null and evenement.scene_en_cours()


# L'équipement pour lequel il est réglé (regle_degats.json).
func _reference() -> String:
	return RegleDegats.rarete_de_reference(reglages["id"], reglages["famille"])


# Sa vie suit le niveau du joueur (trois tiers d'un vol) ; la part déjà retirée
# reste retirée.
func _regler_la_vie() -> void:
	# Sans « part_reelle » : trois vols d'un joueur qui ne rate rien.
	var base := VieSelonNiveau.vie_dragon(_joueur, _reference()) if Catalogue.systeme_actif("vie_selon_niveau") \
			else int(reglages["points_de_vie"])
	base = roundi(base * VieSuitLesSorts.facteur_du_heros(get_node("/root/Joueur")))
	var du_final := VieSelonNiveau.vie_du_final(_joueur, "dragon" if ile == null else "dragon_ile")
	var voulue := du_final if du_final > 0 else roundi(base * renfort_vie * (duel.part_de_vie_de_vorndrak() if duel != null else 1.0))
	var ancienne: int = cible.personnage.obtenir_pv_max()
	if voulue == ancienne:
		return
	var reste := roundi(float(cible.personnage.obtenir_pv()) * voulue / ancienne)
	get_node("/root/Debug").annoncer_soin(cible.personnage, "niveau du joueur")
	cible.personnage.definir_pv_max(voulue)
	cible.personnage.definir_pv(reste)
	_pv_vus = reste
	_barre.definir(cible.personnage.obtenir_nom(), voulue)
	_barre.actualiser(reste)


# --- Journal ----------------------------------------------------------------

## Aussi appelé par dragon_attaques.gd, dont le feu ne connaît pas la cible.
func annoncer_attaque(genre: String) -> void:
	get_node("/root/Debug").annoncer_attaque(cible, genre)


# L'histoire du dragon (debug_historique.gd).
func _raconter_l_annonce(genre: String) -> void:
	get_node("/root/Debug").raconter(cible, "annonce : " + genre)


# Une ligne « [combat] » : avec sa vie et où est le joueur.
func _noter(quoi: String) -> void:
	_attaques._journal("%s %s ; vie %d/%d, joueur %s" % [get_node("/root/Debug").id_de(cible), quoi,
			cible.personnage.obtenir_pv(), cible.personnage.obtenir_pv_max(),
			"en vol" if en_vol_de_combat() else "au sol"])


# Un projectile touche après le geste : on retient son nom quand il arrive.
func _suivre_un_tir(noeud: Node) -> void:
	if noeud is Projectile and noeud.is_in_group("projectiles_joueur"):
		noeud.arrive.connect(func(_point: Vector3) -> void:
			_tir_arrive = noeud.son
			_image_du_tir = Engine.get_physics_frames())


func _capacite_qui_frappe() -> String:
	if _image_du_tir == Engine.get_physics_frames():
		return _tir_arrive
	var armes := _joueur.get_node_or_null("CombatJoueur")
	var en_cours = armes.get("_en_cours") if armes != null else null
	return str(en_cours.get("id", "?")) if en_cours is Dictionary else "?"


func _dire_qu_il_faut_voler() -> void:
	if ile != null:
		if ile.etat != Ile.Etat.ARRIVE:
			_joueur.get_node("Ciblage").message(MESSAGE_HORS_DE_L_ILE if ile.pose() else MESSAGE_EN_VOL)
		return
	# En vol, rien à dire : c'est le palier qui arrête le coup. À deux, on le blesse aussi du sol.
	if en_vol_de_combat() or duel != null:
		return
	if cible.toujours_ciblable:
		if not cible.touchable:
			return
		# Au palier : le coup porte et s'entend, sans baisser la vie.
		_attaques._jouer_son("impact", cible.global_position)
	var ciblage := _joueur.get_node_or_null("Ciblage")
	if ciblage != null:
		ciblage.message(MESSAGE_AU_SOL)


# --- Mort ---------------------------------------------------------------------

func _mourir() -> void:
	situation = Situation.CHUTE
	_cratere = null
	_temps = 0.0
	_poids = 0.0
	_duel = false
	_recul = 0.0
	_arreter_les_attaques()
	if ile != null:
		ile.coups.effacer()
	_barre.visible = false
	_attaques.arreter()   # tout le feu s'éteint
	_attaques._journal("mort du dragon volant en %s" % _attaques._lieu(_dragon.corps().global_position))
	dragon_tue.emit()
	_attaques.dragon_mort.emit()
	_depart_chute = _dragon.corps().global_transform
	_dragon.mourir(float(reglages["chute_s"]))
	_sol_chute = _point_de_chute(_depart_chute.origin)
	if _meurt_sur_l_ile():
		_effondre_s = _dragon.s_effondrer()


## Où son corps s'écrase : par terre, à ciel ouvert (système « chute_au_sol »). Sans lui,
## un endroit accessible à pied sous le dragon, jamais au fond du lac.
func _point_de_chute(depuis: Vector3) -> Vector3:
	if _meurt_sur_l_ile():
		return ile.sol()
	if Catalogue.systeme_actif("chute_au_sol"):
		var libre := _terrain_libre(depuis)
		if libre.is_finite():
			return libre
		_attaques._journal("dragon volant : aucune place libre au sol sous %s" % _attaques._lieu(depuis))
	var point: Vector3 = _attaques._sol(depuis)
	if _attaques._passe_par_le_lac(point, point):
		point = _attaques._sol(_attaques._bord_du_lac(point) + Vector3.UP * 30.0)
	var navigation := Navigation.pour(self)
	var chemin: PackedVector3Array = navigation.chemin(_attaques._sol(_joueur.global_position), point)
	return _attaques._sol(chemin[-1] + Vector3.UP) if not chemin.is_empty() else point


# Le terrain dégagé le plus proche, en s'éloignant rond après rond ; Vector3.INF s'il n'y
# en a pas. Le chemin à pied part de là où le héros revient après sa mort : parti de sous
# le héros en vol, donc d'une île ou d'un toit, il finissait toujours sur le toit d'une tour.
func _terrain_libre(depuis: Vector3) -> Vector3:
	var fiche: Dictionary = reglages["chute_au_sol"]
	var pas: float = fiche["pas_m"]
	var navigation := Navigation.pour(self)
	var pieds: Vector3 = _joueur.get_node("RetourAuSpawn")._point_de_depart()
	var essais := int(fiche["chemins_max"])
	for degage: float in fiche["degage_m"]:
		for rond in int(float(fiche["loin_max_m"]) / pas) + 1:
			var combien := maxi(1, rond * 6)
			for i in combien:
				var point := _a_ciel_ouvert(depuis + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / combien) * rond * pas)
				if not point.is_finite() or not _degage(point, degage, float(fiche["denivele_m"])):
					continue
				var chemin: PackedVector3Array = navigation.chemin(pieds, point)
				if chemin.is_empty() or chemin[-1].distance_to(point) <= float(fiche["a_pied_m"]):
					return point
				essais -= 1  # chercher un chemin prend du temps
				if essais <= 0:
					return Vector3.INF
	return Vector3.INF


# Le sol en ce point s'il n'a rien au-dessus de lui (île, tour, pont), sinon Vector3.INF.
func _a_ciel_ouvert(point: Vector3) -> Vector3:
	var ciel: Vector3 = _attaques._sol(Vector3(point.x, float(reglages["chute_au_sol"]["ciel_m"]), point.z))
	if absf(ciel.y - _attaques._hauteur_du_sol(point.x, point.z)) > 0.1 or _attaques._passe_par_le_lac(ciel, ciel):
		return Vector3.INF
	return ciel


func _degage(point: Vector3, rayon: float, denivele: float) -> bool:
	for i in 8:
		var bord := _a_ciel_ouvert(point + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * rayon)
		if not bord.is_finite() or absf(bord.y - point.y) > denivele:
			return false
	return true


## Vrai pendant qu'il tombe, mort : son corps n'est pas encore par terre.
func tombe() -> bool:
	return situation == Situation.CHUTE


func _meurt_sur_l_ile() -> bool:
	return ile != null and ile.pose()


func _chuter(delta: float) -> void:
	_temps += delta
	if _meurt_sur_l_ile():  # déjà au sol : son geste suffit
		if _temps >= _effondre_s:
			_s_ecraser()
		return
	var part := minf(_temps / float(reglages["chute_s"]), 1.0)
	var bas: Vector3 = _sol_chute + Vector3.UP * _dragon.hauteur_couchee()
	var ou := _depart_chute.origin.lerp(bas, part * part)
	if Catalogue.systeme_actif("chute_au_sol"):  # il s'écarte d'abord, puis tombe à côté de ce qu'il survolait
		var ecart := 1.0 - pow(1.0 - part, 3.0)
		ou.x = lerpf(_depart_chute.origin.x, bas.x, ecart)
		ou.z = lerpf(_depart_chute.origin.z, bas.z, ecart)
	ou += Vector3(sin(part * TAU * 2.0), 0.0, 1.0 - cos(part * TAU * 2.0)) * 5.0 * (1.0 - part)
	var basis := Basis(Vector3.UP, part * TAU * 3.0) * Basis(Vector3.RIGHT, 0.7 * (1.0 - part)) \
			* _depart_chute.basis.orthonormalized()
	_dragon.imposer(Transform3D(basis, ou), 1.0)
	_suivre_le_corps()
	# Le sol tremble et se fend juste avant qu'il le touche.
	if EffetsDragons.actif() and _cratere == null and _temps >= float(reglages["chute_s"]) - 0.5:
		_ancre.global_position = _sol_chute
		_cratere = EffetsDragons.annoncer(_ancre, "chute", "vorndrak", EffetsDragons.tour_rond(_sol_chute, 8.0), _sol_chute, 0.5,
				{"eau": float(_attaques.reglages["mur"]["niveau_eau_m"])})
	if part >= 1.0:
		_s_ecraser()


## On retire le dragon pendant sa chute : le voilà au sol, avec son butin.
func finir_la_chute() -> void:
	if situation == Situation.CHUTE:
		_chuter(float(reglages["chute_s"]))


func _s_ecraser() -> void:
	situation = Situation.CADAVRE
	_temps = 0.0
	if ile != null:
		ile.ecarter_la_camera(false)
	_dragon.set_process(false)
	_dragon.gesir()
	_ancre.global_position = _sol_chute
	if is_instance_valid(_cratere):
		_cratere.frapper()
	else:
		Effets.poussiere_ronde(_ancre, 2.0, 14.0, 6.0)
	_attaques._jouer_son("dragon_impact", _sol_chute)
	cible.global_position = _sol_chute
	_attaques._journal("le dragon volant s'écrase en %s, hauteur %.1f m, à %.0f m de là où il est mort" % [
			_attaques._lieu(_sol_chute), _sol_chute.y, Vector2(_sol_chute.x - _depart_chute.origin.x,
			_sol_chute.z - _depart_chute.origin.z).length()])
	var gains: Dictionary = reglages["butin"]
	cible.apparence = _dragon.corps()
	if GainsFixes.actif():  # sans hasard : sa pièce, une seule fois par héros (ennemi:vorndrak)
		var fixes := GainsFixes.gagner(get_node("/root/Joueur"), "ennemi:vorndrak")  # il l'écrit au journal
		cible.laisser({} if fixes.is_empty() else fixes[0])
	else:
		cible.laisser(Butin.du_boss(gains, tirage))
	cible.duree_cadavre = CorpsBoss.duree(reglages["duree_cadavre_s"])
	_fin_du_corps = cible.duree_cadavre
	cible.butin_pris.connect(_sur_fouille)
	if cible.butin.is_empty():
		_sur_fouille()
	CorpsBoss.recompenser(cible, cible.personnage.obtenir_nom(), gains["argent"], tirage)


# Vide, il part sans tarder.
func _sur_fouille() -> void:
	_fin_du_corps = minf(_fin_du_corps,
			_temps + Metiers.corps_fouille_s())


func _attendre(delta: float) -> void:
	_temps += delta
	if situation == Situation.CADAVRE and _temps >= _fin_du_corps:
		situation = Situation.DISPARU
		_dragon.visible = false
		cible.queue_free()
		cible = null
	if _temps >= reglages["retour_apres_s"] and not sans_soin and not sans_retour \
			and not (situation == Situation.CADAVRE and is_inf(_fin_du_corps)):
		_revenir()


func _revenir() -> void:
	if is_instance_valid(cible):
		cible.queue_free()
		# Hors des groupes tout de suite : la nouvelle prend sa place.
		cible.remove_from_group("dragons_volants")
		cible.remove_from_group("ennemis")
	situation = Situation.VIVANT
	_sans_coup = 0.0
	_vols = 0
	_volait = false
	_duel = false
	_poids = 0.0
	_dragon.visible = true
	_dragon.imposer(_pose, 0.0)
	_dragon.set_process(true)
	_lecteur().play()
	_dragon.battre()
	_creer_la_cible()
	_attaques.reprendre()
	revenu.emit()


func _lecteur() -> AnimationPlayer:
	return _dragon.find_children("*", "AnimationPlayer", true, false)[0]
