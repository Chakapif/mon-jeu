extends Node3D
## =========================================================================
## essai_combat.gd — BROUILLON JETABLE : l'épée frappe toute seule
## =========================================================================
## Monte le monde habituel (main.tscn) sans ennemis, PNJ ni quête, remplace le
## combat du joueur, puis envoie des vagues de squelettes. Rien du vrai jeu n'est
## modifié : pour jeter le brouillon, il suffit de retirer scenes/essai_combat.tscn
## et le dossier scripts/essai_combat.
##
## Les réglages sont dans scripts/essai_combat/reglages.gd.

const Reglages := preload("res://scripts/essai_combat/reglages.gd")
const Effets := preload("res://scripts/essai_combat/effets.gd")
const CombatEssai := preload("res://scripts/essai_combat/combat_essai.gd")
const EnnemiEssai := preload("res://scripts/essai_combat/ennemi_essai.gd")
const SCENE_ENNEMI := preload("res://scenes/ennemi.tscn")
## Prairie plate, sans rien à moins de 22 m, avec le château en face.
const DEPART := Vector3(35.0, 0.1, 25.0)
const CAP_DEPART := 1.9
const LENTS := ["squelette_guerrier", "squelette_hache", "squelette_hache_bouclier"]
const RAPIDE := "squelette_bretteur"

# Gardé tant que le jeu reste ouvert.
static var record := 0

var reglages := Reglages.new()
var effets: Effets
var joueur: CharacterBody3D
var combat: CombatEssai
var hud: Node
var ennemis: Array = []
var vague := 0
var fini := false

var _suite_dans := -1.0
var _depuis_la_mort := 0.0
var _depuis_attaque := 0.0
var _placement := 0.0
var _a_creer: Array = []     # [id_pnj, rapide, angle]
var _titre: Label
var _fondu_titre: Tween
var _compteur: Label
var _rappel: Label
var _fin: Label


func _ready() -> void:
	# Le saut n'existe pas dans ce brouillon : Espace esquive.
	InputMap.action_erase_events("sauter")
	if "--v1" in OS.get_cmdline_user_args():
		Reglages.chemin = "res://scripts/essai_combat/reglages_v1.gd"
	reglages.relire()
	effets = Effets.new()
	effets.reglages = reglages
	add_child(effets)

	var monde: Node = load("res://scenes/main.tscn").instantiate()
	for nom in ["Ennemis", "BulleEnnemis", "Pnjs", "Dialogue"]:
		monde.get_node(nom).free()
	joueur = monde.get_node("Player")
	for nom in ["RetourAuSpawn", "Regeneration", "Progression", "EffetNiveau"]:
		joueur.get_node(nom).free()
	var noeud_combat := joueur.get_node("CombatJoueur")
	noeud_combat.set_script(CombatEssai)
	combat = noeud_combat
	combat.reglages = reglages
	combat.effets = effets
	joueur.position = DEPART
	add_child(monde)

	combat.tombe.connect(_sur_mort)
	effets.camera = joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	hud = monde.get_node("Hud")
	_preparer_interface()
	recommencer()
	_prechauffer()


# Sans personne pour garder les modèles, ils étaient relus sur le disque au début
# de chaque vague et à chaque poignard (40 ms de trop).
func _prechauffer() -> void:
	var chemins := ["res://assets/kaykit/adventurers/Assets/gltf/dagger.gltf"]
	for id_pnj in LENTS + [RAPIDE]:
		var donnees := Catalogue.obtenir_pnj(id_pnj)
		chemins.append(donnees["modele"])
		for objet in donnees["equipement"]:
			chemins.append(objet["modele"])
	var uniques := {}
	for chemin in chemins:
		uniques[chemin] = true
	effets.prechauffer(uniques.keys(), joueur.global_position + Vector3.UP * 1.5)


## Relance immédiate : on ne recharge rien, on remet tout en place.
func recommencer() -> void:
	reglages.relire()
	for ennemi in ennemis:
		if is_instance_valid(ennemi):
			ennemi.remove_from_group("ennemis")
			ennemi.queue_free()
	ennemis.clear()
	_a_creer.clear()
	get_tree().call_group("projectiles_joueur", "queue_free")
	effets.nettoyer()
	fini = false
	vague = 0
	_fin.visible = false

	joueur.global_position = DEPART
	joueur.velocity = Vector3.ZERO
	joueur.cap = CAP_DEPART
	joueur.get_node("Knight").rotation.y = CAP_DEPART
	joueur.get_node("CameraPivot").rotation.y = CAP_DEPART + PI  # caméra derrière lui
	joueur.set_physics_process(true)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	personnage.definir_mana_max(int(reglages.souffle_max))
	personnage.restaurer_tout()
	combat.recommencer()
	_vague_suivante()


# --- Vagues -------------------------------------------------------------------

