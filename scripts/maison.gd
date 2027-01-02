extends Node3D
## =============================================================================
## maison.gd — La maison du joueur, dessinée d'après son plan (plan_maison.gd)
## =============================================================================
## Elle montre les pièces, arrête les gens et les tirs, et prévient la carte des
## chemins des ennemis. Qui a le droit de poser quoi : construction.gd.
##
## Pièces : kit « maison-modulaire » de Quaternius (assets/), agrandi 4/3 fois, ou
## celles de habits_maison.gd sur la carte d'essai : même grille, mêmes collisions. Le
## toit et le soubassement prennent la forme de la maison : ils sont calculés ici,
## car les toits du kit ne vont qu'avec des maisons de tailles fixes.

const Plan := preload("res://scripts/plan_maison.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Habits := preload("res://scripts/habits_maison.gd")
const Piece := preload("res://scripts/piece_de_maison.gd")
const Lit := preload("res://scripts/lit_de_maison.gd")
const PORTE := preload("res://scenes/porte_battante.tscn")
const COFFRE := "res://scenes/coffre_personnel.tscn"
const SOL := "res://assets/quaternius/maison-modulaire/Floor_WoodDark.gltf"
const MUR := "res://assets/quaternius/maison-modulaire/Wall_UnevenBrick_Straight.gltf"
const MUR_PORTE := "res://assets/quaternius/maison-modulaire/Wall_UnevenBrick_Door_Flat.gltf"
const CADRE := "res://assets/quaternius/maison-modulaire/DoorFrame_Flat_WoodDark.gltf"
const POTEAU := "res://assets/quaternius/maison-modulaire/Corner_Exterior_Wood.gltf"
const TUILES := {
	"albedo_texture": "res://assets/quaternius/maison-modulaire/T_RoundTiles_BaseColor.png",
	"normal_texture": "res://assets/quaternius/maison-modulaire/T_RoundTiles_Normal.png",
	"roughness_texture": "res://assets/quaternius/maison-modulaire/T_RoundTiles_Roughness.png",
}
const ECHELLE := 4.0 / 3.0
## Les modèles que dessine chaque pièce. Le poteau est à chaque bout de mur, assez
## gros pour en cacher le côté creux. Le toit est calculé.
const MODELES := {"sol": [SOL], "mur": [MUR], "porte": [MUR_PORTE, CADRE]}
const GROSSEUR_POTEAU := 1.8

## La place que prend un meuble dans sa case, avant de le tourner ("tour").
const MEUBLES := {
	"lit": AABB(Lit.PLACE - Vector3(Lit.TAILLE.x, 0.0, Lit.TAILLE.z) / 2.0, Lit.TAILLE),
	"coffre": AABB(Vector3(-0.72, 0.0, -1.12), Vector3(1.44, 0.9, 1.13)),
	"armoire": AABB(Vector3(-0.86, 0.0, -1.15), Vector3(1.72, 2.36, 1.12)),
	"brasero": AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 0.6, 1.0)),
	"lustre": AABB(Vector3(-0.6, LUSTRE_BAS, -0.66), Vector3(1.2, LUSTRE_HAUT, 1.32)),
}
## Du plancher au bas du lustre, et sa hauteur ; sa tige va chercher le toit.
const LUSTRE_BAS := 2.7
const LUSTRE_HAUT := 1.35
const DECOR := "res://scenes/meubles/%s.tscn"
## Tout ce qu'on voit d'un meuble, qui dépasse un peu de sa place : c'est cela qui ne doit pas
## entrer dans un mur.
const DESSINS := {
	"lit": AABB(Lit.PLACE - Vector3(0.64, 0.0, 0.99), Vector3(1.28, 1.4, 1.98)),
	"coffre": AABB(Vector3(-0.73, 0.0, -1.07), Vector3(1.46, 1.13, 0.97)),  # couvercle ouvert compris
	"armoire": AABB(Vector3(-0.86, 0.0, -1.15), Vector3(1.72, 2.36, 1.12)),
}
## Du milieu d'une case aux rondins, qui avancent plus loin que EPAISSEUR_MUR.
const DEDANS := Plan.CASE / 2.0 - 0.4
## Le coffre du château, un peu plus petit : il tient dans une case.
const TAILLE_COFFRE := 0.75

