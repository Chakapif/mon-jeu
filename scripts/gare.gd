extends Node3D
## =============================================================================
## gare.gd — La gare au sud du château : la porte, le quai, la voie et le train
## =============================================================================
## Système « gare ». La même sur chaque carte qui l'a : le train mène de l'une à
## l'autre (destinations dans gare.json, avec ses différences par carte).
##
## Le chauffeur (PNJ "chauffeur") ouvre la fenêtre du départ (fenetre_train.gd), qui
## prévient avant de partir. Puis : le héros est tenu dans le wagon, le train roule,
## entre dans la galerie, sa porte se referme, et voyage.gd change de carte derrière.
## À l'arrivée, voyage.gd appelle accueillir() puis entrer_en_gare() sur la gare de
## l'autre carte.
##
## À bord, le héros est intouchable. La partie s'écrit comme s'il était au quai de
## départ ; à l'arrivée, à son ancienne place tant qu'il n'est pas descendu (méta
## « position_a_ecrire », sauvegarde.gd). Tout cela est porté par le nœud Player : rien
## n'en reste quand la carte change.

const Tunnel := preload("res://scripts/tunnel.gd")
const Train := preload("res://scripts/train.gd")
const Voyage := preload("res://scripts/voyage.gd")
const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Arche := preload("res://scripts/arche_chateau.gd")
const ChateauCassable := preload("res://scripts/chateau_cassable.gd")
const FenetreTrain := preload("res://scripts/fenetre_train.gd")
const PNJ_AMICAL := preload("res://scenes/pnj_amical.tscn")
const RAIL := preload("res://assets/quaternius/train/rail.glb")
const GROUPE := &"gare"
const SYSTEME := "gare"
const A_BORD := &"position_a_ecrire"

## La porte du château d'où l'on sort vers le quai (chateau_cassable.json).
const PORTE := "PorteDroite"
## La voie, vue de dessus : tout droit vers le sud. Hauteurs : juste au-dessus du sol.
const VOIE := [Vector2(34.0, 0.95), Vector2(80.0, 0.95), Vector2(100.0, 0.75), Vector2(120.0, 0.3),
	Vector2(138.0, 0.1), Vector2(156.0, 0.25), Vector2(198.0, 0.25)]
const X_VOIE := 104.5
const AU_QUAI := 14.0      # le milieu du train, depuis le début de la voie
const AU_FOND := 148.5
const LANCE := 100.0       # il entre dans la galerie sans freiner
const ENTREE := 158.0      # z : la porte de la galerie
const FOND := 197.0
const DANS_LA_MONTAGNE := 20.0
## Le quai : x, z, et le dessus.
const QUAI := Rect2(92.0, 36.0, 9.9, 25.0)
const HAUT_DU_QUAI := 1.5
const MARCHES := 5
const PROFONDEUR_MARCHE := 0.5
const PLACE_CHAUFFEUR := Vector3(100.6, HAUT_DU_QUAI, 55.0)
const DESCENTE := Vector3(100.0, HAUT_DU_QUAI + 0.05, 42.0)

enum Etat { A_QUAI, DEPART, TUNNEL, RETOUR, ATTENTE, ARRIVEE }

## Ce que le joueur doit lire (main.gd l'affiche).
signal message(texte: String)

var etat := Etat.A_QUAI
var train: Train
var chauffeur: Node3D
var fenetre: FenetreTrain
var reglages: Dictionary

var _voie := Curve3D.new()
var _milieu := AU_QUAI
var _vitesse := 0.0
var _passager: CharacterBody3D
var _avant := {}
var _battants: Array[Node3D] = []
var _barriere: CollisionShape3D
var _ouverte := false
var _porte: Tween
var _dernier_coup := -INF  # secondes de jeu
var _temps := 0.0
var _pv := 0
var _destination := {}


## Appelé par main.gd, avant ce qui lit les murs du château.
static func poser(carte: Node3D) -> void:
	var gare := new()
	gare.name = "Gare"
	carte.add_child(gare)


