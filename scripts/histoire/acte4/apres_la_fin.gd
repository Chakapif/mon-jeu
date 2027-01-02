extends Node
## =============================================================================
## apres_la_fin.gd — Le Nord endormi : ce qui reste, une fois l'histoire finie
## =============================================================================
## Histoire, quête 18 : un « decor » de la fiche (si « fait:fin_eteinte »), reposé à
## chaque ouverture de carte. L'eau du lac est claire, les squelettes sont assis et ne
## se relèvent plus (ceux qui arrivent ensuite aussi), la forteresse est presque vide
## (sauf « restent »), et le mur porte le dernier nom. Ses fonctions servent aussi à
## le_nord_s_endort.gd, au moment où le Néant se referme.

const Outils := preload("res://scripts/histoire/acte4/outils_acte4.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const EAU_NOIRE := Color(0.01, 0.01, 0.02, 0.97)
const EAU_CLAIRE := Color(0.45, 0.62, 0.7, 0.55)
const REGARD_S := 2.0
const MUR := &"mur_des_noms"

var _deroulement
var _attente := 0.0


## Appelé par l'histoire quand le décor est posé.
func poser(deroulement, _decor: Dictionary) -> void:
	_deroulement = deroulement
	var fiche := Recit.par_numero(18, deroulement.dossier)
	var scene := get_tree().current_scene
	poser_l_eau(scene, fiche, EAU_CLAIRE)
	var assis := asseoir_les_squelettes(self)
	var partis := vider_la_forteresse(self, fiche)
	dresser_le_mur(self, fiche, deroulement.lire_compte.call())
	Outils.noter(self, "après la fin : l'eau est claire, %d squelettes assis, %d places vides" % [assis, partis])


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = REGARD_S
	var assis := asseoir_les_squelettes(self)
	if assis > 0:
		Outils.noter(self, "après la fin : %d squelettes de plus s'assoient" % assis)


static func reglage(fiche: Dictionary, cle: String, defaut: Variant) -> Variant:
	return fiche.get("reglages", {}).get(cle, defaut)


## L'eau du lac, noire ou claire : un disque posé à sa surface (« lac », « lac_demi_axes_m »).
static func poser_l_eau(scene: Node, fiche: Dictionary, couleur: Color) -> MeshInstance3D:
	if scene == null:
		return null
	var eau := scene.get_node_or_null("EauDuLac") as MeshInstance3D
	if eau == null:
		var disque := CylinderMesh.new()
		disque.top_radius = 1.0
		disque.bottom_radius = 1.0
		disque.height = 0.02
		disque.radial_segments = 48
		eau = MeshInstance3D.new()
		eau.name = "EauDuLac"
		eau.mesh = disque
		var demi: Array = reglage(fiche, "lac_demi_axes_m", [30.0, 25.0])
		eau.scale = Vector3(float(demi[0]), 1.0, float(demi[1]))
		var matiere := StandardMaterial3D.new()
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.roughness = 0.05
		matiere.metallic = 0.3
		eau.material_override = matiere
		eau.add_to_group(&"de_l_histoire")
		scene.add_child(eau)
		eau.global_position = Outils.vers_vecteur(reglage(fiche, "lac", [100.0, -0.5, -105.0]))
	(eau.material_override as StandardMaterial3D).albedo_color = couleur
	return eau


## Ils s'assoient, comme fatigués, et ne se relèvent plus. Renvoie combien.
static func asseoir_les_squelettes(noeud: Node) -> int:
	var assis := 0
	for ennemi: Node in noeud.get_tree().get_nodes_in_group("ennemis"):
		var donnees: Variant = ennemi.get("donnees")
		if not ennemi is Node3D or not donnees is Dictionary or str(donnees.get("famille", "")) != "squelette":
			continue
		var squelette := ennemi as Node3D
		squelette.process_mode = Node.PROCESS_MODE_DISABLED
		squelette.remove_from_group("ennemis")
		var tween := noeud.get_tree().create_tween()
		tween.tween_property(squelette, "position:y", squelette.position.y - 0.55, randf_range(1.5, 3.0)).set_trans(Tween.TRANS_SINE)
		tween.parallel().tween_property(squelette, "rotation:x", deg_to_rad(randf_range(-14.0, -6.0)), 2.0)
		assis += 1
	return assis


## La forteresse presque vide : tous partis, sauf « restent » (un nom de personnages.json, ou
## l'identifiant d'un PNJ : « pnj_chauffeur », le train mène toujours ailleurs). Renvoie combien.
static func vider_la_forteresse(noeud: Node, fiche: Dictionary) -> int:
	var restent: Array = reglage(fiche, "restent", ["isaure"])
	var partis := 0
	for pnj: Node in noeud.get_tree().get_nodes_in_group("pnj_amicaux").duplicate():
		var id_pnj := str(pnj.get("id_pnj"))
		var qui := Recit.qui_est(id_pnj)
		if pnj is Node3D and not qui in restent and not id_pnj in restent:
			(pnj as Node3D).visible = false
			pnj.process_mode = Node.PROCESS_MODE_DISABLED
			pnj.remove_from_group("pnj_amicaux")
			partis += 1
	return partis


## Le mur des noms : celui de la cour (acte1a/mur_des_noms.gd). Sur une carte qui n'en a pas, un mur
## tout simple, à la place vide de Roland (ou « mur ») : les derniers noms gravés.
static func dresser_le_mur(noeud: Node, fiche: Dictionary, compte: Dictionary) -> Node3D:
	var scene := noeud.get_tree().current_scene
	if scene == null:
		return null
	var mur := noeud.get_tree().get_first_node_in_group(MUR) as Node3D
	if mur != null:
		return mur
	var ou := Outils.vers_vecteur(reglage(fiche, "mur", [6.0, 0.0, -14.0]))
	var roland := Outils.pnj(noeud, Recit.pnj_de("roland"))
	if roland != null:
		ou = roland.global_position + Vector3(0, 0, -2.0)
	mur = Node3D.new()
	mur.name = "MurDesNoms"
	mur.add_to_group(MUR)
	mur.add_to_group(&"de_l_histoire")
	scene.add_child(mur)
	ou.y = Outils.sol(mur, ou.x, ou.z, ou.y)
	mur.global_position = ou
	Outils.bloc(mur, Vector3(4.0, 2.6, 0.5), Vector3(0, 1.3, 0), Color(0.32, 0.31, 0.3))
	var noms := Label3D.new()
	noms.name = "Noms"
	var lignes := Compte.mur(compte)
	noms.text = "\n".join(PackedStringArray(lignes.slice(maxi(lignes.size() - 12, 0)).map(
		func(l: Dictionary) -> String: return str(l["nom"]))))
	noms.font_size = 22
	noms.pixel_size = 0.004
	noms.modulate = Color(0.12, 0.12, 0.12)
	noms.position = Vector3(-0.8, 1.4, 0.26)
	mur.add_child(noms)
	Outils.noter(noeud, "le mur des noms, %d noms, en (%.0f, %.0f, %.0f)" % [lignes.size(), ou.x, ou.y, ou.z])
	return mur