const HAUT_MUR := 4.16         # du sol au dessus du mur
const EPAISSEUR_MUR := 0.33
const PASSAGE := Vector2(1.5, 2.85)  # l'ouverture de la porte
const HAUT_TOIT := 4.25        # du sol au bord du toit, à l'aplomb du mur
const PENTE_TOIT := 0.62
const DEBORD_TOIT := 0.35
const EPAISSEUR_TOIT := 0.15
## Le soubassement s'évase : on y monte à pied de partout, les ennemis aussi.
const EVASEMENT := 1.43        # 35°
const ATTENTE_CHEMINS := 1.0   # s sans changement avant de refaire les chemins

var plan := Plan.new()
## Null : le kit de Quaternius.
var habits: Habits = Habits.choisir()
## maison_attaquee.gd ; null : rien ne se casse, une pièce close est un abri.
var attaque: Node3D

static var _maillages := {}

var _dessins := {}  # modèle -> MultiMeshInstance3D
var _toit: MeshInstance3D
var _toit_dessine := 0  # empreinte de ses triangles
var _soubassement: MeshInstance3D
var _corps := {}    # place -> StaticBody3D
var _fermees := {}
var _attente := -1.0  # avant de refaire les chemins ; négatif : rien à refaire


func _init() -> void:
	name = "Maison"


func _ready() -> void:
	add_to_group("batiments_ouverts")  # ennemi.gd et vagues.gd appellent porte()
	add_to_group("constructions")      # navigation_ennemis.gd
	add_to_group(&"abris")             # pluie.gd
	for modele: String in habits.modeles() if habits != null else [SOL, MUR, MUR_PORTE, CADRE, POTEAU]:
		var dessin := MultiMeshInstance3D.new()
		dessin.multimesh = MultiMesh.new()
		dessin.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		dessin.multimesh.mesh = habits.maillage(modele) if habits != null else maillage(modele)
		add_child(dessin)
		_dessins[modele] = dessin
	if habits != null:
		_toit = _surface(habits.matieres_du_toit())
		_soubassement = _surface([habits.matiere("muret")])
	else:
		var tuiles := StandardMaterial3D.new()
		tuiles.normal_enabled = true
		for texture: String in TUILES:
			tuiles.set(texture, load(TUILES[texture]))
		_toit = _surface([tuiles, _matiere("MI_WoodTrim")])
		_soubassement = _surface([pierre()])
	redessiner()


func _process(delta: float) -> void:
	if _attente >= 0.0:
		_attente -= delta
		if _attente < 0.0:
			Navigation.refaire(self)


## À appeler quand le plan a changé.
func redessiner() -> void:
	get_tree().call_group("herbe_lande", "relire_les_constructions")
	_fermees = plan.fermees()
	_dessiner_les_pieces()
	_dessiner_le_soubassement()
	_dessiner_le_toit()
	_poser_les_corps()
	_attente = ATTENTE_CHEMINS
	if attaque != null:
		attaque.actualiser()


# L'herbe repousse (sol_lande.gd), une fois la maison partie pour de bon.
func _exit_tree() -> void:
	get_tree().call_group.call_deferred("herbe_lande", "relire_les_constructions")


## Ce que la maison couvre, en rectangles (x, z) : l'herbe n'y pousse pas.
func emprise_au_sol() -> Array[Rect2]:
	var places: Array[Rect2] = []
	for ou: Vector3i in plan.pieces:
		if ou.z == Plan.SOL:
			places.append(Rect2(Vector2(ou.x, ou.y) * Plan.CASE, Vector2.ONE * Plan.CASE))
	return places


## Vrai si ce point est à l'abri : dans une pièce close, ou sur le toit. Les
## ennemis n'y vont pas et rentrent chez eux, comme au donjon.
func porte(point: Vector3) -> bool:
	var case := Plan.case_de(point)
	if not plan.a_un_sol(case):
		return false
	var hauteur: float = point.y - plan.niveau(Plan.sol(case))
	return (_fermees.has(case) and hauteur > -1.0) or (plan.a_un_toit(case) and hauteur > 3.0)


## Vrai si [param point] est sous le toit : il n'y pleut pas (pluie.gd).
func abrite(point: Vector3) -> bool:
	return contient(point) and plan.a_un_toit(Plan.case_de(point))