func _ready() -> void:
	add_to_group(GROUPE)
	reglages = Catalogue.reglages_gare()
	if not Catalogue.systeme_actif(ChateauCassable.SYSTEME):
		_percer_le_mur()  # sinon, une vraie porte y est déjà
	_poser_la_voie()
	_poser_le_quai()
	_poser_la_galerie()
	train = Train.new()
	train.name = "Train"
	add_child(train)
	train.placer(_voie, _milieu)
	chauffeur = PNJ_AMICAL.instantiate()
	chauffeur.name = "Chauffeur"
	chauffeur.id_pnj = "pnj_chauffeur"
	chauffeur.position = PLACE_CHAUFFEUR
	chauffeur.rotation.y = -PI / 2.0
	add_child(chauffeur)
	fenetre = FenetreTrain.new()
	add_child(fenetre)
	fenetre.choisie.connect(partir)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	_pv = personnage.obtenir_pv()
	personnage.pv_change.connect(_sur_pv)


func _exit_tree() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if personnage.pv_change.is_connected(_sur_pv):
		personnage.pv_change.disconnect(_sur_pv)


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv < _pv:
		_dernier_coup = _temps
	_pv = pv


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("train", message)


# --- Le décor -----------------------------------------------------------------

# L'arche de la porte de droite, au même endroit, mais sans battants : toujours ouverte.
func _percer_le_mur() -> void:
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ChateauCassable.DONNEES))["portes"][PORTE]
	var pan := get_parent().get_node_or_null("Chateau/" + fiche["pan"]) as StaticBody3D
	if pan == null:
		return
	var x: float = fiche["arche_m"]
	var trou := Vector2(fiche["ouverture_m"][0], fiche["ouverture_m"][1])
	var vue: MeshInstance3D = pan.find_children("*", "MeshInstance3D", true, false)[0]
	var entier := vue.mesh
	vue.mesh = Decoupe.retirer(entier, [Arche.volume(x, trou, vue.global_transform.affine_inverse() * pan.global_transform)])
	for s in entier.get_surface_count():
		vue.set_surface_override_material(s, entier.surface_get_material(s))
	pan.add_child(Arche.construire(x, trou))
	# Le mur plein devient trois blocs : à gauche, à droite et au-dessus du passage.
	var plein: CollisionShape3D = pan.get_node("Collision")
	var mur: Vector3 = (plein.shape as BoxShape3D).size
	var gauche := x - trou.x / 2.0
	var droite := x + trou.x / 2.0
	plein.disabled = true
	for bloc: Array in [[-mur.x / 2.0, gauche, 0.0], [droite, mur.x / 2.0, 0.0], [gauche, droite, trou.y]]:
		_collision(pan, Vector3(bloc[1] - bloc[0], mur.y - bloc[2], mur.z),
			Transform3D(Basis.IDENTITY, Vector3((bloc[0] + bloc[1]) / 2.0, (bloc[2] + mur.y) / 2.0, 0.0)))


func _poser_la_voie() -> void:
	for point: Vector2 in VOIE:
		_voie.add_point(Vector3(X_VOIE, point.y, point.x))
	var talus := StaticBody3D.new()
	talus.name = "Talus"
	add_child(talus)
	for i in VOIE.size() - 1:
		var a: Vector3 = _voie.get_point_position(i)
		var b: Vector3 = _voie.get_point_position(i + 1)
		var repere := Transform3D(Basis.looking_at(b - a), (a + b) / 2.0)
		repere.origin -= repere.basis.y * 1.05
		var taille := Vector3(3.4, 2.0, a.distance_to(b) + 0.06)
		Tunnel.boite(talus, taille, Vector3.ZERO, Tunnel.matiere(Tunnel.TERRE)).transform = repere
		_collision(talus, taille, repere)
	var rails: Node3D = RAIL.instantiate()
	var modele: MeshInstance3D = rails.find_children("*", "MeshInstance3D", true, false)[0]
	var dans_le_modele := modele.transform
	# 18 m dans le modèle : on n'en garde que le milieu, qui suit mieux la pente.
	var pas := 6.0
	var en_trop: Array[Array] = []
	for cote: float in [-1.0, 1.0]:
		en_trop.append(Decoupe.boite(AABB(Vector3(cote * (pas / 2.0 + 10.0) - 10.0, -5.0, -5.0),
			Vector3(20.0, 10.0, 10.0)), dans_le_modele.affine_inverse()))
	var morceau := MultiMesh.new()
	morceau.transform_format = MultiMesh.TRANSFORM_3D
	morceau.mesh = Decoupe.retirer(modele.mesh, en_trop)
	# Le modèle n'a pas de couleur : deux surfaces blanches, les rails puis les traverses.
	morceau.mesh.surface_set_material(0, Tunnel.acier())
	morceau.mesh.surface_set_material(1, Tunnel.bois())
	morceau.instance_count = floori(_voie.get_baked_length() / pas)
	for i in morceau.instance_count:
		var d := pas * (i + 0.5)
		var ou := _voie.sample_baked(d)
		var vers := (_voie.sample_baked(d + 1.0) - _voie.sample_baked(d - 1.0)).normalized()
		morceau.set_instance_transform(i, Transform3D(Basis.looking_at(vers), ou)
			* Transform3D(Basis(Vector3.UP, PI / 2.0) * Basis.from_scale(Vector3(1.0, 1.3, 1.6)), Vector3.ZERO)
			* dans_le_modele)
	rails.free()
	var pose := MultiMeshInstance3D.new()
	pose.name = "Rails"
	pose.multimesh = morceau
	add_child(pose)


