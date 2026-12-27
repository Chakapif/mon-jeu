extends SceneTree
## =============================================================================
## verifier_monde.gd — contrôle permanent des invariants géométriques du monde
## =============================================================================
##
## POURQUOI CE SCRIPT
## Chaque bug trouvé jusqu'ici dans ce projet (arbre planté dans le château,
## caméra à l'envers au démarrage, pente trop raide pour marcher, collision
## désynchronisée de son arbre...) a été découvert par un script jetable,
## écrit pour l'occasion puis supprimé. Rien n'empêchait alors que le même
## bug revienne au prochain changement. Ce script remplace ces scripts
## jetables par un contrôle qu'on peut relancer à tout moment.
##
## USAGE (toujours en --headless, jamais de fenêtre) :
##   godot --headless --path <dossier_du_projet> --script res://outils/verifier_monde.gd
##
## CODE DE SORTIE : 0 si tous les contrôles passent, 1 si au moins un échoue.
## C'est ce code que doit lire un script d'automatisation (outils/verifier.sh).
##
## TOLÉRANCE AUX ABSENCES : si scenes/main.tscn ou un nœud attendu n'existe
## pas (scène renommée, pas encore créée...), le contrôle concerné est
## annoncé "IGNORE" et le script continue avec les suivants. Le but est de ne
## jamais planter, même sur un projet en chantier. Lancé seul, un IGNORE ne
## change pas le code de sortie ; outils/verifier.sh, lui, exige 0 ignoré.
##
## OBJETS DE DÉCOR : les invariants 1 et 2 ne listent aucune scène. Ils
## découvrent tout ce qui a un maillage dans main.tscn, sauf le terrain et le
## joueur : ajouter une scène de décor à main.tscn suffit pour qu'elle soit
## contrôlée. Le détail par scène est affiché à chaque lancement.
##
## LES 7 INVARIANTS CONTRÔLÉS (un par fonction `verifier_...`, dans l'ordre) :
##   1. Zones interdites autour du château et du couloir d'accès, mesurées
##      sur l'emprise réelle (AABB du maillage × échelle), pas sur le centre.
##   2. Assise sur le terrain : rien ne doit flotter au-dessus du sol ni s'y
##      enfoncer anormalement (flottement mesuré au point d'appui de la base,
##      enfoncement sous toute l'empreinte).
##   3. Synchronisation entre les arbres visuels en MultiMesh (forest_far.tscn)
##      et leurs StaticBody3D de collision, appariés par l'ordre du fichier.
##   4. Pentes du terrain : aucune face à plus de 45° (seuil de marche par
##      défaut d'un CharacterBody3D), avec une marge d'alerte avant le seuil.
##   5. Orientation de la caméra au démarrage : derrière le chevalier, et
##      regardant dans le même sens que lui.
##   6. Fermeture de la carte : murs invisibles sans trou sur le périmètre,
##      assez hauts pour ne pas être sautés.
##   7. Intégrité du maillage du terrain : pas de triangle dégénéré, pas de
##      coordonnée invalide, mêmes dimensions entre le maillage visuel et sa
##      collision.
##
## CE QUE CE SCRIPT NE CONTRÔLE PAS (laissé de côté volontairement — le
## rapport final en donne la raison) : voir la fin du fichier de rapport
## livré avec ce chantier. Rien n'est ajouté ici au-delà de ces 7 points :
## c'est un prototype de jeu, pas un moteur de validation générique.
##
## =============================================================================
## SEUILS — à ajuster ICI si les règles du jeu changent, pas dans le code.
## =============================================================================

# --- 1. Zones interdites ------------------------------------------------
const CHATEAU_X_MIN := 51.0
const CHATEAU_X_MAX := 129.0
const CHATEAU_Z_MIN := -39.0
const CHATEAU_Z_MAX := 39.0
const COULOIR_A := Vector3(0.0, 0.0, 0.0)     # début du couloir (le spawn)
const COULOIR_B := Vector3(60.0, 0.0, -10.0)  # fin du couloir (la porte du château)
const COULOIR_MARGE := 4.0                    # m — distance minimale tolérée au segment

# --- Découverte des décors (invariants 1 et 2) ---------------------------
const SCENES_HORS_DECOR := ["res://scenes/terrain.tscn", "res://scenes/player.tscn"]
# Les nœuds du groupe "decor_volant" flottent exprès (îles) : non contrôlés ici.
const SCENES_EXEMPTES_ZONES := ["res://scenes/chateau.tscn"]  # le château définit sa propre zone

# --- 2. Assise sur le terrain --------------------------------------------
const FLOTTEMENT_MAX := 0.15     # m — au-delà, l'objet "flotte" au-dessus du terrain
const ENFONCEMENT_MAX := 3.0     # m — au-delà, l'objet est anormalement enterré
const APPUI_TOLERANCE := 0.01    # m — coins considérés à la même hauteur que le plus bas
const NB_FAUTIFS_AFFICHES := 15  # nombre maximal d'objets fautifs listés
const GRILLE_TERRAIN_PAS := 5.0  # m — taille de cellule de l'index spatial (perf, pas une règle de jeu)

# --- 3. Synchronisation MultiMesh / collisions ---------------------------
const SYNC_TOLERANCE := 0.01     # m — écart de position toléré entre instance visuelle et collision

# --- 4. Pentes du terrain -------------------------------------------------
const PENTE_MAX_DEG := 45.0      # ° — floor_max_angle par défaut d'un CharacterBody3D
const PENTE_ALERTE_DEG := 5.0    # ° — en dessous du seuil, mais à signaler comme marge faible