## Vrai sur le plancher de la maison, close ou non.
func contient(point: Vector3) -> bool:
	var case := Plan.case_de(point)
	return plan.a_un_sol(case) and absf(point.y - plan.niveau(Plan.sol(case))) < 1.0


## Vrai si les ennemis cassent pour entrer là, au lieu de renoncer : dans une pièce close,
## sous le toit.
func se_force(point: Vector3) -> bool:
	var case := Plan.case_de(point)
	if attaque == null or not _fermees.has(case):
		return false
	var hauteur: float = point.y - plan.niveau(Plan.sol(case))
	return hauteur > -1.0 and hauteur < 3.0


func borde_une_piece_close(ou: Vector3i) -> bool:
	return Plan.cases_de(ou).any(func(case: Vector2i) -> bool: return _fermees.has(case))


## Au sol, au milieu de l'épaisseur de ce mur ou de cette porte ; x le long.
func repere_du_bord(ou: Vector3i) -> Transform3D:
	return _repere_du_mur(ou, plan.pieces[ou]["tour"], plan.niveau(ou)) \
		* Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -EPAISSEUR_MUR / 2.0))


func porte_ouverte(ou: Vector3i) -> bool:
	return _corps.has(ou) and _corps[ou].has_node("Battant") and _corps[ou].get_node("Battant").ouverte


## De combien cette pièce s'est abîmée : 0, 1 ou 2.
func cran_de(ou: Vector3i) -> int:
	return attaque.cran(ou) if attaque != null else 0


## Une pièce s'est abîmée ou remise : seul son dessin change. Faux si le kit n'a pas de
## modèle abîmé : des fentes le remplacent (fissures.gd).
func montrer_l_usure(ou: Vector3i) -> bool:
	if habits == null:
		return false
	_dessiner_les_pieces()
	if _corps.has(ou) and _corps[ou].has_node("Battant"):
		_corps[ou].get_node("Battant").habiller(habits.maillage(habits.abime(habits.fiche["battant"], cran_de(ou))))
	return true


## Ce qui vole quand une pièce cède.
func debris() -> Mesh:
	if habits != null:
		return habits.maillage(habits.fiche["eclat"])
	var bloc := BoxMesh.new()
	bloc.size = Vector3(0.42, 0.24, 0.3)
	bloc.material = pierre()
	return bloc


static func pierre() -> Material:
	return _matiere("MI_UnevenBrick")


## La hauteur du soubassement sous ce point, ou null à côté. [param case] et ses
## hauteurs : ceux d'un sol posé ou à poser.
static func dessus(case: Vector2i, y: float, bas: float, point: Vector3) -> Variant:
	var milieu := Plan.centre(Plan.sol(case))
	var ecart := maxf(absf(point.x - milieu.x), absf(point.z - milieu.z)) - Plan.CASE / 2.0
	var hauteur := y - maxf(ecart, 0.0) / EVASEMENT
	return hauteur if hauteur >= bas else null


## La pièce que touche ce corps (rayon, clic) : sa place, ou null.
func place_de(corps: Object) -> Variant:
	return corps.get_meta("place") if corps is Node and corps.has_meta("place") else null


## Les corps des pièces, sauf les sols si [param sans_les_sols] : un rayon qui les
## ignore traverse les murs et trouve le sol derrière.
func corps_a_ignorer(sans_les_sols := false) -> Array[RID]:
	var rids: Array[RID] = []
	for ou: Vector3i in _corps:
		if sans_les_sols and ou.z == Plan.SOL:
			continue
		rids.append(_corps[ou].get_rid())
		for enfant in _corps[ou].get_children():
			if enfant is StaticBody3D:
				rids.append(enfant.get_rid())
	return rids


# --- Dessin -------------------------------------------------------------------

static func maillage(modele: String) -> Mesh:
	if not _maillages.has(modele):
		var scene: Node = (load(modele) as PackedScene).instantiate()
		_maillages[modele] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _maillages[modele]


# Une matière du kit, prise sur le mur : il a la pierre et le bois.
static func _matiere(nom: String) -> Material:
	var mur := maillage(MUR)
	for i in mur.get_surface_count():
		if mur.surface_get_material(i).resource_name == nom:
			return mur.surface_get_material(i)
	push_error("maison.gd : matière %s introuvable" % nom)
	return null