func _poser_le_quai() -> void:
	var quai := StaticBody3D.new()
	quai.name = "Quai"
	add_child(quai)
	var milieu := QUAI.get_center()
	var pierre := Tunnel.matiere(Tunnel.PIERRE)
	var dalle := Vector3(QUAI.size.x, HAUT_DU_QUAI + 1.0, QUAI.size.y)
	var place := Vector3(milieu.x, (HAUT_DU_QUAI - 1.0) / 2.0, milieu.y)
	Tunnel.boite(quai, dalle, place, pierre)
	_collision(quai, dalle, Transform3D(Basis.IDENTITY, place))
	# Des marches à voir, une pente à monter : un CharacterBody3D ne grimpe pas une marche.
	for i in MARCHES:
		var haut := HAUT_DU_QUAI * (i + 1) / (MARCHES + 1.0)
		Tunnel.boite(quai, Vector3(QUAI.size.x, haut + 1.0, PROFONDEUR_MARCHE),
			Vector3(milieu.x, (haut - 1.0) / 2.0, QUAI.position.y - PROFONDEUR_MARCHE * (MARCHES - i - 0.5)), pierre)
	var montee := Vector3(0.0, HAUT_DU_QUAI, PROFONDEUR_MARCHE * MARCHES)
	var pente := Transform3D(Basis.looking_at(montee),
		Vector3(milieu.x, 0.0, QUAI.position.y - montee.z) + montee / 2.0)
	pente.origin -= pente.basis.y * 0.25
	_collision(quai, Vector3(QUAI.size.x, 0.5, montee.length()), pente)
	for z: float in [QUAI.position.y + 1.0, QUAI.end.y - 1.0]:
		var pied := Vector3(QUAI.position.x + 0.4, HAUT_DU_QUAI, z)
		Tunnel.boite(quai, Vector3(0.22, 3.0, 0.22), pied + Vector3.UP * 1.5, Tunnel.bois())
		Tunnel.lanterne(quai, pied + Vector3.UP * 3.2)


func _poser_la_galerie() -> void:
	var galerie := StaticBody3D.new()
	galerie.name = "Galerie"
	galerie.position = Vector3(X_VOIE, 0.15, (ENTREE + FOND) / 2.0)
	add_child(galerie)
	var longueur := FOND - ENTREE
	galerie.add_child(Tunnel.troncon(longueur, DANS_LA_MONTAGNE))
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color.BLACK
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	Tunnel.boite(galerie, Vector3(Tunnel.LARGEUR, Tunnel.HAUTEUR, 0.4),
		Vector3(0.0, Tunnel.HAUTEUR / 2.0, longueur / 2.0 + 0.2), noir)
	var haut := Tunnel.HAUTEUR
	var large := Tunnel.LARGEUR
	var bord := Tunnel.EPAISSEUR
	for cote: float in [-1.0, 1.0]:
		_collision(galerie, Vector3(bord, haut + 3.0, longueur),
			Transform3D(Basis.IDENTITY, Vector3(cote * (large + bord) / 2.0, haut / 2.0 - 1.5, 0.0)))
	_collision(galerie, Vector3(large + bord * 2.0, bord, longueur),
		Transform3D(Basis.IDENTITY, Vector3(0.0, haut + bord / 2.0, 0.0)))
	# Le portail : deux piliers et un linteau de roche, et deux battants de bois.
	var roche := Tunnel.matiere(Tunnel.ROCHE, 4.0)
	var devant := -longueur / 2.0
	for cote: float in [-1.0, 1.0]:
		Tunnel.boite(galerie, Vector3(1.8, haut + 4.2, 1.8),
			Vector3(cote * (large / 2.0 + 0.9), haut / 2.0 - 0.9, devant), roche)
		var gond := Node3D.new()
		gond.position = Vector3(cote * large / 2.0, 0.0, devant + 0.2)
		galerie.add_child(gond)
		Tunnel.boite(gond, Vector3(large / 2.0, haut, 0.22), Vector3(-cote * large / 4.0, haut / 2.0, 0.0), Tunnel.bois())
		for y: float in [1.4, haut - 1.4]:
			Tunnel.boite(gond, Vector3(large / 2.0 - 0.3, 0.3, 0.3), Vector3(-cote * large / 4.0, y, 0.0), Tunnel.matiere(Tunnel.ROCHE, 1.0))
		gond.set_meta("cote", cote)
		_battants.append(gond)
	Tunnel.boite(galerie, Vector3(large + 5.0, 1.8, 2.2), Vector3(0.0, haut + 1.6, devant), roche)
	_barriere = _collision(galerie, Vector3(large, haut, 0.4), Transform3D(Basis.IDENTITY, Vector3(0.0, haut / 2.0, devant)))