# --- 5. Orientation de la caméra au démarrage -----------------------------
const CAMERA_ANGLE_MAX_DEG := 90.0  # ° — au-delà, la caméra ne regarde clairement plus "dans le même sens"

# --- 6. Fermeture de la carte ----------------------------------------------
const SAUT_FORCE := 7.5          # vitesse verticale initiale du saut (scripts/player.gd)
const SAUT_GRAVITE := 18.0       # gravité (scripts/player.gd)
const MUR_MARGE_HAUTEUR := 0.5   # m — marge ajoutée à la hauteur de saut max pour juger un mur "assez haut"
const MUR_NB_DIRECTIONS := 720   # nombre de directions testées depuis le centre (tous les 0,5°)

# --- 7. Intégrité du terrain -------------------------------------------------
const AIRE_TRIANGLE_MIN := 1e-6  # m² — en dessous, un triangle est considéré dégénéré
const ECART_AABB_MAX := 0.01     # m — écart toléré entre l'AABB visuelle et l'AABB de collision
const ECART_COLLISION_MAX := 0.01  # m — écart toléré entre un sommet de collision et le sol visible
const TerrainLib := preload("res://outils/terrain_lib.gd")

# --- Divers ------------------------------------------------------------------
const CHEMIN_SCENE_PRINCIPALE := "res://scenes/main.tscn"


# =============================================================================
# ÉTAT GLOBAL DU RAPPORT
# =============================================================================
var _echecs := 0
var _avertissements := 0
var _ignores := 0


func _initialize() -> void:
	print("=".repeat(78))
	print("Controle des invariants du monde — mon-jeu")
	print("=".repeat(78))

	if not ResourceLoader.exists(CHEMIN_SCENE_PRINCIPALE):
		_ignorer("Chargement de la scène principale", "%s introuvable" % CHEMIN_SCENE_PRINCIPALE)
		_conclure()
		return

	var scene_res: PackedScene = load(CHEMIN_SCENE_PRINCIPALE)
	if scene_res == null:
		_ignorer("Chargement de la scène principale", "échec du chargement de %s" % CHEMIN_SCENE_PRINCIPALE)
		_conclure()
		return

	var main: Node = scene_res.instantiate()
	root.add_child(main)

	# On laisse tourner quelques frames de physique : nécessaire pour que
	# SpringArm3D positionne réellement la caméra (invariant 5) et pour que
	# les corps aient le temps de se stabiliser (is_on_floor, etc.).
	await physics_frame
	await physics_frame
	await physics_frame

	var decors := _collecter_decors(main)
	verifier_zones_interdites(decors)
	verifier_assise_sol(decors)
	verifier_sync_multimesh(main)
	verifier_pentes_terrain()
	verifier_camera_depart(main)
	verifier_fermeture_carte(main)
	verifier_integrite_terrain()

	_conclure()


func _conclure() -> void:
	print("")
	print("=".repeat(78))
	print(
		"RESUME : %d echec(s), %d avertissement(s), %d controle(s) ignore(s)"
		% [_echecs, _avertissements, _ignores]
	)
	print("=".repeat(78))
	quit(1 if _echecs > 0 else 0)


# =============================================================================
# RAPPORT — une ligne lisible par contrôle, toujours avec un chiffre
# =============================================================================

func _rapporter(ok: bool, libelle: String, mesure: String, seuil: String) -> void:
	var verdict := "OK" if ok else "ECHEC"
	print("[%s] %s" % [verdict, libelle])
	print("       mesuré : %s   |   seuil : %s" % [mesure, seuil])
	if not ok:
		_echecs += 1


func _avertir(libelle: String, detail: String) -> void:
	print("[ATTENTION] %s — %s" % [libelle, detail])
	_avertissements += 1


func _ignorer(libelle: String, raison: String) -> void:
	print("[IGNORE] %s — %s" % [libelle, raison])
	_ignores += 1


# =============================================================================
# OUTILS GÉOMÉTRIQUES PARTAGÉS
# =============================================================================

