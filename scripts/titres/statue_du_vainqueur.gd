extends Node3D
## =============================================================================
## statue_du_vainqueur.gd — Celui que la mort a oublié, debout dans la cour, pour toujours
## =============================================================================
## Le héros du jour de la victoire, plus grand que nature, figé dans une pose digne, avec
## l'équipement et l'arme qu'il portait : le corps de son fantôme (corps_fantome.gd), passé
## dans une pierre usée (corps_de_pierre.gd). Sur le socle, une plaque où son nom et son
## titre sont gravés en creux (gravure.gdshader) : on les lit de près, rien ne flotte.
## Posée par exploits.gd d'après le « compte » (titres.gd) : elle ne dépend ni du château
## ni de la partie, et reste debout quand les murs tombent. Les ennemis et l'éléphant la
## contournent (navigation_ennemis.gd, groupe des constructions). Réglages : titres.json,
## « statue ».

const CorpsDePierre := preload("res://scripts/titres/corps_de_pierre.gd")
const Titres := preload("res://scripts/titres/titres.gd")
const Registre := preload("res://scripts/registre_fantomes.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const GRAVURE := preload("res://scripts/titres/gravure.gdshader")
const Visites := preload("res://scripts/titres/visites_a_la_statue.gd")
const MODELE := "res://assets/kaykit/adventurers/Characters/gltf/Knight.glb"
const POLICE := "res://assets/polices/cinzel/Cinzel[wght].ttf"
const TEXTURES := "res://assets/matieres/%s.webp"
const GROUPE := "statue_du_vainqueur"
const LARGEUR_GRAVURE := 1024  # pixels de la plaque, en largeur
const GRAVURE_S := 1.0          # le texte se dessine pendant ce temps, puis plus jamais

## {nom, equipement, titre} : titres.gd, statue().
var vainqueur: Dictionary
## Le héros de pierre (sous lui, le modèle du chevalier).
var figure: Node3D
## La plaque gravée, et ce qui y est écrit.
var plaque: MeshInstance3D
var gravure: SubViewport
## Les habitants qui viennent la voir.
var visites: Visites

var _r: Dictionary = Titres.donnees()["statue"]
var _corps: StaticBody3D


func _init(qui: Dictionary) -> void:
	vainqueur = qui
	name = "StatueDuVainqueur"


func _ready() -> void:
	add_to_group(GROUPE)
	add_to_group(Navigation.CONSTRUCTIONS)
	_corps = StaticBody3D.new()
	_corps.name = "Pierre"
	_corps.collision_layer = Calques.DECOR
	_corps.collision_mask = 0
	add_child(_corps)
	_tailler_le_socle()
	_graver()
	_dresser()
	Navigation.refaire(self)
	visites = Visites.new(self)
	add_child(visites)


## Sa face regarde par là (devant, à plat).
func devant() -> Vector3:
	return global_basis.z.slide(Vector3.UP).normalized()


## Le dessus du socle, là où il se tient.
func hauteur_du_socle() -> float:
	return float(_r["marche_m"][1]) + float(_r["socle_m"][1])


# --- La pierre --------------------------------------------------------------------

## [texture, répétitions par mètre, teinte] -> une pierre posée sans couture, usée par
## une seconde pierre plus large qui l'assombrit par endroits.
func _pierre(fiche: Array) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = load(TEXTURES % fiche[0])
	matiere.albedo_color = Color(str(fiche[2]))
	matiere.normal_enabled = true
	matiere.normal_texture = load(TEXTURES % (str(fiche[0]) + "_relief"))
	matiere.normal_scale = 1.2
	matiere.roughness = 1.0
	matiere.uv1_triplanar = true
	matiere.uv1_world_triplanar = true
	matiere.uv1_scale = Vector3.ONE * float(fiche[1])
	matiere.detail_enabled = true
	matiere.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	matiere.detail_albedo = load(TEXTURES % "roche")
	matiere.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	matiere.uv2_triplanar = true
	matiere.uv2_world_triplanar = true
	matiere.uv2_scale = Vector3.ONE * float(fiche[1]) * 0.17
	return matiere


func _bloc(nom: String, taille: Vector3, centre: Vector3, matiere: Material) -> void:
	var vue := MeshInstance3D.new()
	vue.name = nom
	var boite := BoxMesh.new()
	boite.size = taille
	boite.material = matiere
	vue.mesh = boite
	vue.position = centre
	_corps.add_child(vue)
	var forme := CollisionShape3D.new()
	forme.name = "Forme" + nom
	var boite_forme := BoxShape3D.new()
	boite_forme.size = taille
	forme.shape = boite_forme
	forme.position = centre
	_corps.add_child(forme)


func _tailler_le_socle() -> void:
	var marche := _vecteur(_r["marche_m"])
	var socle := _vecteur(_r["socle_m"])
	_bloc("Marche", marche, Vector3.UP * marche.y / 2.0, _pierre(_r["pierre"]["marche"]))
	_bloc("Socle", socle, Vector3.UP * (marche.y + socle.y / 2.0), _pierre(_r["pierre"]["socle"]))
	var corniche := Vector3(socle.x + 0.16, 0.12, socle.z + 0.16)
	_bloc("Corniche", corniche, Vector3.UP * (marche.y + socle.y - corniche.y / 2.0), _pierre(_r["pierre"]["socle"]))


# --- La gravure -------------------------------------------------------------------

# Le nom, puis le titre, dessinés une fois en blanc ; la plaque les creuse dans sa pierre.
func _graver() -> void:
	var taille := _vecteur(_r["plaque_m"])
	var fiche: Dictionary = _r["gravure"]
	gravure = SubViewport.new()
	gravure.name = "Gravure"
	gravure.size = Vector2i(LARGEUR_GRAVURE, roundi(LARGEUR_GRAVURE * taille.y / taille.x))
	gravure.transparent_bg = true
	gravure.disable_3d = true
	gravure.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(gravure)
	# Le temps que les lignes se rangent et se dessinent ; ensuite la pierre ne change plus.
	get_tree().create_timer(GRAVURE_S, false).timeout.connect(func() -> void:
		if is_instance_valid(gravure):
			gravure.render_target_update_mode = SubViewport.UPDATE_DISABLED)
	var lignes := VBoxContainer.new()
	lignes.size = Vector2(gravure.size)
	lignes.alignment = BoxContainer.ALIGNMENT_CENTER
	lignes.add_theme_constant_override("separation", int(fiche["entre_lignes"]))
	gravure.add_child(lignes)
	var titre := Titres.fiche(str(vainqueur.get("titre", "")))
	for ligne: Array in [[str(vainqueur["nom"]).to_upper(), fiche["taille_nom"]],
			[str(titre.get("nom", "")), fiche["taille_titre"]]]:
		var etiquette := Label.new()
		etiquette.text = ligne[0]
		etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		etiquette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		etiquette.custom_minimum_size.x = gravure.size.x * 0.92
		var reglages := LabelSettings.new()
		reglages.font = load(POLICE)
		reglages.font_size = int(ligne[1])
		reglages.font_color = Color.WHITE
		etiquette.label_settings = reglages
		etiquette.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lignes.add_child(etiquette)
	plaque = MeshInstance3D.new()
	plaque.name = "Plaque"
	var boite := BoxMesh.new()
	boite.size = taille
	plaque.mesh = boite
	var socle := _vecteur(_r["socle_m"])
	plaque.position = Vector3(0.0, float(_r["marche_m"][1]) + socle.y * 0.5, socle.z / 2.0 + taille.z / 2.0)
	boite.material = _pierre(_r["pierre"]["plaque"])
	var face := ShaderMaterial.new()
	face.shader = GRAVURE
	var pierre: Array = _r["pierre"]["plaque"]
	face.set_shader_parameter("pierre", load(TEXTURES % pierre[0]))
	face.set_shader_parameter("relief", load(TEXTURES % (str(pierre[0]) + "_relief")))
	face.set_shader_parameter("lettres", gravure.get_texture())
	face.set_shader_parameter("teinte", Color(str(pierre[2])))
	face.set_shader_parameter("creux", Color(str(fiche["creux"])))
	face.set_shader_parameter("repetitions", Vector2(taille.x, taille.y) * float(pierre[1]))
	face.set_shader_parameter("profondeur", float(fiche["profondeur"]))
	face.set_shader_parameter("usure", float(fiche["usure"]))
	_corps.add_child(plaque)
	# La face avant seule reçoit la gravure : un quad juste devant, dans le même bloc.
	var devant_plaque := MeshInstance3D.new()
	devant_plaque.name = "Face"
	var carre := QuadMesh.new()
	carre.size = Vector2(taille.x, taille.y)
	devant_plaque.mesh = carre
	devant_plaque.material_override = face
	devant_plaque.position = Vector3(0.0, 0.0, taille.z / 2.0 + 0.002)
	devant_plaque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plaque.add_child(devant_plaque)


# --- Le héros ---------------------------------------------------------------------

func _dresser() -> void:
	if not ResourceLoader.exists(MODELE):
		return
	figure = Node3D.new()
	figure.name = "Heros"
	figure.position.y = hauteur_du_socle()
	figure.scale = Vector3.ONE * float(_r["echelle"])
	add_child(figure)
	var modele := (load(MODELE) as PackedScene).instantiate() as Node3D
	figure.add_child(modele)
	var corps := CorpsDePierre.new()
	corps.pierre = _pierre(_r["pierre"]["figure"])
	var habit := {"equipement": vainqueur["equipement"]}
	corps.habiller(modele, habit)
	_figer(modele, habit)
	var forme := CollisionShape3D.new()
	forme.name = "FormeHeros"
	var colonne := CapsuleShape3D.new()
	colonne.radius = 0.45 * float(_r["echelle"])
	colonne.height = 1.9 * float(_r["echelle"])
	forme.shape = colonne
	forme.position.y = hauteur_du_socle() + colonne.height / 2.0
	_corps.add_child(forme)


# Une seule pose, prise une fois : l'arme tenue comme il la tenait, puis plus rien ne bouge.
func _figer(modele: Node3D, habit: Dictionary) -> void:
	var lecteur := AnimationPlayer.new()
	lecteur.name = "Pose"
	figure.add_child(lecteur)
	lecteur.root_node = lecteur.get_path_to(modele)
	var pose := str(_r["pose"])
	var tenue := ArmeEnMain.tenue(Registre.en_main(habit, "arme"))
	var haut := str(tenue.get("repos", ""))
	if not AnimationsKayKit.charger(lecteur, modele, "statue", [pose, haut] if haut != "" else [pose], []):
		return
	if haut != "" and lecteur.has_animation("statue/" + haut):
		ArmeEnMain.tenir_pendant(lecteur.get_animation_library("statue"), pose, haut)
	if not lecteur.has_animation("statue/" + pose):
		return
	lecteur.play("statue/" + pose)
	lecteur.seek(float(_r["instant_s"]), true)
	lecteur.pause()


# --- Les chemins des ennemis ----------------------------------------------------------

## Pour navigation_ennemis.gd : le pied de la statue, que tous contournent.
func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	var marche := _vecteur(_r["marche_m"]) / 2.0 + Vector3.ONE * float(_r["marge_chemins_m"])
	var coins := PackedVector3Array()
	for coin: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		coins.append(global_transform * Vector3(coin.x * marche.x, 0.0, coin.y * marche.z))
	# Sans « carve » : chacun garde en plus sa propre largeur, l'éléphant aussi.
	geometrie.add_projected_obstruction(coins, global_position.y - 0.5, hauteur_du_socle() + 3.5, false)


## Sans calque le temps d'une lecture : elle compte par ajouter_aux_chemins().
func cacher_aux_chemins(caches: bool) -> void:
	_corps.collision_layer = 0 if caches else Calques.DECOR


static func _vecteur(liste: Array) -> Vector3:
	return Vector3(float(liste[0]), float(liste[1]), float(liste[2]))