## Où se dessine une pièce posée à cette place, sur un sol à la hauteur [param y].
func repere(ou: Vector3i, tour: int, y: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, tour * PI / 2.0).scaled(Vector3.ONE * (1.0 if habits != null else ECHELLE)),
		Plan.centre(ou) + Vector3.UP * y)


## Le dessin de ce mur ou de cette porte à cette place, pour l'aperçu.
func apercu(piece: String, ou: Vector3i) -> Mesh:
	return habits.maillage(habits.modele_de(piece, ou)) if habits != null else maillage(MODELES[piece][0])


func _dessiner_les_pieces() -> void:
	var reperes := {}
	for modele: String in _dessins:
		reperes[modele] = []
	var poteaux := {}
	for ou: Vector3i in plan.pieces:
		var piece: Dictionary = plan.pieces[ou]
		if ou.z in [Plan.TOIT, Plan.MEUBLE, Plan.PLAFOND]:
			continue
		var y: float = plan.niveau(ou)
		for modele: String in [habits.modele_de(piece["piece"], ou, cran_de(ou))] if habits != null else MODELES[piece["piece"]]:
			reperes[modele].append(repere(ou, piece["tour"], y))
		if ou.z != Plan.SOL:
			for bout: Vector2i in [Vector2i.ZERO, Vector2i.DOWN if ou.z == Plan.BORD_X else Vector2i.RIGHT]:
				poteaux[Vector2i(ou.x, ou.y) + bout] = y
	var gros := Vector3(GROSSEUR_POTEAU, 1.0, GROSSEUR_POTEAU) * ECHELLE
	for coin: Vector2i in poteaux:
		if habits != null:
			reperes[habits.fiche["poteau"]].append(habits.repere_poteau(coin, poteaux[coin]))
			continue
		reperes[POTEAU].append(Transform3D(Basis.from_scale(gros),
			Vector3(coin.x * Plan.CASE, poteaux[coin], coin.y * Plan.CASE)))
	for modele: String in _dessins:
		var paquet: MultiMesh = _dessins[modele].multimesh
		paquet.instance_count = reperes[modele].size()
		for i in reperes[modele].size():
			paquet.set_instance_transform(i, reperes[modele][i])


func _surface(matieres: Array) -> MeshInstance3D:
	var vue := MeshInstance3D.new()
	vue.set_meta("matieres", matieres)
	add_child(vue)
	return vue


# Un triangle vu du côté [param vers], quel que soit l'ordre des points.
static func _triangle(st: SurfaceTool, points: Array, uvs: Array, vers: Vector3) -> void:
	var plat := Plane(points[0], points[1], points[2])
	var ordre := [0, 1, 2] if plat.normal.dot(vers) > 0.0 else [0, 2, 1]
	for i: int in ordre:
		st.set_normal(plat.normal * (1.0 if ordre[1] == 1 else -1.0))
		st.set_uv(uvs[i])
		st.add_vertex(points[i])


## Les 8 coins du soubassement d'une case : 4 en haut, 4 en bas.
static func _coins(case: Vector2i, y: float, bas: float) -> PackedVector3Array:
	var milieu := Plan.centre(Plan.sol(case))
	var points := PackedVector3Array()
	for etage: Vector2 in [Vector2(y, 0.0), Vector2(bas, (y - bas) * EVASEMENT)]:
		for coin: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var loin: float = Plan.CASE / 2.0 + etage.y
			points.append(Vector3(milieu.x + coin.x * loin, etage.x, milieu.z + coin.y * loin))
	return points


func _dessiner_le_soubassement() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ou: Vector3i in plan.pieces:
		if ou.z != Plan.SOL:
			continue
		var case := Vector2i(ou.x, ou.y)
		_soubassement_de(st, case, plan.pieces[ou])
	_finir(_soubassement, [st] if not plan.pieces.is_empty() else [])


# Avec [param dessus_aussi], la forme pleine que lisent les chemins des ennemis.
func _soubassement_de(st: SurfaceTool, case: Vector2i, piece: Dictionary, dessus_aussi := false) -> void:
	var p := _coins(case, piece["y"], piece["bas"])
	var cotes: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for i in 4:
		if plan.a_un_sol(case + cotes[i]):
			continue
		var j := (i + 1) % 4
		if habits != null and not dessus_aussi:
			habits.pente(st, [p[i], p[j]], [p[4 + i], p[4 + j]])
			continue
		var vers := Vector3(cotes[i].x, 0.5, cotes[i].y)
		var long := Vector3(absf(cotes[i].y), 0.0, absf(cotes[i].x))
		var uv := func(q: Vector3) -> Vector2: return Vector2(q.dot(long), -q.y * 1.75) / 2.7
		for trois: Array in [[p[i], p[j], p[4 + j]], [p[i], p[4 + j], p[4 + i]]]:
			_triangle(st, trois, trois.map(uv), vers)
	if dessus_aussi:
		for trois: Array in [[p[0], p[1], p[2]], [p[0], p[2], p[3]]]:
			_triangle(st, trois, [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], Vector3.UP)