## Vrai si les 3 composantes du vecteur sont des nombres finis (pas de NaN/Inf).
func _fini(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _max_tableau(valeurs: Array) -> float:
	var m: float = valeurs[0]
	for v in valeurs:
		if v > m:
			m = v
	return m


func _min_tableau(valeurs: Array) -> float:
	var m: float = valeurs[0]
	for v in valeurs:
		if v < m:
			m = v
	return m


## Transforme l'AABB locale d'un maillage par une transformation donnée et
## renvoie l'enveloppe (AABB) résultante dans l'espace de cette transformation
## (typiquement le monde). Contrairement à une simple multiplication de
## l'échelle par la taille, on transforme les 8 coins : ça reste correct même
## si le maillage est tourné ou que son AABB n'est pas centrée sur l'origine
## (cas des modèles KayKit, dont l'AABB descend sous l'origine — piège connu
## du projet : on n'a pas besoin de corriger ça à la main, la transformation
## des coins s'en charge toute seule).
func _enveloppe_mondiale(aabb_locale: AABB, transfo: Transform3D) -> Dictionary:
	var xmin := INF
	var xmax := -INF
	var ymin := INF
	var ymax := -INF
	var zmin := INF
	var zmax := -INF
	for i in range(8):
		var coin := aabb_locale.position + Vector3(
			aabb_locale.size.x * float(i & 1),
			aabb_locale.size.y * float((i >> 1) & 1),
			aabb_locale.size.z * float((i >> 2) & 1)
		)
		var p := transfo * coin
		xmin = min(xmin, p.x)
		xmax = max(xmax, p.x)
		ymin = min(ymin, p.y)
		ymax = max(ymax, p.y)
		zmin = min(zmin, p.z)
		zmax = max(zmax, p.z)
	return {
		"xmin": xmin, "xmax": xmax,
		"ymin": ymin, "ymax": ymax,
		"zmin": zmin, "zmax": zmax,
		"centre": Vector3((xmin + xmax) * 0.5, (ymin + ymax) * 0.5, (zmin + zmax) * 0.5),
		"rayon": max((xmax - xmin) * 0.5, (zmax - zmin) * 0.5),
	}


## Rassemble récursivement tous les MeshInstance3D sous un nœud (les modèles
## KayKit instanciés sous "Mesh" peuvent contenir plusieurs sous-maillages).
func _collecter_mesh_instances(n: Node, resultat: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		resultat.append(n)
	for enfant in n.get_children():
		_collecter_mesh_instances(enfant, resultat)


## Découvre tous les objets de décor de la scène principale. Un "objet" est une
## instance de MultiMesh, ou un StaticBody3D / modèle importé / MeshInstance3D
## avec tous ses maillages. Chaque objet : {nom, exempt_zones, pieces},
## une pièce étant un couple {aabb (locale), transfo (monde)}.
func _collecter_decors(main: Node) -> Array:
	var objets: Array = []
	for groupe in main.get_children():
		if groupe.scene_file_path in SCENES_HORS_DECOR or groupe.is_in_group("decor_volant"):
			continue
		var avant := objets.size()
		# Les PNJ ne sont pas du décor : ils peuvent se tenir dans le château.
		var exempt: bool = groupe.scene_file_path in SCENES_EXEMPTES_ZONES or groupe.name == "Pnjs"
		_collecter_objets(groupe, str(groupe.name), exempt, objets)
		if objets.size() > avant:
			print("Décor découvert : %s (%d objets)" % [groupe.name, objets.size() - avant])
	return objets


func _collecter_objets(n: Node, groupe: String, exempt_zones: bool, objets: Array) -> void:
	var nom := groupe if str(n.name) == groupe else "%s/%s" % [groupe, n.name]
	if n is MultiMeshInstance3D:
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null:
			return
		var gt_racine := (n as Node3D).global_transform
		var buffer := mm.buffer
		for i in range(mm.instance_count):
			var piece := {"aabb": mm.mesh.get_aabb(), "transfo": gt_racine * _transform_depuis_buffer(buffer, i, mm.instance_count)}
			objets.append({"nom": "%s[%d]" % [nom, i], "exempt_zones": exempt_zones, "pieces": [piece]})
		return
	var chemin := n.scene_file_path
	if n is StaticBody3D or n is MeshInstance3D or chemin.ends_with(".gltf") or chemin.ends_with(".glb"):
		var meshes: Array = []
		_collecter_mesh_instances(n, meshes)
		var pieces: Array = []
		for m in meshes:
			var mi := m as MeshInstance3D
			pieces.append({"aabb": mi.mesh.get_aabb(), "transfo": mi.global_transform})
		# Un corps sans maillage (collisions seules de ForestFar) n'est pas un décor.
		if not pieces.is_empty():
			objets.append({"nom": nom, "exempt_zones": exempt_zones, "pieces": pieces})
		return
	for enfant in n.get_children():
		_collecter_objets(enfant, groupe, exempt_zones, objets)


## Empreinte mondiale (AABB + centre + rayon horizontal) d'un objet, union des
## AABB de toutes ses pièces.
func _empreinte_objet(objet: Dictionary) -> Dictionary:
	var xmin := INF
	var xmax := -INF
	var ymin := INF
	var ymax := -INF
	var zmin := INF
	var zmax := -INF
	for piece in objet.pieces:
		var env := _enveloppe_mondiale(piece.aabb, piece.transfo)
		xmin = min(xmin, env.xmin)
		xmax = max(xmax, env.xmax)
		ymin = min(ymin, env.ymin)
		ymax = max(ymax, env.ymax)
		zmin = min(zmin, env.zmin)
		zmax = max(zmax, env.zmax)
	return {
		"xmin": xmin, "xmax": xmax,
		"ymin": ymin, "ymax": ymax,
		"zmin": zmin, "zmax": zmax,
		"centre": Vector3((xmin + xmax) * 0.5, (ymin + ymax) * 0.5, (zmin + zmax) * 0.5),
		"rayon": max((xmax - xmin) * 0.5, (zmax - zmin) * 0.5),
	}


## Reconstruit la Transform3D d'une instance de MultiMesh à partir de son
## buffer brut. EN --HEADLESS, MultiMesh.get_instance_transform() renvoie
## toujours (0,0,0) (les transforms vivent côté serveur de rendu) : il faut
## lire le `buffer` directement. Disposition réelle (vérifiée empiriquement
## sur ce projet) : 12 flottants par instance, en 3 lignes de 4 — chaque
## ligne est une ligne de la matrice 3x4 [basis | origine], donc l'origine
## est aux index 3, 7 et 11 de chaque bloc de 12, PAS une simple suite de
## 9 flottants de base + 3 d'origine comme dans un Transform3D écrit en
## texte dans un .tscn.
func _transform_depuis_buffer(buffer: PackedFloat32Array, instance_index: int, nb_instances: int) -> Transform3D:
	# 12 flottants de transformation, suivis de 4 ou 8 de plus si le MultiMesh
	# porte des couleurs ou des données personnalisées.
	var o := instance_index * (buffer.size() / nb_instances)
	var basis := Basis(
		Vector3(buffer[o + 0], buffer[o + 4], buffer[o + 8]),
		Vector3(buffer[o + 1], buffer[o + 5], buffer[o + 9]),
		Vector3(buffer[o + 2], buffer[o + 6], buffer[o + 10])
	)
	var origine := Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11])
	return Transform3D(basis, origine)