static func _collision(corps: Node3D, taille: Vector3, repere: Transform3D) -> CollisionShape3D:
	var boite := BoxShape3D.new()
	boite.size = taille
	var forme := CollisionShape3D.new()
	forme.shape = boite
	forme.transform = repere
	corps.add_child(forme)
	return forme


func _ouvrir_la_galerie(ouvrir: bool) -> void:
	if ouvrir == _ouverte:
		return
	_ouverte = ouvrir
	_barriere.set_deferred("disabled", ouvrir)
	if _porte != null:
		_porte.kill()
	_porte = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for gond in _battants:
		var angle := deg_to_rad(88.0) * float(gond.get_meta("cote")) if ouvrir else 0.0
		_porte.tween_property(gond, "rotation:y", angle, float(reglages["porte_s"]))


# --- Le départ ----------------------------------------------------------------

## Ouverte par le chauffeur (main.gd).
func proposer() -> void:
	fenetre.ouvrir(reglages["destinations"], chauffeur.donnees.get("nom", "Le chauffeur"))


## Pourquoi le train ne part pas maintenant, ou "".
func empechement() -> String:
	var vagues := get_parent().get_node_or_null("Vagues")
	if etat != Etat.A_QUAI:
		return "Le train est déjà parti."
	if vagues != null and vagues.en_cours():
		return "Pas pendant une vague : finis-la d'abord."
	if _temps - _dernier_coup < float(reglages["apres_un_coup_s"]):
		return "On se bat ici ! Attends un peu."
	return ""


func partir(destination: Dictionary) -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	var raison := empechement()
	if raison == "" and (joueur == null or not joueur.get_node("CombatJoueur").est_vivant()):
		raison = "Le train t'attend."
	if raison != "":
		_noter("départ refusé : %s" % raison)
		message.emit(raison)
		return
	_destination = destination
	_embarquer(joueur, DESCENTE)
	train.solide(false)
	etat = Etat.DEPART
	_noter("départ vers : %s" % destination["carte"])
	message.emit("En route ! Espace : revenir au quai")
	Voyage.precharger(destination)


# Le héros est tenu debout dans le wagon ; il regarde où il veut.
func _embarquer(joueur: CharacterBody3D, a_ecrire: Vector3) -> void:
	_passager = joueur
	var combat: Node = joueur.get_node("CombatJoueur")
	combat.interrompre()
	_avant = {"intouchable": combat.intouchable}
	combat.intouchable = true
	joueur.set_meta(A_BORD, a_ecrire)
	joueur.velocity = Vector3.ZERO
	joueur.en_deplacement = false
	joueur.set_physics_process(false)
	joueur.animation_player.play(joueur.ANIM_IDLE)
	joueur.reprendre_animation()
	_tenir_le_passager()
	joueur.reset_physics_interpolation()


func _debarquer(ou: Vector3) -> void:
	if not is_instance_valid(_passager):
		return
	_passager.remove_meta(A_BORD)
	_passager.get_node("CombatJoueur").intouchable = _avant["intouchable"]
	_passager.global_position = ou
	_passager.reset_physics_interpolation()
	_passager.set_physics_process(true)
	_passager = null
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _tenir_le_passager() -> void:
	_passager.global_position = train.place_du_voyageur()