func _finir(vue: MeshInstance3D, surfaces: Array) -> void:
	var forme := ArrayMesh.new()
	for i in surfaces.size():
		var st: SurfaceTool = surfaces[i]
		if habits != null:
			st.generate_normals()
		st.generate_tangents()
		st.commit(forme)
		forme.surface_set_material(i, vue.get_meta("matieres")[i])
	vue.mesh = forme


# --- Toit ---------------------------------------------------------------------

## Le toit de ces cases ({case: vrai}), en triangles : [{"case", "points",
## "fil"}]. Il monte depuis tous les bords, donc il prend seul la forme de la
## maison : une pointe sur une case, un faîte sur un rectangle, une noue dans un
## L. Chaque case est coupée en quatre ; la hauteur d'un point compte ses pas
## jusqu'au bord. "fil" : le point dans son quart, pour les planches.
static func triangles_du_toit(cases: Dictionary) -> Array:
	var plein := func(a: int, b: int) -> bool:
		return cases.has(Vector2i(floori(a / 2.0), floori(b / 2.0)))
	var pas := {}
	var bouts := {}
	for case: Vector2i in cases:
		for a in range(2 * case.x, 2 * case.x + 3):
			for b in range(2 * case.y, 2 * case.y + 3):
				var autour := [plein.call(a - 1, b - 1), plein.call(a, b - 1), plein.call(a - 1, b), plein.call(a, b)]
				if autour.has(false):
					pas[Vector2i(a, b)] = 0
				bouts[Vector2i(a, b)] = _debord(autour)
	var rang := 0
	while pas.size() < bouts.size():
		for point: Vector2i in bouts:
			if not pas.has(point) and _touche(pas, point, rang):
				pas[point] = rang + 1
		rang += 1
	var triangles := []
	for case: Vector2i in cases:
		for quart: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var c: Array[Vector2i] = []
			var p: Array[Vector3] = []
			for coin: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var ici: Vector2i = 2 * case + quart + coin
				var bout: Vector2 = bouts[ici]
				c.append(coin)
				p.append(Vector3(ici.x * Plan.CASE / 2.0 + bout.x * DEBORD_TOIT,
					(pas[ici] * Plan.CASE / 2.0 - (DEBORD_TOIT if bout != Vector2.ZERO else 0.0)) * PENTE_TOIT,
					ici.y * Plan.CASE / 2.0 + bout.y * DEBORD_TOIT))
			# L'arête (ou la noue) passe par les deux coins de hauteurs différentes.
			var trois := [[0, 1, 2], [0, 2, 3]] if absf(p[0].y - p[2].y) >= absf(p[1].y - p[3].y) \
				else [[1, 2, 3], [1, 3, 0]]
			for t: Array in trois:
				triangles.append({"case": case, "points": t.map(func(i: int) -> Vector3: return p[i]),
					"fil": t.map(func(i: int) -> Vector2: return Vector2(c[i]))})
	return triangles


static func _touche(pas: Dictionary, point: Vector2i, rang: int) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if pas.get(point + Vector2i(dx, dz), -1) == rang:
				return true
	return false


# Vers où le bord du toit dépasse ici. [param autour] : les quatre quarts qui se
# touchent en ce point, couverts ou non (nord-ouest, nord-est, sud-ouest, sud-est).
static func _debord(autour: Array) -> Vector2:
	var cotes := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	if autour.count(true) == 3:
		return cotes[autour.find(false)]
	return Vector2(float(autour[1] or autour[3]) - float(autour[0] or autour[2]),
		float(autour[2] or autour[3]) - float(autour[0] or autour[1])) * -1.0