## Distance d'un point 2D (XZ) au segment [a,b] (XZ).
func _distance_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := 0.0
	if ab.length_squared() > 1e-9:
		t = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var proj := a + ab * t
	return p.distance_to(proj)


## Marge (peut être négative = empiétement) entre un cercle (centre, rayon)
## et un rectangle [xmin,xmax] x [zmin,zmax] dans le plan horizontal.
func _marge_rectangle(centre: Vector3, rayon: float, xmin: float, xmax: float, zmin: float, zmax: float) -> float:
	var px := clampf(centre.x, xmin, xmax)
	var pz := clampf(centre.z, zmin, zmax)
	var distance := Vector2(centre.x - px, centre.z - pz).length()
	return distance - rayon


## Marge (peut être négative = empiétement) entre un cercle (centre, rayon)
## et le segment du couloir.
func _marge_couloir(centre: Vector3, rayon: float) -> float:
	var p2 := Vector2(centre.x, centre.z)
	var a2 := Vector2(COULOIR_A.x, COULOIR_A.z)
	var b2 := Vector2(COULOIR_B.x, COULOIR_B.z)
	return _distance_segment_2d(p2, a2, b2) - rayon


# =============================================================================
# 1. ZONES INTERDITES (château + couloir), sur l'emprise réelle
# =============================================================================
func verifier_zones_interdites(decors: Array) -> void:
	print("")
	print("--- 1. Zones interdites (château + couloir d'accès) ---")

	var marge_chateau_min := INF
	var objet_chateau_pire := ""
	var marge_couloir_min := INF
	var objet_couloir_pire := ""
	var nb_objets := 0

	for objet in decors:
		if objet.exempt_zones:
			continue
		var empreinte := _empreinte_objet(objet)
		nb_objets += 1
		var mc := _marge_rectangle(empreinte.centre, empreinte.rayon, CHATEAU_X_MIN, CHATEAU_X_MAX, CHATEAU_Z_MIN, CHATEAU_Z_MAX)
		if mc < marge_chateau_min:
			marge_chateau_min = mc
			objet_chateau_pire = objet.nom
		var mco := _marge_couloir(empreinte.centre, empreinte.rayon)
		if mco < marge_couloir_min:
			marge_couloir_min = mco
			objet_couloir_pire = objet.nom

	if nb_objets == 0:
		_ignorer("Zones interdites", "aucun objet de décor trouvé à contrôler")
		return

	_rapporter(
		marge_chateau_min >= 0.0,
		"Marge minimale au château (%d objets testés, emprise réelle)" % nb_objets,
		"%.2f m (objet le plus proche : %s)" % [marge_chateau_min, objet_chateau_pire],
		">= 0 m (zone x∈[%.0f,%.0f] z∈[%.0f,%.0f])" % [CHATEAU_X_MIN, CHATEAU_X_MAX, CHATEAU_Z_MIN, CHATEAU_Z_MAX]
	)
	_rapporter(
		marge_couloir_min >= 0.0,
		"Marge minimale au couloir d'accès (bande de %.0f m autour du segment)" % COULOIR_MARGE,
		"%.2f m (objet le plus proche : %s)" % [marge_couloir_min, objet_couloir_pire],
		">= 0 m"
	)


# =============================================================================
# 2. ASSISE SUR LE TERRAIN (ni flottement, ni enfoncement anormal)
# =============================================================================

## Construit un index spatial (grille) des triangles du terrain, pour ne pas
## tester les 80 000 triangles à chaque interrogation de hauteur.
func _construire_index_terrain() -> Dictionary:
	if not ResourceLoader.exists("res://scenes/terrain_mesh.res"):
		return {}
	var mesh: ArrayMesh = load("res://scenes/terrain_mesh.res")
	if mesh == null or mesh.get_surface_count() == 0:
		return {}
	var tableaux := mesh.surface_get_arrays(0)
	var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
	var grille := {}
	var nb_tri := indices.size() / 3
	for t in range(nb_tri):
		var a: Vector3 = sommets[indices[t * 3]]
		var b: Vector3 = sommets[indices[t * 3 + 1]]
		var c: Vector3 = sommets[indices[t * 3 + 2]]
		var cxmin := floori(min(a.x, min(b.x, c.x)) / GRILLE_TERRAIN_PAS)
		var cxmax := floori(max(a.x, max(b.x, c.x)) / GRILLE_TERRAIN_PAS)
		var czmin := floori(min(a.z, min(b.z, c.z)) / GRILLE_TERRAIN_PAS)
		var czmax := floori(max(a.z, max(b.z, c.z)) / GRILLE_TERRAIN_PAS)
		for cx in range(cxmin, cxmax + 1):
			for cz in range(czmin, czmax + 1):
				var cle := "%d_%d" % [cx, cz]
				if not grille.has(cle):
					grille[cle] = []
				grille[cle].append(t)
	return {"sommets": sommets, "indices": indices, "grille": grille}