## Le train ramène le héros à ce quai : il l'a demandé, ou la voie est bloquée.
func revenir(pourquoi: String) -> void:
	if etat not in [Etat.DEPART, Etat.TUNNEL]:
		return
	if etat == Etat.TUNNEL:
		_vitesse = 0.0
	etat = Etat.RETOUR
	_noter("retour au quai : %s" % pourquoi)


# Avant la longue-vue, qui garde Espace pour elle (vol_mj.gd).
func _input(evenement: InputEvent) -> void:
	if etat == Etat.DEPART and evenement.is_action_pressed("sauter"):
		revenir("demandé par le joueur")
		get_viewport().set_input_as_handled()


# --- L'arrivée ----------------------------------------------------------------

## Par voyage.gd, carte à peine ouverte et encore cachée : le héros est mis dans le
## wagon, à quai, là où prechauffage.gd prépare ce qu'il verra en arrivant. Le train a
## tourné d'un demi-tour : [param sens] est celui du départ.
func accueillir(joueur: CharacterBody3D, sens: float) -> void:
	train.sens = -sens
	train.placer(_voie, _milieu)
	train.solide(false)
	etat = Etat.ATTENTE
	_embarquer(joueur, joueur.global_position)


## Tout est prêt : il sort du fond de la galerie, déjà lancé.
func entrer_en_gare() -> void:
	_poser_a(AU_FOND)
	_vitesse = -float(reglages["vitesse_m_s"])
	_tenir_le_passager()
	_passager.reset_physics_interpolation()
	etat = Etat.ARRIVEE


# --- Le train roule -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	_temps += delta
	if etat == Etat.A_QUAI:
		return
	if etat == Etat.ATTENTE:
		_ouvrir_la_galerie(true)  # il en sortira déjà lancé
		_tenir_le_passager()
		return
	if is_instance_valid(_passager) and not _passager.get_node("CombatJoueur").est_vivant():
		_debarquer(DESCENTE)
	if etat == Etat.TUNNEL:  # plus personne ne le voit : il roule jusqu'au fond
		_poser_a(minf(_milieu + maxf(_vitesse, 0.0) * delta, AU_FOND))
	else:
		_avancer(AU_FOND + LANCE if etat == Etat.DEPART else AU_QUAI, delta)
	# La porte de la galerie s'ouvre devant lui et se referme derrière.
	var bord := ENTREE - float(VOIE[0].x)
	var ouvre := absf(_milieu - bord) < Train.DEMI_LONGUEUR + (30.0 if etat != Etat.TUNNEL else 0.0)
	if etat == Etat.DEPART and _milieu > bord + Train.DEMI_LONGUEUR:
		ouvre = false
	_ouvrir_la_galerie(ouvre and etat != Etat.TUNNEL)
	if is_instance_valid(_passager):
		_tenir_le_passager()
	if etat == Etat.DEPART and _milieu > bord + Train.DEMI_LONGUEUR + 1.0:
		etat = Etat.TUNNEL
		Voyage.commencer(self, _passager, _destination)
	elif _milieu == AU_QUAI and etat in [Etat.RETOUR, Etat.ARRIVEE]:
		etat = Etat.A_QUAI
		_vitesse = 0.0
		train.solide(true)
		_ouvrir_la_galerie(false)
		_debarquer(DESCENTE)
		_noter("à quai")


# Il prend de la vitesse, et freine pour s'arrêter juste au but.
func _avancer(but: float, delta: float) -> void:
	var reste := but - _milieu
	var frein := float(reglages["freinage_m_s2"])
	var voulue := signf(reste) * minf(float(reglages["vitesse_m_s"]), sqrt(2.0 * frein * absf(reste)))
	_vitesse = move_toward(_vitesse, voulue, frein * delta)
	var pas := _vitesse * delta
	var arrive_au_but := absf(reste) <= maxf(absf(pas), 0.01) and absf(_vitesse) < 1.0
	_poser_a(but if arrive_au_but else _milieu + pas)


func _poser_a(milieu: float) -> void:
	train.rouler(milieu - _milieu)
	_milieu = milieu
	train.placer(_voie, _milieu)