func _dessiner_le_toit() -> void:
	if habits != null:
		var triangles := _toit_en_place()
		if triangles.hash() != _toit_dessine:  # poser un mur ne refait pas le toit
			_toit_dessine = triangles.hash()
			var surfaces := habits.dessiner_le_toit(triangles, self)
			_finir(_toit, surfaces if not triangles.is_empty() else [])
		return
	var tuiles := SurfaceTool.new()
	var planches := SurfaceTool.new()
	tuiles.begin(Mesh.PRIMITIVE_TRIANGLES)
	planches.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bande := func(fil: Vector2) -> Vector2: return Vector2(fil.x * 0.7, 0.33 + fil.y * 0.27)
	var bords := {}  # arête -> case, tant qu'un seul triangle la touche
	for t: Dictionary in _toit_en_place():
		var points: Array = t["points"]
		for i in 3:
			var a: Vector3 = points[i]
			var b: Vector3 = points[(i + 1) % 3]
			var arete := [a, b] if a < b else [b, a]
			if not bords.erase(arete):
				bords[arete] = t["case"]
		var sens := Plane(points[0], points[1], points[2]).normal
		sens *= signf(sens.y)
		var bas := Vector2(sens.x, sens.z).normalized() if absf(sens.y) < 0.999 else Vector2.DOWN
		var cote := Vector2(-bas.y, bas.x)
		_triangle(tuiles, points, points.map(func(q: Vector3) -> Vector2:
			var plat := Vector2(q.x, q.z)
			return Vector2(plat.dot(cote), plat.dot(bas) * 1.18) / 2.0), Vector3.UP)
		_triangle(planches, points.map(func(q: Vector3) -> Vector3: return q + Vector3.DOWN * EPAISSEUR_TOIT),
			t["fil"].map(bande), Vector3.DOWN)
	for arete: Array in bords:
		var a: Vector3 = arete[0]
		var b: Vector3 = arete[1]
		var bas := Vector3.DOWN * EPAISSEUR_TOIT
		var vers := (a + b) / 2.0 - Plan.centre(Plan.sol(bords[arete]))
		vers.y = 0.0
		for trois: Array in [[0, 1, 2], [0, 2, 3]]:
			_triangle(planches, trois.map(func(i: int) -> Vector3: return [a, b, b + bas, a + bas][i]),
				trois.map(func(i: int) -> Vector2: return [Vector2(0.0, 0.33), Vector2(0.7, 0.33), Vector2(0.7, 0.4), Vector2(0.0, 0.4)][i]), vers)
	_finir(_toit, [tuiles, planches] if not bords.is_empty() else [])


# Les triangles du toit à leur vraie hauteur, avec la tranche des bords.
func _toit_en_place() -> Array:
	var cases := {}
	for ou: Vector3i in plan.pieces:
		if ou.z == Plan.TOIT:
			cases[Vector2i(ou.x, ou.y)] = true
	var triangles := triangles_du_toit(cases)
	for t: Dictionary in triangles:
		var haut: float = plan.niveau(Plan.toit(t["case"])) + HAUT_TOIT
		t["points"] = t["points"].map(func(q: Vector3) -> Vector3: return q + Vector3.UP * haut)
	return triangles


# --- Collisions et chemins ----------------------------------------------------