## Hauteur du terrain en (x,z), ou null si le point tombe hors du maillage.
func _hauteur_terrain(terrain_idx: Dictionary, x: float, z: float):
	if terrain_idx.is_empty():
		return null
	var cle := "%d_%d" % [floori(x / GRILLE_TERRAIN_PAS), floori(z / GRILLE_TERRAIN_PAS)]
	if not terrain_idx["grille"].has(cle):
		return null
	var sommets: PackedVector3Array = terrain_idx["sommets"]
	var indices: PackedInt32Array = terrain_idx["indices"]
	for t in terrain_idx["grille"][cle]:
		var a: Vector3 = sommets[indices[t * 3]]
		var b: Vector3 = sommets[indices[t * 3 + 1]]
		var c: Vector3 = sommets[indices[t * 3 + 2]]
		var denom := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(denom) < 1e-9:
			continue
		var w1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / denom
		var w2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / denom
		var w3 := 1.0 - w1 - w2
		var marge := -1e-4  # tolérance numérique sur les bords de triangle
		if w1 >= marge and w2 >= marge and w3 >= marge:
			return w1 * a.y + w2 * b.y + w3 * c.y
	return null


## Hauteur au-dessus du sol du point d'appui d'un objet : le coin le plus bas
## de sa base, comparé au terrain SOUS CE COIN. Un objet incliné sur une pente
## n'a qu'un coin le plus bas : c'est lui qui doit toucher le sol (le comparer
## au point le plus haut du terrain laisserait passer un rocher en l'air). Un
## objet droit a plusieurs coins au même niveau : on mesure alors le centre de
## sa base (le tronc d'un arbre), pas les coins, qui sont au bout du feuillage.
## Renvoie null si l'objet est hors du terrain.
func _mesurer_appui(terrain_idx: Dictionary, objet: Dictionary, ymin: float):
	var points: Array = []
	var somme := Vector3.ZERO
	for piece in objet.pieces:
		var aabb: AABB = piece.aabb
		for i in range(8):
			var coin: Vector3 = piece.transfo * aabb.get_endpoint(i)
			if coin.y <= ymin + APPUI_TOLERANCE:
				points.append(coin)
				somme += coin
	if points.size() > 1:
		points = [somme / points.size()]
	var appui = null
	for p in points:
		var h = _hauteur_terrain(terrain_idx, p.x, p.z)
		if h != null and (appui == null or p.y - h < appui):
			appui = p.y - h
	return appui


## Enfoncement : base de l'objet comparée au point le plus bas du terrain sous
## son emprise (4 coins + centre). Renvoie null si l'objet est hors du terrain.
func _mesurer_enfoncement(terrain_idx: Dictionary, empreinte: Dictionary):
	var hauteurs: Array = []
	var points := [
		Vector2(empreinte.xmin, empreinte.zmin), Vector2(empreinte.xmax, empreinte.zmin),
		Vector2(empreinte.xmin, empreinte.zmax), Vector2(empreinte.xmax, empreinte.zmax),
		Vector2((empreinte.xmin + empreinte.xmax) * 0.5, (empreinte.zmin + empreinte.zmax) * 0.5),
	]
	for p in points:
		var h = _hauteur_terrain(terrain_idx, p.x, p.y)
		if h != null:
			hauteurs.append(h)
	if hauteurs.is_empty():
		return null
	return empreinte.ymin - _min_tableau(hauteurs)


func verifier_assise_sol(decors: Array) -> void:
	print("")
	print("--- 2. Assise sur le terrain (flottement / enfoncement) ---")

	var terrain_idx := _construire_index_terrain()
	if terrain_idx.is_empty():
		_ignorer("Assise sur le terrain", "res://scenes/terrain_mesh.res introuvable ou vide")
		return

	var pire_flottement := -INF
	var objet_flottement := ""
	var pire_enfoncement := INF
	var objet_enfoncement := ""
	var flottants: Array = []  # [hauteur, nom]
	var hors_terrain := 0

	for objet in decors:
		var empreinte := _empreinte_objet(objet)
		var appui = _mesurer_appui(terrain_idx, objet, empreinte.ymin)
		var enfoncement = _mesurer_enfoncement(terrain_idx, empreinte)
		if appui == null or enfoncement == null:
			hors_terrain += 1
			continue
		if appui > pire_flottement:
			pire_flottement = appui
			objet_flottement = objet.nom
		if appui > FLOTTEMENT_MAX:
			flottants.append([appui, objet.nom])
		if enfoncement < pire_enfoncement:
			pire_enfoncement = enfoncement
			objet_enfoncement = objet.nom

	if decors.is_empty():
		_ignorer("Assise sur le terrain", "aucun objet de décor trouvé à contrôler")
		return
	if hors_terrain > 0:
		_avertir("Assise sur le terrain", "%d objet(s) hors de l'emprise du maillage de terrain (non mesurés)" % hors_terrain)

	_rapporter(
		flottants.is_empty(),
		"Flottement au-dessus du sol (%d objets testés au point d'appui)" % decors.size(),
		"%d objet(s) en l'air, pire cas %.3f m (%s)" % [flottants.size(), pire_flottement, objet_flottement],
		"<= %.2f m" % FLOTTEMENT_MAX
	)
	flottants.sort_custom(func(a, b): return a[0] > b[0])
	for f in flottants.slice(0, NB_FAUTIFS_AFFICHES):
		print("         -> %s flotte de %.2f m" % [f[1], f[0]])
	if flottants.size() > NB_FAUTIFS_AFFICHES:
		print("         -> ... et %d autre(s)" % (flottants.size() - NB_FAUTIFS_AFFICHES))
	_rapporter(
		pire_enfoncement >= -ENFONCEMENT_MAX,
		"Enfoncement dans le sol",
		"pire cas %.3f m (%s)" % [pire_enfoncement, objet_enfoncement],
		">= -%.2f m" % ENFONCEMENT_MAX
	)


