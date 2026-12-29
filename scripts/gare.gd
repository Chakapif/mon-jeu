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
## Le train ne recule jamais : la voie est une boucle (voie.gd). Il arrive et repart la
## locomotive devant. Descendre en route (Espace) : il freine, puis finit son tour à vide.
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
const Voie := preload("res://scripts/voie.gd")
const Calques := preload("res://scripts/calques.gd")
const PNJ_AMICAL := preload("res://scenes/pnj_amical.tscn")
const GROUPE := &"gare"
const SYSTEME := "gare"
const A_BORD := &"position_a_ecrire"

## La porte du château d'où l'on sort vers le quai (chateau_cassable.json).
const PORTE := "PorteDroite"
## La galerie : la voie y entre et en sort au même endroit.
const X_GALERIE := 104.5
const ENTREE := 158.0      # z : sa porte
const FOND := 197.0
const GALERIE := FOND - ENTREE
const DANS_LA_MONTAGNE := 20.0
## Le milieu du wagon du voyageur à l'arrêt, depuis le début de la voie : x = 86.
const AU_QUAI := 166.0
## Le quai, devant la porte, le long de la voie : x, z, et le dessus. On y monte par l'est.
const QUAI := Rect2(76.5, 34.6, 14.0, 7.4)
const HAUT_DU_QUAI := 1.2
const MARCHES := 5
const PROFONDEUR_MARCHE := 0.5
const PLACE_CHAUFFEUR := Vector3(81.0, HAUT_DU_QUAI, 38.5)
const DESCENTE := Vector3(86.0, HAUT_DU_QUAI + 0.05, 40.0)
const A_COTE := 3.2        # m, du milieu du wagon à celui qui en descend en route

## FREINAGE : le voyageur a demandé à descendre. A_VIDE : le train finit son tour sans lui.
enum Etat { A_QUAI, DEPART, FREINAGE, A_VIDE, TUNNEL, ATTENTE, ARRIVEE }

## Ce que le joueur doit lire (main.gd l'affiche).
signal message(texte: String)

var etat := Etat.A_QUAI
var train: Train
var chauffeur: Node3D
var fenetre: FenetreTrain
var reglages: Dictionary

var _voie := Voie.boucle()
var _longueur := _voie.get_baked_length()
var _milieu := AU_QUAI
var _vitesse := 0.0
var _passager: CharacterBody3D
var _cap := 0.0  # celui du wagon, à l'image d'avant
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
	train = Train.new(reglages["train"])
	train.name = "Train"
	add_child(train)
	train.placer(_voie, _milieu)
	chauffeur = PNJ_AMICAL.instantiate()
	chauffeur.name = "Chauffeur"
	chauffeur.id_pnj = "pnj_chauffeur"
	chauffeur.position = PLACE_CHAUFFEUR
	chauffeur.rotation.y = PI / 2.0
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
	# Les derniers mètres sont ceux du début : posés une seule fois.
	var fin := _longueur - Voie.COMMUN
	Voie.poser_le_talus(self, _voie, GALERIE - 1.0, fin)
	Voie.poser_les_rails(self, _voie, 0.0, fin, float(reglages["train"]["ecartement_m"]))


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
		Tunnel.boite(quai, Vector3(PROFONDEUR_MARCHE, haut + 1.0, QUAI.size.y),
			Vector3(QUAI.end.x + PROFONDEUR_MARCHE * (MARCHES - i - 0.5), (haut - 1.0) / 2.0, milieu.y), pierre)
	var montee := Vector3(-PROFONDEUR_MARCHE * MARCHES, HAUT_DU_QUAI, 0.0)
	var pente := Transform3D(Basis.looking_at(montee), Vector3(QUAI.end.x, 0.0, milieu.y) + Vector3(-montee.x, montee.y, 0.0) / 2.0)
	pente.origin -= pente.basis.y * 0.25
	_collision(quai, Vector3(QUAI.size.y, 0.5, montee.length()), pente)
	for fiche: Dictionary in reglages["decor"]:
		_meubler(quai, fiche)


# Un objet du quai (gare.json, « decor ») : son modèle, ce qui arrête le héros, sa lumière.
func _meubler(quai: Node3D, fiche: Dictionary) -> void:
	var objet: Node3D = load(fiche["modele"]).instantiate()
	objet.scale = Vector3.ONE * float(fiche.get("echelle", 1.0))
	var support := Node3D.new()
	support.add_child(objet)
	var boite := Train.boite_de(objet)
	quai.add_child(support)
	var ou: Array = fiche["place"]
	support.position = Vector3(ou[0], HAUT_DU_QUAI + float(ou[1]), ou[2])
	support.rotation.y = deg_to_rad(float(fiche.get("cap_deg", 0.0)))
	if fiche.get("solide", true):
		_collision(quai, boite.size, support.transform * Transform3D(Basis.IDENTITY, boite.get_center()))
	if fiche.has("lumiere"):
		var place: Array = fiche["lumiere"]
		Tunnel.lueur(support, Vector3(place[0], place[1], place[2]))