func _poser_les_corps() -> void:
	for ou: Vector3i in _corps.keys():
		# Le toit change de forme avec ses voisins : il est toujours refait, et le lustre avec lui.
		if ou.z in [Plan.TOIT, Plan.PLAFOND] or not is_same(plan.pieces.get(ou), _corps[ou].get_meta("piece")):
			if "fenetre" in _corps[ou]:
				_corps[ou].fenetre.fermer()  # détruit ou repris coffre ouvert : l'objet tenu à la souris retourne à sa place
			_corps[ou].free()
			_corps.erase(ou)
	var faces := {}
	for t: Dictionary in _toit_en_place():
		var cle := Plan.toit(t["case"])
		if not faces.has(cle):
			faces[cle] = PackedVector3Array()
		faces[cle].append_array(PackedVector3Array(t["points"]))
	for ou: Vector3i in plan.pieces:
		if _corps.has(ou):
			continue
		var piece: Dictionary = plan.pieces[ou]
		if ou.z in [Plan.MEUBLE, Plan.PLAFOND]:
			_poser_le_meuble(ou, piece)
			continue
		var corps: StaticBody3D = StaticBody3D.new()
		if attaque != null:
			corps = Piece.new()
			corps.attaque = attaque
		corps.collision_layer = Calques.DECOR
		corps.collision_mask = 0
		corps.set_meta("place", ou)
		corps.set_meta("piece", piece)
		_corps[ou] = corps
		if ou.z == Plan.SOL:
			var bloc := ConvexPolygonShape3D.new()
			bloc.points = _coins(Vector2i(ou.x, ou.y), piece["y"], piece["bas"])
			_forme(corps, bloc)
		elif ou.z == Plan.TOIT:
			var couvert := ConcavePolygonShape3D.new()
			couvert.backface_collision = true
			couvert.set_faces(faces[ou])
			_forme(corps, couvert)
		else:
			corps.transform = _repere_du_mur(ou, piece["tour"], plan.niveau(ou))
			for boite: AABB in _boites(piece["piece"]):
				var plein := BoxShape3D.new()
				plein.size = boite.size
				_forme(corps, plein, boite.get_center())
			if piece["piece"] == "porte":
				var battant := PORTE.instantiate()
				battant.ouverture = PASSAGE
				battant.position.z = -EPAISSEUR_MUR / 2.0
				if habits != null:
					battant.battant = habits.maillage(habits.fiche["battant"])
					battant.epaisseur = 1.0
					corps.add_child(habits.lanterne())
				battant.set_meta("place", ou)
				battant.name = "Battant"
				corps.add_child(battant)
				if attaque != null:
					battant.bascule.connect(attaque.ouvrir_les_chemins)
		add_child(corps)
	_pousser_les_meubles()


func _poser_le_meuble(ou: Vector3i, piece: Dictionary) -> void:
	var meuble: StaticBody3D
	if piece["piece"] == "lit":
		meuble = Lit.new()
	elif piece["piece"] in Plan.DECOR:
		meuble = load(DECOR % piece["piece"]).instantiate()
	else:
		meuble = load(COFFRE).instantiate()
		meuble.taille = TAILLE_COFFRE
	meuble.collision_layer = Calques.DECOR
	meuble.set_meta("place", ou)
	meuble.set_meta("piece", piece)
	_caler_le_meuble(ou, meuble)
	if piece["piece"] == "lustre":
		_suspendre(meuble)
	_corps[ou] = meuble
	add_child(meuble)
	if piece["piece"] == "coffre" and attaque != null:
		attaque.garder_le_coffre(meuble)


# Sa tige monte jusqu'aux planches du toit, qui sont plus hautes au milieu d'une grande maison.
func _suspendre(lustre: Node3D) -> void:
	var plancher := lustre.position.y
	var toit := plancher + HAUT_TOIT
	for t: Dictionary in _toit_en_place():
		var p: Array = t["points"]
		var ici: Variant = Geometry3D.ray_intersects_triangle(lustre.position + Vector3(0.01, 0.0, 0.013), Vector3.UP, p[0], p[1], p[2])
		if ici != null:
			toit = ici.y
			break
	var longueur := maxf(toit - plancher - LUSTRE_BAS - LUSTRE_HAUT, 0.0)
	lustre.position.y += LUSTRE_BAS
	var tige := lustre.get_node("Tige") as Node3D
	tige.position.y = LUSTRE_HAUT + longueur / 2.0
	tige.scale.y = maxf(longueur, 0.01)


func _caler_le_meuble(ou: Vector3i, meuble: Node3D) -> void:
	var piece: Dictionary = plan.pieces[ou]
	meuble.transform = repere_du_meuble(piece["piece"], ou, piece["tour"], plan.niveau(ou))
	if piece["piece"] == "coffre":
		meuble.position += meuble.basis * Vector3(0.0, 0.0, MEUBLES["coffre"].get_center().z)
	meuble.set_meta("murs", _murs_autour(ou))


# Un mur bâti après le meuble le pousse. Un mur tombé ne le fait pas revenir.
func _pousser_les_meubles() -> void:
	for ou: Vector3i in plan.pieces:
		if ou.z == Plan.MEUBLE and _murs_autour(ou).any(func(cote: Vector2i) -> bool: return not cote in _corps[ou].get_meta("murs")):
			_caler_le_meuble(ou, _corps[ou])


# Les côtés de cette case fermés par un mur ou une porte.
func _murs_autour(ou: Vector3i) -> Array:
	return Plan.VOISINES.filter(func(cote: Vector2i) -> bool: return plan.pieces.has(Plan.bord(Vector2i(ou.x, ou.y), cote)))