# =============================================================================
# 3. SYNCHRONISATION MultiMesh (visuel) <-> StaticBody3D (collision)
# =============================================================================
func verifier_sync_multimesh(main: Node) -> void:
	print("")
	print("--- 3. Synchronisation MultiMesh <-> collisions (forest_far.tscn) ---")

	var forest_far := main.get_node_or_null("ForestFar")
	if forest_far == null:
		_ignorer("Synchronisation MultiMesh/collisions", "nœud ForestFar introuvable")
		return

	var mm_nodes: Array = []
	var corps: Array = []
	for enfant in forest_far.get_children():
		if enfant is MultiMeshInstance3D:
			mm_nodes.append(enfant)
		elif enfant is StaticBody3D:
			corps.append(enfant)

	if mm_nodes.is_empty() or corps.is_empty():
		_ignorer("Synchronisation MultiMesh/collisions", "MultiMeshInstance3D ou StaticBody3D absents sous ForestFar")
		return

	var total_instances := 0
	for mm_node in mm_nodes:
		var mm: MultiMesh = (mm_node as MultiMeshInstance3D).multimesh
		if mm != null:
			total_instances += mm.instance_count

	if total_instances != corps.size():
		_avertir(
			"Synchronisation MultiMesh/collisions",
			"nombre d'instances visuelles (%d) différent du nombre de StaticBody3D (%d) — la correspondance par ordre de fichier n'est plus fiable" % [total_instances, corps.size()]
		)

	var ecart_max := 0.0
	var pire_paire := "toutes les paires identiques"
	var k := 0
	var n_pairs := mini(total_instances, corps.size())
	for mm_node in mm_nodes:
		var mm: MultiMesh = (mm_node as MultiMeshInstance3D).multimesh
		if mm == null:
			continue
		var gt_racine := (mm_node as Node3D).global_transform
		for i in range(mm.instance_count):
			if k >= n_pairs:
				break
			var pos_visuel := (gt_racine * _transform_depuis_buffer(mm.buffer, i, mm.instance_count)).origin
			var pos_collision: Vector3 = (corps[k] as Node3D).global_transform.origin
			var ecart := pos_visuel.distance_to(pos_collision)
			if ecart > ecart_max:
				ecart_max = ecart
				pire_paire = "%s[%d] (visuel) <-> %s (collision)" % [mm_node.name, i, (corps[k] as Node).name]
			k += 1

	_rapporter(
		ecart_max <= SYNC_TOLERANCE,
		"Position visuel/collision identique, appariés par ordre (%d paires comparées)" % n_pairs,
		"écart maximal %.4f m (%s)" % [ecart_max, pire_paire],
		"<= %.2f m" % SYNC_TOLERANCE
	)


# =============================================================================
# 4. PENTES DU TERRAIN FRANCHISSABLES (<= 45°)
# =============================================================================
func verifier_pentes_terrain() -> void:
	print("")
	print("--- 4. Pentes du terrain (franchissables par le joueur) ---")

	if not ResourceLoader.exists("res://scenes/terrain_mesh.res"):
		_ignorer("Pentes du terrain", "res://scenes/terrain_mesh.res introuvable")
		return
	var mesh: ArrayMesh = load("res://scenes/terrain_mesh.res")
	if mesh == null or mesh.get_surface_count() == 0:
		_ignorer("Pentes du terrain", "maillage de terrain vide")
		return

	var tableaux := mesh.surface_get_arrays(0)
	var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
	var nb_tri := indices.size() / 3

	var pente_max := 0.0
	var triangle_pire := -1
	var nb_au_dessus := 0
	var nb_en_alerte := 0  # sous le seuil, mais à moins de PENTE_ALERTE_DEG de celui-ci

	for t in range(nb_tri):
		var a: Vector3 = sommets[indices[t * 3]]
		var b: Vector3 = sommets[indices[t * 3 + 1]]
		var c: Vector3 = sommets[indices[t * 3 + 2]]
		var normale := (b - a).cross(c - a)
		if normale.length_squared() < 1e-12:
			continue  # triangle dégénéré, traité dans l'invariant 7
		normale = normale.normalized()
		var angle := rad_to_deg(normale.angle_to(Vector3.UP))
		if angle > 90.0:
			angle = 180.0 - angle  # normale retournée vers le bas : on garde l'angle par rapport à la verticale
		if angle > pente_max:
			pente_max = angle
			triangle_pire = t
		if angle > PENTE_MAX_DEG:
			nb_au_dessus += 1
		elif angle > PENTE_MAX_DEG - PENTE_ALERTE_DEG:
			nb_en_alerte += 1

	_rapporter(
		nb_au_dessus == 0,
		"Pente maximale du terrain (%d triangles contrôlés)" % nb_tri,
		"%.2f° (triangle #%d), %d triangle(s) au-dessus du seuil" % [pente_max, triangle_pire, nb_au_dessus],
		"<= %.0f°" % PENTE_MAX_DEG
	)
	if nb_en_alerte > 0:
		_avertir(
			"Pentes du terrain",
			"%d triangle(s) entre %.0f° et %.0f° : marge faible avant le seuil de %.0f°, à surveiller" % [nb_en_alerte, PENTE_MAX_DEG - PENTE_ALERTE_DEG, PENTE_MAX_DEG, PENTE_MAX_DEG]
		)