func _vague_suivante() -> void:
	_suite_dans = -1.0
	vague += 1
	reglages.relire()
	var nombre: int = reglages.premiere_vague + vague - 1
	var rapides := 0
	if vague >= reglages.vague_des_rapides:
		rapides = roundi(nombre * reglages.part_rapides)
	for i in nombre:
		# En éventail devant le joueur : on les voit tous arriver.
		var angle: float = joueur.cap + deg_to_rad(lerpf(-65.0, 65.0, float(i) / maxi(nombre - 1, 1)))
		var est_rapide := i % 3 == 1 and rapides > 0
		if est_rapide:
			rapides -= 1
		_a_creer.append([RAPIDE if est_rapide else LENTS[i % LENTS.size()], est_rapide, angle])
	_annoncer("VAGUE %d" % vague)


func _creer(id_pnj: String, est_rapide: bool, angle: float) -> void:
	var ennemi := SCENE_ENNEMI.instantiate()
	ennemi.set_script(EnnemiEssai)
	ennemi.id_pnj = id_pnj
	ennemi.rapide = est_rapide
	ennemi.reglages = reglages
	ennemi.effets = effets
	ennemi.essai = self
	ennemi.position = _lieu_libre(angle)
	ennemis.append(ennemi)
	add_child(ennemi)
	effets.eclats(ennemi.global_position, Vector3.UP, 3, ennemi.global_position.y)


## Un point au sol dans cette direction, à la hauteur du joueur et à sa vue :
## jamais sur un toit ni derrière un mur. S'il n'y en a pas, on cherche ailleurs.
func _lieu_libre(angle: float) -> Vector3:
	var ici := joueur.global_position
	for essai in 16:
		var distance: float = reglages.distance_arrivee + randf_range(-1.0, 2.0) - essai * 0.3
		var ou := ici + Vector3(sin(angle), 0.0, cos(angle)) * distance
		var requete := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 30.0, ou + Vector3.DOWN * 30.0, 1)
		var touche := get_world_3d().direct_space_state.intersect_ray(requete)
		if not touche.is_empty() and absf(touche.position.y - ici.y) < 1.5 and _en_vue(touche.position):
			return touche.position + Vector3.UP * 0.05
		angle += randf_range(-0.6, 0.6)
	return ici + Vector3(sin(angle), 0.0, cos(angle)) * 3.0