## Au milieu de la case, à la hauteur [param y] du plancher, écarté des murs qu'il toucherait.
## Entre deux murs trop proches pour lui, il reste au milieu.
func repere_du_meuble(piece: String, ou: Vector3i, tour: int, y: float) -> Transform3D:
	var repere := Transform3D(Basis(Vector3.UP, tour * PI / 2.0), Plan.centre(ou) + Vector3.UP * y)
	if not DESSINS.has(piece):
		return repere
	var dessin: AABB = Transform3D(repere.basis, Vector3.ZERO) * (DESSINS[piece] as AABB)
	var murs := _murs_autour(ou)
	for axe: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		var cote := Vector2i.RIGHT if axe == Vector3.AXIS_X else Vector2i.DOWN
		var avant := maxf(-DEDANS - dessin.position[axe], 0.0) if -cote in murs else 0.0
		var apres := maxf(dessin.end[axe] - DEDANS, 0.0) if cote in murs else 0.0
		if -cote in murs and cote in murs and dessin.size[axe] > 2.0 * DEDANS:
			repere.origin[axe] -= dessin.get_center()[axe]
		else:
			repere.origin[axe] += avant - apres
	return repere


static func _forme(corps: StaticBody3D, forme: Shape3D, ou := Vector3.ZERO) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = ou
	corps.add_child(collision)


static func _repere_du_mur(ou: Vector3i, tour: int, y: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, tour * PI / 2.0), Plan.centre(ou) + Vector3.UP * y)


## Ce qui est plein dans un mur ou une porte, dans son repère.
static func _boites(piece: String) -> Array[AABB]:
	var bord := Vector3(-Plan.CASE / 2.0, 0.0, -EPAISSEUR_MUR)
	if piece == "mur":
		return [AABB(bord, Vector3(Plan.CASE, HAUT_MUR, EPAISSEUR_MUR))]
	var cote := (Plan.CASE - PASSAGE.x) / 2.0
	return [AABB(bord, Vector3(cote, HAUT_MUR, EPAISSEUR_MUR)),
		AABB(bord + Vector3.RIGHT * (cote + PASSAGE.x), Vector3(cote, HAUT_MUR, EPAISSEUR_MUR)),
		AABB(bord + Vector3(cote, PASSAGE.y, 0.0), Vector3(PASSAGE.x, HAUT_MUR - PASSAGE.y, EPAISSEUR_MUR))]


## Pour navigation_ennemis.gd : les sols, où l'on marche, les meubles et les murs. Une porte
## compte comme un mur plein, même ouverte : les ennemis n'entrent pas.
func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sols := false
	for ou: Vector3i in plan.pieces:
		if ou.z == Plan.SOL:
			sols = true
			_soubassement_de(st, Vector2i(ou.x, ou.y), plan.pieces[ou], true)
		elif ou.z == Plan.MEUBLE:
			var place: AABB = MEUBLES[plan.pieces[ou]["piece"]]
			var meuble := BoxMesh.new()
			meuble.size = place.size
			geometrie.add_faces(meuble.get_faces(), repere_du_meuble(plan.pieces[ou]["piece"], ou, plan.pieces[ou]["tour"], plan.niveau(ou))
				* Transform3D(Basis.IDENTITY, place.get_center()))
		elif ou.z in Plan.BORDS:
			var bloc := BoxMesh.new()
			bloc.size = Vector3(Plan.CASE, HAUT_MUR, EPAISSEUR_MUR)
			geometrie.add_faces(bloc.get_faces(), _repere_du_mur(ou, plan.pieces[ou]["tour"], plan.niveau(ou))
				* Transform3D(Basis.IDENTITY, Vector3(0.0, HAUT_MUR / 2.0, -EPAISSEUR_MUR / 2.0)))
	if sols:
		geometrie.add_faces(st.commit().get_faces(), Transform3D.IDENTITY)


## Pour navigation_ennemis.gd : sans calque le temps d'une lecture, les pièces ne
## comptent pas dans le décor, qui n'est lu qu'une fois.
func cacher_aux_chemins(caches: bool) -> void:
	for corps: StaticBody3D in find_children("*", "StaticBody3D", true, false):
		corps.collision_layer = 0 if caches else Calques.DECOR