# =============================================================================
# 5. ORIENTATION DE DÉPART DE LA CAMÉRA
# =============================================================================
func verifier_camera_depart(main: Node) -> void:
	print("")
	print("--- 5. Orientation de départ de la caméra ---")

	var player := main.get_node_or_null("Player")
	if player == null:
		_ignorer("Orientation de départ de la caméra", "nœud Player introuvable")
		return
	var knight := player.get_node_or_null("Knight")
	var camera := player.get_node_or_null("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	if knight == null or camera == null:
		_ignorer("Orientation de départ de la caméra", "Knight ou Camera3D introuvable sous Player")
		return

	# Convention de ce projet (voir scripts/player.gd) : le modèle KayKit
	# regarde vers son +Z local — basis.z EST la direction de regard, pas
	# -basis.z comme pour une Camera3D (vérifié : après avoir orienté
	# rotation.y = atan2(dir.x, dir.z) pour suivre une direction de
	# déplacement dir, basis.z == dir).
	var regard_chevalier: Vector3 = (knight as Node3D).global_transform.basis.z.normalized()
	# Une Camera3D regarde toujours vers son -Z local (convention Godot).
	var regard_camera: Vector3 = -(camera as Node3D).global_transform.basis.z.normalized()

	var angle_deg := rad_to_deg(regard_chevalier.angle_to(regard_camera))
	_rapporter(
		angle_deg <= CAMERA_ANGLE_MAX_DEG,
		"Angle entre le regard du chevalier et celui de la caméra",
		"%.1f°" % angle_deg,
		"<= %.0f° (0° = regardent exactement pareil)" % CAMERA_ANGLE_MAX_DEG
	)

	var vecteur_camera_vers_joueur: Vector3 = (player as Node3D).global_transform.origin - (camera as Node3D).global_transform.origin
	var projection := vecteur_camera_vers_joueur.dot(regard_chevalier)
	_rapporter(
		projection > 0.0,
		"Caméra positionnée derrière le chevalier (signe de la projection)",
		"%.3f (positif = caméra derrière, négatif = caméra devant)" % projection,
		"> 0"
	)


# =============================================================================
# 6. FERMETURE DE LA CARTE (murs invisibles)
# =============================================================================

## Cherche récursivement un nœud par son nom exact (tolérance au déplacement
## du nœud dans l'arbre, tant que son nom ne change pas).
func _chercher_par_nom(n: Node, nom: String) -> Node:
	if n.name == nom:
		return n
	for enfant in n.get_children():
		var trouve := _chercher_par_nom(enfant, nom)
		if trouve != null:
			return trouve
	return null


## Teste si le rayon 2D (origine, direction, direction normalisée) touche la
## boîte (xmin/xmax/zmin/zmax) pour un paramètre t >= 0 (méthode des "slabs").
## Utilisé pour vérifier qu'aucune direction ne permet de "sortir à l'infini"
## sans toucher un mur — ça marche même si les murs ne touchent pas tous
## exactement le même rectangle englobant (murs perpendiculaires qui se
## chevauchent aux coins, par exemple), contrairement à un simple test sur
## le rectangle englobant global.
func _rayon_touche_boite_2d(origine: Vector2, direction: Vector2, boite: Dictionary) -> bool:
	var tmin := 0.0
	var tmax := INF
	for axe in range(2):
		var o: float = origine.x if axe == 0 else origine.y
		var d: float = direction.x if axe == 0 else direction.y
		var lo: float = boite.xmin if axe == 0 else boite.zmin
		var hi: float = boite.xmax if axe == 0 else boite.zmax
		if absf(d) < 1e-9:
			if o < lo or o > hi:
				return false
		else:
			var t1 := (lo - o) / d
			var t2 := (hi - o) / d
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = max(tmin, t1)
			tmax = min(tmax, t2)
			if tmin > tmax:
				return false
	return true


func verifier_fermeture_carte(main: Node) -> void:
	print("")
	print("--- 6. Fermeture de la carte (murs invisibles) ---")

	var murs := _chercher_par_nom(main, "MursInvisibles")
	if murs == null:
		_ignorer("Fermeture de la carte", "aucun nœud nommé MursInvisibles trouvé")
		return

	var boites: Array = []
	for enfant in murs.get_children():
		if enfant is CollisionShape3D and (enfant as CollisionShape3D).shape is BoxShape3D:
			var taille: Vector3 = ((enfant as CollisionShape3D).shape as BoxShape3D).size
			var aabb_locale := AABB(-taille * 0.5, taille)
			boites.append(_enveloppe_mondiale(aabb_locale, (enfant as CollisionShape3D).global_transform))

	if boites.is_empty():
		_ignorer("Fermeture de la carte", "aucune CollisionShape3D de type BoxShape3D sous MursInvisibles")
		return

	var x_min := INF
	var x_max := -INF
	var z_min := INF
	var z_max := -INF
	var hauteur_min := INF
	for b in boites:
		x_min = min(x_min, b.xmin)
		x_max = max(x_max, b.xmax)
		z_min = min(z_min, b.zmin)
		z_max = max(z_max, b.zmax)
		hauteur_min = min(hauteur_min, b.ymax - b.ymin)

	# Depuis le centre de la zone murée, on tire un rayon dans 720 directions
	# (tous les 0,5°). Si une seule direction ne touche aucun mur, un joueur
	# peut s'échapper par là : c'est un trou (coin ouvert, mur trop court...).
	var centre := Vector2((x_min + x_max) * 0.5, (z_min + z_max) * 0.5)
	var nb_directions := MUR_NB_DIRECTIONS
	var trous := 0
	var premier_trou_deg := -1.0
	for i in range(nb_directions):
		var angle := TAU * float(i) / float(nb_directions)
		var direction := Vector2(cos(angle), sin(angle))
		var touche := false
		for b in boites:
			if _rayon_touche_boite_2d(centre, direction, b):
				touche = true
				break
		if not touche:
			trous += 1
			if premier_trou_deg < 0.0:
				premier_trou_deg = rad_to_deg(angle)

	var detail_trou := "" if trous == 0 else " (ex. direction %.1f° depuis le centre)" % premier_trou_deg
	_rapporter(
		trous == 0,
		"Fermeture du périmètre (%d directions testées depuis le centre %.0fx%.0f m)" % [nb_directions, x_max - x_min, z_max - z_min],
		"%d direction(s) sans mur%s" % [trous, detail_trou],
		"0"
	)

	var saut_hauteur_max := (SAUT_FORCE * SAUT_FORCE) / (2.0 * SAUT_GRAVITE)
	var seuil_hauteur := saut_hauteur_max + MUR_MARGE_HAUTEUR
	_rapporter(
		hauteur_min >= seuil_hauteur,
		"Hauteur du mur le plus bas (saut max calculé : %.2f m avec force %.1f et gravité %.1f)" % [saut_hauteur_max, SAUT_FORCE, SAUT_GRAVITE],
		"%.2f m" % hauteur_min,
		">= %.2f m" % seuil_hauteur
	)


# =============================================================================
# 7. INTÉGRITÉ DU MAILLAGE DU TERRAIN
# =============================================================================
func verifier_integrite_terrain() -> void:
	print("")
	print("--- 7. Intégrité du terrain (maillage visuel + collision) ---")

	if not ResourceLoader.exists("res://scenes/terrain_mesh.res"):
		_ignorer("Intégrité du terrain", "res://scenes/terrain_mesh.res introuvable")
		return
	var mesh: ArrayMesh = load("res://scenes/terrain_mesh.res")
	if mesh == null or mesh.get_surface_count() == 0:
		_ignorer("Intégrité du terrain", "maillage de terrain vide")
		return

	var tableaux := mesh.surface_get_arrays(0)
	var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
	var nb_tri := indices.size() / 3

	var invalides := 0
	var degeneres := 0
	var aire_min := INF
	for t in range(nb_tri):
		var a: Vector3 = sommets[indices[t * 3]]
		var b: Vector3 = sommets[indices[t * 3 + 1]]
		var c: Vector3 = sommets[indices[t * 3 + 2]]
		if not (_fini(a) and _fini(b) and _fini(c)):
			invalides += 1
			continue
		var aire := (b - a).cross(c - a).length() * 0.5
		if aire < aire_min:
			aire_min = aire
		if aire < AIRE_TRIANGLE_MIN:
			degeneres += 1

	_rapporter(
		invalides == 0,
		"Coordonnées valides (pas de NaN/Inf) sur %d triangles" % nb_tri,
		"%d invalide(s)" % invalides,
		"0"
	)
	_rapporter(
		degeneres == 0,
		"Triangles dégénérés (aire quasi nulle)",
		"%d dégénéré(s) — aire minimale observée : %.6f m²" % [degeneres, aire_min if aire_min != INF else 0.0],
		"0 (seuil : aire < %.8f m²)" % AIRE_TRIANGLE_MIN
	)

	if not ResourceLoader.exists("res://scenes/terrain_collision.res"):
		_ignorer("Intégrité du terrain — collision", "res://scenes/terrain_collision.res introuvable")
		return
	var shape = load("res://scenes/terrain_collision.res")
	if not (shape is ConcavePolygonShape3D):
		_ignorer("Intégrité du terrain — collision", "terrain_collision.res n'est pas un ConcavePolygonShape3D")
		return

	var faces: PackedVector3Array = (shape as ConcavePolygonShape3D).get_faces()
	var nb_tri_collision := faces.size() / 3
	_rapporter(
		nb_tri_collision == nb_tri,
		"Même nombre de triangles entre maillage visuel et collision",
		"%d (visuel) vs %d (collision)" % [nb_tri, nb_tri_collision],
		"égaux"
	)

	var aabb_visuel := mesh.get_aabb()
	var cxmin := INF
	var cxmax := -INF
	var cymin := INF
	var cymax := -INF
	var czmin := INF
	var czmax := -INF
	for p in faces:
		cxmin = min(cxmin, p.x)
		cxmax = max(cxmax, p.x)
		cymin = min(cymin, p.y)
		cymax = max(cymax, p.y)
		czmin = min(czmin, p.z)
		czmax = max(czmax, p.z)
	var ecart := _max_tableau([
		absf(cxmin - aabb_visuel.position.x), absf(cxmax - (aabb_visuel.position.x + aabb_visuel.size.x)),
		absf(cymin - aabb_visuel.position.y), absf(cymax - (aabb_visuel.position.y + aabb_visuel.size.y)),
		absf(czmin - aabb_visuel.position.z), absf(czmax - (aabb_visuel.position.z + aabb_visuel.size.z)),
	])
	_rapporter(
		ecart <= ECART_AABB_MAX,
		"Même emprise (AABB) entre maillage visuel et collision",
		"écart maximal %.4f m" % ecart,
		"<= %.2f m" % ECART_AABB_MAX
	)
	# L'emprise ne voit pas un creux local : on compare aussi les hauteurs.
	var decalage := TerrainLib.ecart_collision_maillage(shape, mesh)
	_rapporter(
		decalage <= ECART_COLLISION_MAX,
		"Collision au même endroit que le sol visible, sommet par sommet",
		"écart maximal %.4f m" % decalage,
		"<= %.2f m" % ECART_COLLISION_MAX
	)