## Rien entre ce point et le joueur (ni mur, ni arbre).
func _en_vue(point: Vector3) -> bool:
	var requete := PhysicsRayQueryParameters3D.create(
		joueur.global_position + Vector3.UP, point + Vector3.UP, 1, [joueur.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


func _physics_process(delta: float) -> void:
	_depuis_attaque += delta
	_depuis_la_mort += delta
	if not _a_creer.is_empty():
		_creer.callv(_a_creer.pop_front())  # un par image : pas d'à-coup
	ennemis = ennemis.filter(func(e): return is_instance_valid(e) and e.est_vivant())
	_placement -= delta
	if _placement <= 0.0:
		_placement = 0.2
		_repartir()
		for ennemi in ennemis:
			# Semé, ou coincé derrière un mur : il revient, sinon la vague ne
			# finirait jamais.
			ennemi.cache_depuis = 0.0 if _en_vue(ennemi.global_position) else ennemi.cache_depuis + 0.2
			if ennemi.cache_depuis > 4.0 \
					or ennemi.global_position.distance_to(joueur.global_position) > 35.0:
				ennemi.cache_depuis = 0.0
				ennemi.global_position = _lieu_libre(randf() * TAU)
	if fini:
		return
	if _suite_dans > 0.0:
		_suite_dans -= delta
		if _suite_dans <= 0.0:
			_vague_suivante()
	elif ennemis.is_empty() and _a_creer.is_empty():
		_suite_dans = reglages.delai_vagues
		combat.stats.soigner(reglages.soin_entre_vagues)
		_annoncer("Vague %d vaincue" % vague, 48)


## Donne à chacun une place autour du joueur, au plus près de là où il est.
func _repartir() -> void:
	var tries := ennemis.duplicate()
	var ici := joueur.global_position
	tries.sort_custom(func(a, b):
		return a.global_position.distance_squared_to(ici) < b.global_position.distance_squared_to(ici))
	var debut := 0
	var rayon: float = reglages.rayon_cercle
	while debut < tries.size():
		var cercle := tries.slice(debut, debut + reglages.places_cercle)
		debut += reglages.places_cercle
		var angle_de := func(e) -> float:
			var vers: Vector3 = e.global_position - ici
			return atan2(vers.x, vers.z)
		cercle.sort_custom(func(a, b): return angle_de.call(a) < angle_de.call(b))
		var ecart := TAU / maxi(cercle.size(), 3)
		var somme := Vector2.ZERO
		for i in cercle.size():
			somme += Vector2.from_angle(angle_de.call(cercle[i]) - i * ecart)
		for i in cercle.size():
			cercle[i].place_angle = somme.angle() + i * ecart
			cercle[i].place_rayon = rayon
		rayon += 1.7


## Un squelette demande s'il peut commencer un coup : ils ne frappent pas tous
## à la même image, sinon on ne pourrait rien lire.
func peut_attaquer() -> bool:
	var maximum: int = reglages.attaquants_max if vague < 4 else reglages.attaquants_max_tard
	return not fini and _depuis_attaque >= reglages.ecart_attaques \
		and ennemis.filter(func(e): return is_instance_valid(e) and e.prepare_un_coup()).size() < maximum


func noter_attaque() -> void:
	_depuis_attaque = 0.0


# --- Mort et relance ------------------------------------------------------------

func _sur_mort() -> void:
	fini = true
	_depuis_la_mort = 0.0
	joueur.set_physics_process(false)
	var nouveau := vague > record
	record = maxi(record, vague)
	_fin.text = "Tombé à la vague %d\n%s\n\nR ou Espace : recommencer" % [vague,
		"Nouveau record !" if nouveau else "Record : vague %d" % record]
	_fin.visible = true
	_titre.visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	if not fini or not event is InputEventKey or not event.pressed or event.echo:
		return
	# Espace attend un instant : on l'écrase souvent en mourant.
	if event.physical_keycode == KEY_R \
			or (event.physical_keycode == KEY_SPACE and _depuis_la_mort > 0.5):
		get_viewport().set_input_as_handled()
		recommencer()


# --- Interface --------------------------------------------------------------------

func _preparer_interface() -> void:
	var cases: Array = hud.emplacements_sorts
	var dossier := "res://assets/icones/capacites/"
	cases[0].definir_sort({"nom": "Coup puissant", "icone": dossier + "coup_puissant.svg"})
	cases[1].definir_sort({"nom": "Poignards", "icone": dossier + "lancer_poignards.svg"})
	cases[2].definir_sort({"nom": "Esquive", "icone": dossier + "dash.svg"})
	cases[3].visible = false
	hud.get_node("Racine/BarreExperience").visible = false
	hud.get_node("Racine/BarreActions").visible = false

	var couche := CanvasLayer.new()
	couche.layer = 5
	add_child(couche)
	var bord := ColorRect.new()
	var dessin := Shader.new()
	dessin.code = "shader_type canvas_item;
uniform float force = 0.0;
void fragment() {
	vec2 bord = abs(UV - 0.5) * 2.0;
	float d = max(pow(bord.x, 3.0), pow(bord.y, 3.0));
	COLOR = vec4(0.75, 0.0, 0.0, smoothstep(0.25, 1.0, d) * force * 0.85);
}"
	var matiere := ShaderMaterial.new()
	matiere.shader = dessin
	bord.material = matiere
	bord.mouse_filter = Control.MOUSE_FILTER_IGNORE
	couche.add_child(bord)
	bord.set_anchors_preset(Control.PRESET_FULL_RECT)
	effets.bord = bord

	_titre = _etiquette(couche, 84, 0.18)
	_compteur = _etiquette(couche, 22, 0.03)
	_rappel = _etiquette(couche, 20, 0.80)
	_fin = _etiquette(couche, 52, 0.30)
	_rappel.text = "L'épée frappe toute seule.\n" \
		+ "Espace : esquive     1 : coup puissant (pendant qu'il brille : contre !)     2 : poignards"
	var fondu := _rappel.create_tween()
	fondu.tween_interval(10.0)
	fondu.tween_property(_rappel, "modulate:a", 0.0, 1.0)


func _etiquette(parent: Node, taille: int, hauteur: float) -> Label:
	var etiquette := Label.new()
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_constant_override("outline_size", maxi(taille / 6, 5))
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(etiquette)
	etiquette.anchor_right = 1.0
	etiquette.anchor_top = hauteur
	etiquette.anchor_bottom = hauteur
	return etiquette


func _annoncer(mots: String, taille := 84) -> void:
	_titre.text = mots
	_titre.add_theme_font_size_override("font_size", taille)
	_titre.visible = true
	_titre.modulate.a = 1.0
	if _fondu_titre != null:
		_fondu_titre.kill()
	_fondu_titre = _titre.create_tween()
	_fondu_titre.tween_interval(1.2)
	_fondu_titre.tween_property(_titre, "modulate:a", 0.0, 0.6)


func _process(_delta: float) -> void:
	_compteur.text = "Vague %d     Record %d" % [vague, record]
	var essouffle: bool = combat.souffle < reglages.souffle_minimum
	hud.barre_mana.value = combat.souffle
	hud.etiquette_mana.text = "À bout de souffle" if essouffle else "Souffle"
	hud.barre_mana.modulate = Color(1.0, 0.35, 0.3) if effets.refus > 0.0 \
		else Color(0.55, 0.55, 0.6) if essouffle else Color.WHITE
	var cases: Array = hud.emplacements_sorts
	for i in 3:
		if float(cases[i].sort_actuel.get("temps_recharge_restant", 0.0)) <= 0.0:
			cases[i].etiquette_info.text = "Espace" if i == 2 else ""
	cases[2].image_icone.modulate = Color(1, 1, 1, 0.35) if essouffle else Color.WHITE
	cases[0].modulate = Color(1.6, 1.3, 0.4) if combat.contre_possible() else Color.WHITE