func _poser_la_galerie() -> void:
	var galerie := StaticBody3D.new()
	galerie.name = "Galerie"
	galerie.position = Vector3(X_GALERIE, 0.15, (ENTREE + FOND) / 2.0)
	add_child(galerie)
	var longueur := GALERIE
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
		return "Le train n'est pas là. Il revient dans un instant."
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
	message.emit("En route ! Espace : descendre")
	Voyage.precharger(destination)


# Le héros est tenu debout dans le wagon ; il regarde où il veut, et tourne avec lui.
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
	_cap = train.cap()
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
	var tourne := angle_difference(_cap, train.cap())
	_cap = train.cap()
	_passager.camera_rig.rotation.y += tourne
	_passager.knight.rotation.y += tourne
	_passager.cap += tourne


# Avant la longue-vue, qui garde Espace pour elle (vol_mj.gd).
func _input(evenement: InputEvent) -> void:
	if etat != Etat.DEPART or not evenement.is_action_pressed("sauter"):
		return
	get_viewport().set_input_as_handled()
	var arret := _vitesse * _vitesse / (2.0 * float(reglages["freinage_m_s2"]))
	if _milieu + train.devant_m + arret > _longueur - GALERIE:
		message.emit("Trop tard, le train entre dans la galerie.")
		return
	etat = Etat.FREINAGE
	_noter("descente en route, demandée par le joueur")


# À droite du wagon : sur le quai s'il y est encore, sinon au bord de la voie, à
# l'extérieur de la boucle.
func _a_cote() -> Vector3:
	var ici := train.place_du_voyageur() + train.a_droite() * A_COTE
	var requete := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 3.0, ici + Vector3.DOWN * 8.0,
		Calques.DECOR, [_passager.get_rid()])
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return (touche["position"] if touche.has("position") else ici) + Vector3.UP * 0.05


# --- L'arrivée ----------------------------------------------------------------

## Par voyage.gd, carte à peine ouverte et encore cachée : le héros est mis dans le
## wagon, à quai, là où prechauffage.gd prépare ce qu'il verra en arrivant.
func accueillir(joueur: CharacterBody3D) -> void:
	train.solide(false)
	etat = Etat.ATTENTE
	_embarquer(joueur, joueur.global_position)


## Tout est prêt, ou l'autre carte ne s'ouvre pas : il sort du fond de la galerie, déjà
## lancé, la locomotive devant.
func entrer_en_gare() -> void:
	_poser_a(train.derriere_m + 1.0)
	_vitesse = float(reglages["vitesse_m_s"])
	etat = Etat.ARRIVEE
	if is_instance_valid(_passager):
		_tenir_le_passager()
		_passager.reset_physics_interpolation()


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
		if etat in [Etat.DEPART, Etat.FREINAGE]:
			etat = Etat.A_VIDE
	match etat:
		Etat.FREINAGE:
			_vitesse = move_toward(_vitesse, 0.0, float(reglages["freinage_m_s2"]) * delta)
			_poser_a(_milieu + _vitesse * delta)
		Etat.ARRIVEE:
			_avancer(AU_QUAI, delta)
		_:
			_avancer(INF, delta)
	var au_fond := _longueur - train.devant_m - 1.0
	if _milieu > au_fond:
		_poser_a(au_fond)  # plus personne ne le voit
	var est_rentre := _milieu - train.derriere_m > _longueur - GALERIE + 1.0
	_ouvrir_la_galerie(_devant_la_porte() and not est_rentre)
	if is_instance_valid(_passager):
		_tenir_le_passager()
	if etat == Etat.FREINAGE and _vitesse == 0.0:
		etat = Etat.A_VIDE
		_debarquer(_a_cote())
	elif etat == Etat.DEPART and est_rentre:
		etat = Etat.TUNNEL
		Voyage.commencer(self, _passager, _destination)
	elif etat == Etat.A_VIDE and _milieu == au_fond:
		entrer_en_gare()
	elif etat == Etat.ARRIVEE and _milieu == AU_QUAI:
		etat = Etat.A_QUAI
		_vitesse = 0.0
		train.solide(true)
		_debarquer(DESCENTE)
		_noter("à quai")


# La porte de la galerie s'ouvre devant lui et se referme derrière, des deux côtés de la
# boucle.
func _devant_la_porte() -> bool:
	if _milieu < AU_QUAI:
		return _milieu - train.derriere_m < GALERIE + 1.0
	return _milieu + train.devant_m > _longueur - GALERIE - 30.0


# Il prend de la vitesse, et freine pour s'arrêter juste au but.
func _avancer(but: float, delta: float) -> void:
	var reste := but - _milieu
	var frein := float(reglages["freinage_m_s2"])
	var voulue := minf(float(reglages["vitesse_m_s"]), sqrt(2.0 * frein * maxf(reste, 0.0)))
	_vitesse = move_toward(_vitesse, voulue, frein * delta)
	var pas := _vitesse * delta
	var arrive_au_but := reste <= maxf(pas, 0.01)
	_poser_a(but if arrive_au_but else _milieu + pas)


func _poser_a(milieu: float) -> void:
	train.rouler(milieu - _milieu)
	_milieu = milieu
	train.placer(_voie, _milieu)
