extends Node3D
## =============================================================================
## phare.gd — Quête 4, « Le phare » : la côte aux épaves, la porte murée, le feu
## =============================================================================
## Histoire de la carte d'essai (scripts/histoire_acte1b/). Réglages : la clé « phare »
## de data/essai/histoire/acte1b/lieux.json. Fait en formes simples et sombres, en attendant un
## modèle : une tour de pierre, son escalier du dedans cassé, une rampe dehors, et le feu.
## Le gardien s'est muré dedans. Il a écrit la même phrase sur tout le mur. Il attend,
## debout, le front contre la pierre ; le feu allumé, il se retourne.
##
## Repère : la porte vers +x (les terres), la mer vers -x. y = 0 au pied de la tour.
## Ce qui est fait reste fait : la mémoire du monde du héros (fait:phare_ouvert,
## fait:phare_allume, mort:gardien_phare).
## Au journal, « [histoire] » : passage : phare, porte murée ouverte, sommet du phare,
## phare allumé, gardien abattu ; geste : … ; phare : … (ce qui se construit, ce qui manque).

const GesteTenu := preload("res://scripts/histoire_acte1b/geste_tenu.gd")
const LumieresAOmbre := preload("res://scripts/lumieres_a_ombre.gd")
const Apparition := preload("res://scripts/apparition.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Calques := preload("res://scripts/calques.gd")
const Obstacles := preload("res://scripts/obstacles_visibles.gd")

const QUETE := "04_le_phare"
const CALQUE_MODELE := 1 << 19  # le calque d'image du modèle, hors de l'ombre de la bougie
const MARCHES := [-0.4, -0.3, 5]  # l'escalier cassé : premier angle, pas, combien


# Le faisceau dans la nuit : fort au feu, qui s'efface au loin ; plus net vu de côté.
const RAYON := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 couleur : source_color;
uniform float longueur = 70.0;
uniform float force = 0.5;
varying float loin;
void vertex() {
	loin = clamp(VERTEX.y / longueur + 0.5, 0.0, 1.0);
}
void fragment() {
	float cote = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = couleur;
	ALPHA = force * pow(1.0 - loin, 1.4) * cote;
}
"""

# Le foyer : une vasque de fer rouillé, cerclée, pleine de charbon. Éteint, de la cendre entre
# les morceaux ; allumé (feu = 1), des braises y luisent et respirent. Le dessus bombe en tas.
const BRAISES := """
shader_type spatial;
uniform float feu = 0.0;
varying vec3 ici;
varying float dessus;
float hasard(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x), mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	ici = VERTEX;
	dessus = NORMAL.y > 0.9 ? 1.0 : 0.0;
	if (dessus > 0.5) {
		float r = length(VERTEX.xz);
		VERTEX.y += 0.16 * (1.0 - r / 0.7);
		vec2 d = r > 0.001 ? VERTEX.xz / r : vec2(0.0);
		NORMAL = normalize(vec3(d.x * 0.23, 1.0, d.y * 0.23));
	}
}
void fragment() {
	vec2 p = dessus > 0.5 ? ici.xz : vec2(ici.x + ici.z * 0.7, ici.y * 1.3);
	float n = bruit(p * 9.0) * 0.65 + bruit(p * 23.0) * 0.35;
	float cercle = smoothstep(0.21, 0.25, ici.y) + 1.0 - smoothstep(-0.25, -0.21, ici.y);
	vec3 fer = mix(vec3(0.075, 0.07, 0.065), vec3(0.2, 0.1, 0.05), smoothstep(0.45, 0.8, n));
	fer = mix(fer, vec3(0.045, 0.045, 0.045), clamp(cercle, 0.0, 1.0));
	float creux = 1.0 - smoothstep(0.28, 0.42, bruit(ici.xz * 15.0));
	vec3 charbon = mix(vec3(0.03, 0.028, 0.026), vec3(0.1, 0.095, 0.09), smoothstep(0.5, 0.9, n));
	vec3 haut = mix(charbon, vec3(0.34, 0.32, 0.3), creux * (1.0 - feu) * 0.8);
	ALBEDO = mix(fer, haut, dessus);
	ROUGHNESS = mix(0.7, 0.95, dessus);
	METALLIC = mix(0.6, 0.0, dessus);
	float souffle = 0.7 + 0.3 * sin(TIME * 2.3 + n * 9.0) * sin(TIME * 0.7 + ici.x * 5.0);
	float braise = (creux + smoothstep(0.6, 0.85, bruit(ici.xz * 6.0 + TIME * 0.05)) * 0.5) * dessus * feu;
	EMISSION = mix(vec3(0.9, 0.16, 0.02), vec3(1.0, 0.55, 0.15), creux) * braise * souffle * 3.0;
}
"""


## À la place de navigation_ennemis.gd : la tour n'est pas dans la carte des chemins. Elle
## répond comme une carte des chemins pas encore prête : tout point est praticable.
const SansChemins := preload("res://scripts/sans_chemins.gd")


var reglages: Dictionary
var hauteur := 15.0
var porte_ouverte := false
var allume := false
var gardien: CharacterBody3D        # debout et vivant, sinon null
var foyer: GesteTenu
var porte: GesteTenu

var _pierre: StandardMaterial3D
var _pierre_rampe: StandardMaterial3D   # ses marches, son socle, son rebord : à deux faces
var _braises: ShaderMaterial
## Ce qui ne bouge plus se dessine d'un coup : corps -> {matière -> SurfaceTool}.
var _a_reunir := {}
var _modele: Node3D                 # le phare choisi (tour.modele) ; null : la tour en formes simples
var _pierres_porte: Array[Node3D] = []
var _mur_porte: StaticBody3D
var _feu: Node3D
var _faisceau: Node3D
var _rivage_leve := false
var _bougie: OmniLight3D
var _temps := 0.0
var _etape := ""
var _gardien_leve := false                    # celle de la quête 4 en cours, "" sinon
var _proche := false
var _en_haut_trop_tot := false  # monté avant d'ouvrir la porte : dit une fois


func _init(les_reglages: Dictionary) -> void:
	name = "Phare"
	add_to_group(&"histoire_phare")  # /lieu phare (emmene_moi.json)
	reglages = les_reglages
	hauteur = float(reglages["tour"]["hauteur_m"])


func _ready() -> void:
	var matieres: Dictionary = reglages.get("matieres", {})
	_pierre = _matiere(reglages["tour"]["pierre"], matieres.get("pierre", []))
	_pierre_rampe = _matiere(reglages["rampe"].get("pierre", reglages["tour"]["pierre"]), matieres.get("rampe", matieres.get("pierre", [])))
	_pierre_rampe.cull_mode = BaseMaterial3D.CULL_DISABLED  # les faces, dans un sens ou dans l'autre
	var memoire = _memoire()
	porte_ouverte = memoire.sait("fait:phare_ouvert")
	allume = memoire.sait("fait:phare_allume")
	_poser_le_modele()
	_batir_la_tour()
	_batir_la_porte()
	_batir_la_rampe()
	_batir_le_sommet()
	var pieces := _reunir()
	_ecrire_sur_le_mur()
	_hors_de_l_ombre_de_la_bougie()
	_poser_le_gardien()
	_poser_les_epaves()
	_faucher_l_herbe.call_deferred()
	if allume:
		_allumer(false)
	_noter("phare : bâti en %s, porte %s, feu %s, %d pièces de la tour et de la rampe dessinées en %d" % [
		get_node("/root/Debug").lieu(global_position), "ouverte" if porte_ouverte else "murée",
		"allumé" if allume else "éteint", pieces.x, pieces.y])


## Sa place : sur la côte, au sec. [param monde] sert à chercher le sol.
static func chercher_sa_place(monde: Node3D, fiche: Dictionary) -> Vector3:
	var x := float(fiche["x"])
	var z := float(fiche["z"])
	var eau := float(fiche["eau_y"])
	var recul := 0.0
	while recul <= float(fiche["loin_m"]):
		var y: Variant = PlaceDeCombat.terrain(monde, Vector3(x + recul, 80.0, z))
		if y != null and float(y) > eau + 0.6:
			return Vector3(x + recul, float(y) - 0.15, z)
		recul += float(fiche["pas_m"])
	return Vector3(x + recul, 0.0, z)


# --- Ce que le héros fait ---------------------------------------------------------

## Appelé par acte1b.gd deux fois par seconde : l'étape en cours de la quête 4
## ("" : elle n'est pas en cours), et le héros.
func suivre(etape: String, heros: Node3D) -> void:
	_etape = etape
	if foyer != null:
		foyer.permis = etape == "allumer" and not allume
	if heros == null:
		return
	var local := to_local(heros.global_position)
	var proche := Vector2(local.x, local.z).length() < 22.0
	if proche != _proche:
		_proche = proche
		_noter("phare : le héros %s" % ("arrive" if proche else "s'en va"))
	if etape in ["cote", "porte"] and not _rivage_leve and Vector2(local.x, local.z).length() < float(reglages["rivage"]["vient_m"]):
		_lever_le_rivage()
	match etape:
		"cote":
			if proche:
				_passage("cote", "phare")
		"porte":
			if porte_ouverte:
				_passage("porte", "porte murée ouverte")
			elif not _en_haut_trop_tot and au_sommet(local):
				# Monté par la rampe du dehors sans ouvrir la porte : le foyer ne prend pas encore.
				_en_haut_trop_tot = true
				_noter("phare : en haut, la porte encore murée")
				var histoire := get_node_or_null("/root/Histoire")
				if histoire != null and histoire.get("deroulement") != null:
					histoire.deroulement._dire([{"qui": "", "texte": str(reglages["sommet"]["sans_la_porte"]), "voix": ""}])
		"sommet":
			if au_sommet(local):
				_passage("sommet", "sommet du phare")
		"allumer":
			if allume:
				_passage("allumer", "phare allumé")
		"gardien":
			if _memoire().est_mort("gardien_phare"):
				_passage("gardien", "gardien abattu")
			elif not _gardien_leve:
				_gardien_leve = true
				_lever_le_gardien()


# En haut : sur la dalle, ou sur le palier et le rebord plein, assez loin des deux bouts du
# parapet pour que l'épaule du héros n'y touche pas. De là, droit vers le foyer, rien ne bute.
# Plus bas, la tour et le parapet sont entre lui et le foyer : on ne lui dit pas encore d'y aller.
func au_sommet(local: Vector3) -> bool:
	var rampe: Dictionary = reglages["rampe"]
	var a_plat := Vector2(local.x, local.z).length()
	var dalle := float(reglages["tour"]["rayon_m"]) + float(reglages["tour"]["epaisseur_m"]) / 2.0
	if a_plat > float(rampe["rayon_m"]) + float(rampe["largeur_m"]) / 2.0 + 0.4 or local.y < hauteur - 1.2:
		return false
	if local.y > hauteur - 0.3 and a_plat < dalle - 0.3:
		return true  # dans le parapet
	var fin := deg_to_rad(float(rampe["depart_deg"])) + float(rampe["tours"]) * TAU
	var angle := atan2(local.z, local.x)
	var marge := deg_to_rad(10.0)
	return fposmod(fin - angle, TAU) <= deg_to_rad(float(rampe.get("rebord_deg", 32.0))) - marge \
		or fposmod(angle - fin, TAU) <= float(rampe.get("parapet_apres_palier_rad", 0.6)) - marge


# Seulement à l'étape qui l'attend : dite trop tôt, sa ligne serait perdue. Tant qu'elle dure, suivre() la redit.
func _passage(etape: String, texte: String) -> void:
	if _etape != etape:
		return
	_etape = ""
	_noter("passage : %s" % texte)


# --- La tour ----------------------------------------------------------------------

func _batir_la_tour() -> void:
	var tour: Dictionary = reglages["tour"]
	var r := float(tour["rayon_m"])
	var ep := float(tour["epaisseur_m"])
	var n := int(tour["pans"])
	var corde := 2.0 * r * sin(PI / n) * 1.08
	var corps := StaticBody3D.new()
	corps.name = "Tour"
	corps.collision_layer = Calques.DECOR
	add_child(corps)
	for i in n:
		var a := TAU * i / n
		var radial := Vector3(cos(a), 0.0, sin(a))
		if i == 0:  # la porte : un linteau au-dessus, le mur muré dans le vide
			var h_porte := float(reglages["porte"]["hauteur_m"])
			_pan(corps, Vector3(ep, hauteur - h_porte, corde), radial * r + Vector3.UP * (h_porte + (hauteur - h_porte) / 2.0), -a, radial)
			continue
		if i == 1 or i == n - 1:
			# De chaque côté de la porte, à sa hauteur, le pan est coupé (jambage_m) : le passage a la largeur de
			# l'ouverture qu'on voit, et le coin ne bute plus de face qui entre ou sort en biais.
			var h_porte := float(reglages["porte"]["hauteur_m"])
			var coupe := float(reglages["porte"].get("jambage_m", 0.0))
			var loin_de_la_porte := Vector3(-sin(a), 0.0, cos(a)) * (coupe / 2.0) * (1.0 if i == 1 else -1.0)
			_pan(corps, Vector3(ep, h_porte, corde - coupe), radial * r + loin_de_la_porte + Vector3.UP * h_porte / 2.0, -a, radial)
			_pan(corps, Vector3(ep, hauteur - h_porte, corde), radial * r + Vector3.UP * (h_porte + (hauteur - h_porte) / 2.0), -a, radial)
			continue
		_pan(corps, Vector3(ep, hauteur, corde), radial * r + Vector3.UP * hauteur / 2.0, -a, radial)
	# Le sol du dedans, et l'escalier cassé : des marches qui ne mènent nulle part.
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = r
	disque.bottom_radius = r
	disque.height = 0.1
	sol.mesh = disque
	sol.material_override = _pierre
	sol.position.y = 0.05
	add_child(sol)
	# Contre le mur, à droite en entrant : rien ne passe entre le gardien et qui entre.
	for i in int(MARCHES[2]):
		var a := float(MARCHES[0]) + i * float(MARCHES[1])
		var marche := Vector3(cos(a), 0.0, sin(a)) * (r - 0.9) + Vector3.UP * (0.25 + i * 0.32)
		_bloc(corps, Vector3(1.1, 0.25, 0.7), marche, -a)
	var debris := [Vector3(0.3, 0.1, 1.6), Vector3(0.9, 0.1, -0.9)]
	for d: Vector3 in debris:
		_bloc(corps, Vector3(0.7, 0.22, 0.45), d, d.x * 2.0)


func _batir_la_porte() -> void:
	var tour: Dictionary = reglages["tour"]
	var fiche: Dictionary = reglages["porte"]
	var r := float(tour["rayon_m"])
	var corde := 2.0 * r * sin(PI / int(tour["pans"]))
	var h := float(fiche["hauteur_m"])
	if not porte_ouverte:
		_mur_porte = StaticBody3D.new()
		_mur_porte.name = "PorteMuree"
		_mur_porte.collision_layer = Calques.DECOR
		add_child(_mur_porte)
		var forme := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		boite.size = Vector3(float(tour["epaisseur_m"]), h, corde)
		forme.shape = boite
		forme.position = Vector3(r, h / 2.0, 0.0)
		_mur_porte.add_child(forme)
		var nombre := int(fiche["pierres"])
		var rangs := maxi(1, roundi(sqrt(nombre)))
		var par_rang := ceili(float(nombre) / rangs)
		var matiere := _matiere([0.3, 0.29, 0.28], reglages.get("matieres", {}).get("muree", []))
		for i in nombre:
			var rang := floori(float(i) / par_rang)
			var col := i % par_rang
			var pierre := MeshInstance3D.new()
			var cube := BoxMesh.new()
			cube.size = Vector3(float(tour["epaisseur_m"]) * 0.9, h / rangs * 0.92, corde / par_rang * 0.92)
			pierre.mesh = cube
			pierre.material_override = matiere
			pierre.position = Vector3(r + randf_range(-0.04, 0.04), h / rangs * (rang + 0.5), corde / par_rang * (col + 0.5) - corde / 2.0)
			pierre.rotation.x = randf_range(-0.05, 0.05)
			_mur_porte.add_child(pierre)
			_pierres_porte.append(pierre)
	porte = GesteTenu.new("la porte murée", "abattre le mur", float(fiche["tenir_s"]) * int(fiche["pierres"]),
		float(fiche["portee_m"]), Vector3(1.4, h, corde))
	porte.position = Vector3(r + 0.6, 0.0, 0.0)
	add_child(porte)
	if porte_ouverte:
		porte.fini = true
		porte.remove_from_group(&"clic_droit")
		porte.set_physics_process(false)
	porte.avance.connect(_abattre_jusqu_a)
	porte.fait.connect(_ouvrir_la_porte)


# Les pierres tombent vers le dedans, une à une : c'est de l'intérieur qu'on a muré.
func _abattre_jusqu_a(part: float) -> void:
	var restent := ceili(_pierres_porte.size() * (1.0 - part))
	while _pierres_porte.size() > restent:
		var pierre: Node3D = _pierres_porte.pop_back()
		var tombe := pierre.create_tween()
		tombe.tween_property(pierre, "position", pierre.position + Vector3(-1.2, 0.0, randf_range(-0.5, 0.5)), 0.25)
		tombe.tween_property(pierre, "position:y", 0.12, 0.2).set_ease(Tween.EASE_IN)
		tombe.parallel().tween_property(pierre, "rotation", Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0), 0.2)


func _ouvrir_la_porte() -> void:
	_abattre_jusqu_a(1.0)
	porte_ouverte = true
	_memoire().noter("fait:phare_ouvert")
	if _mur_porte != null:
		for forme in _mur_porte.get_children():
			if forme is CollisionShape3D:
				forme.queue_free()
	_noter("phare : la porte murée est ouverte")


# Dehors, autour de la tour, jusqu'en haut : il n'y a plus d'autre chemin.
func _batir_la_rampe() -> void:
	var fiche: Dictionary = reglages["rampe"]
	var R := float(fiche["rayon_m"])
	var tours := float(fiche["tours"])
	var n := int(fiche["marches"])
	var depart := deg_to_rad(float(fiche["depart_deg"]))
	var k := hauteur / (tours * TAU)
	var longueur := sqrt(pow(TAU * R * tours / n, 2.0) + pow(hauteur / n, 2.0))
	var corps := StaticBody3D.new()
	corps.name = "Rampe"
	corps.collision_layer = Calques.DECOR
	add_child(corps)
	var fin := depart + tours * TAU
	var vues := n * int(fiche.get("marches_par_dalle", 2))
	_batir_les_marches(corps, depart, fin, R, float(fiche["largeur_m"]), vues)
	for i in n:
		var t := (i + 0.5) / n
		var a := depart + t * tours * TAU
		var radial := Vector3(cos(a), 0.0, sin(a))
		var tangente := Vector3(-R * sin(a), k, R * cos(a)).normalized()
		var base := Basis(radial, tangente.cross(radial), tangente)
		var centre := radial * R + Vector3.UP * (t * hauteur - 0.15)
		# Là où elle est basse, un socle en pente jusqu'au sol : on y monte de côté. Plus haut,
		# sa tranche est un mur qui se voit. Il se voit sous les marches, il porte à leur pente.
		if t * hauteur < 1.1:
			_socle(corps, Transform3D(base, centre), Vector3(float(fiche["largeur_m"]), 0.3, longueur * 1.12), hauteur / vues / 2.0 + 0.03)
	_batir_le_dessus(corps, depart, fin, R, float(fiche["largeur_m"]), k)
	_combler_le_dessous(corps, depart, R, float(fiche["largeur_m"]), k)
	# En haut, un palier plat au niveau de la dalle du sommet : on y passe de la rampe sans
	# buter, puis on va droit vers le foyer.
	var palier := Vector3(float(fiche["largeur_m"]) + 1.0, 0.3, 2.4)
	var sens := Vector3(-sin(fin + 0.25), 0.0, cos(fin + 0.25))
	var milieu := Vector3(cos(fin + 0.25), 0.0, sin(fin + 0.25)) * (R - 0.5) + Vector3.UP * (hauteur - 0.15)
	_bloc_oriente(corps, palier, Transform3D(Basis.looking_at(-sens, Vector3.UP), milieu), _pierre_rampe)
	_batir_le_rebord(corps, fin)
	_noter("phare : la rampe en %d marches de pierre sombre, sur la pente qui porte" % vues)


# L'image de la rampe : des marches de pierre à plat, chacune à mi-hauteur de la bande qui porte
# (_batir_le_dessus) : le pied n'y entre ni n'y flotte de plus d'une demi-marche. Sous le
# rebord, elles restent sous sa pente. Cinq faces par marche : la contremarche de la suivante
# cache le bout de la précédente. Image seule, dans le dessin de la rampe.
func _batir_les_marches(corps: StaticBody3D, depart: float, fin: float, R: float, largeur: float, n: int) -> void:
	var fiche: Dictionary = reglages["rampe"]
	var rebord := fin - deg_to_rad(float(fiche.get("rebord_deg", 32.0)) + float(fiche.get("rebord_naissance_deg", 80.0)))
	var monte := hauteur / n
	var trace := SurfaceTool.new()
	trace.begin(Mesh.PRIMITIVE_TRIANGLES)
	trace.set_smooth_group(-1)
	for i in n:
		var a := lerpf(depart, fin, float(i) / n)
		var b := lerpf(depart, fin, float(i + 1) / n)
		var dessus := (i + (0.0 if a >= rebord else 0.5)) * monte
		var haut := []
		var bas := []
		for coin: Vector2 in [Vector2(a, R - largeur / 2.0), Vector2(a, R + largeur / 2.0), Vector2(b, R + largeur / 2.0), Vector2(b, R - largeur / 2.0)]:
			var radial := Vector3(cos(coin.x), 0.0, sin(coin.x)) * coin.y
			haut.append(radial + Vector3.UP * dessus)
			bas.append(radial + Vector3.UP * ((coin.x - depart) / (fin - depart) * hauteur - 0.3))
		var faces := [haut, [haut[0], bas[0], bas[1], haut[1]], [haut[1], bas[1], bas[2], haut[2]],
			[haut[3], bas[3], bas[0], haut[0]], [bas[0], bas[3], bas[2], bas[1]]]
		if i == n - 1:
			faces.append([haut[2], bas[2], bas[3], haut[3]])
		for face: Array in faces:
			for k in [0, 1, 2, 0, 2, 3]:
				trace.add_vertex(face[k])
	trace.generate_normals()
	_ajouter(corps, trace.commit(), Transform3D.IDENTITY, _pierre_rampe, "Marches")


# Ce qui porte le héros sur la rampe : une bande continue sur l'hélice, par pas de 3°, chaque
# morceau bord à bord avec le suivant. Les dalles droites ne sont que l'image : posées sur la
# tangente, elles suivent l'hélice au milieu, mais contre la tour (son bord monte plus vite)
# chaque joint faisait une marche de 4 à 7 cm, où le héros butait parfois.
func _batir_le_dessus(corps: StaticBody3D, depart: float, fin: float, R: float, largeur: float, monte: float) -> void:
	var pas := deg_to_rad(3.0)
	var a := depart
	while a < fin - 0.0001:
		var b := minf(a + pas, fin)
		var points := PackedVector3Array()
		for angle: float in [a, b]:
			var y := (angle - depart) * monte
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			for r: float in [R - largeur / 2.0, R + largeur / 2.0]:
				points.append(radial * r + Vector3.UP * y)
				points.append(radial * r + Vector3.UP * (y - 0.3))
		var forme := CollisionShape3D.new()
		var coque := ConvexPolygonShape3D.new()
		coque.points = points
		forme.shape = coque
		corps.add_child(forme)
		a = b


# Les derniers degrés de la rampe montent en pente douce jusqu'à la dalle, sur presque toute
# sa largeur : sur les rebord_deg du bout, on y tourne vers le foyer quand on veut, la pente en
# travers reste sous 30°. Avant, sur rebord_naissance_deg, le rebord naît à ras de la rampe et
# monte doucement, en ligne droite contre la tour ; là, entre lui et la dalle, la tour et le
# parapet font un mur. Contre la tour, une bande à plat : aucun coin de pan ne dépasse. Plein
# jusqu'à la rampe : aucun creux dessous.
func _batir_le_rebord(corps: StaticBody3D, fin: float) -> void:
	var fiche: Dictionary = reglages["rampe"]
	var R := float(fiche["rayon_m"])
	var monte := hauteur / (float(fiche["tours"]) * TAU)  # par radian
	var dalle := float(reglages["tour"]["rayon_m"]) + float(reglages["tour"]["epaisseur_m"]) / 2.0
	var dedans := dalle - 0.3
	var bande := dalle + 0.25  # au-delà des coins des pans
	var dehors := R + float(fiche["largeur_m"]) / 2.0 - 0.15
	var plein := deg_to_rad(float(fiche.get("rebord_deg", 32.0)))
	var naissance := deg_to_rad(float(fiche.get("rebord_naissance_deg", 80.0)))
	var pas := deg_to_rad(4.0)
	var a := fin - plein - naissance
	while a < fin - 0.001:
		var b := minf(a + pas, fin)
		var plat_haut := []
		var plat_bas := []
		var pente_haut := []
		var pente_bas := []
		for angle: float in [a, b]:
			var rampe := hauteur - (fin - angle) * monte
			# Contre la tour, le bord monte en ligne droite, de la rampe à la dalle : il quitte la
			# rampe sans pli (7°), jamais plus raide que sa moyenne (24°).
			var part := clampf((angle - (fin - plein - naissance)) / naissance, 0.0, 1.0)
			var y_dedans := lerpf(hauteur - (plein + naissance) * monte, hauteur, part)
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var dessous := Vector3.UP * (rampe - 0.35)
			plat_haut.append([radial * dedans + Vector3.UP * y_dedans, radial * bande + Vector3.UP * y_dedans])
			plat_bas.append([radial * dedans + dessous, radial * bande + dessous])
			pente_haut.append([radial * bande + Vector3.UP * y_dedans, radial * dehors + Vector3.UP * rampe])
			pente_bas.append([radial * bande + dessous, radial * dehors + dessous])
		for quoi: Array in [[plat_haut, plat_bas], [pente_haut, pente_bas]]:
			var haut: Array = quoi[0]
			var bas: Array = quoi[1]
			_prisme(corps, [haut[0][0], haut[1][0], haut[1][1], haut[0][1]], [bas[0][0], bas[1][0], bas[1][1], bas[0][1]], "Rebord")
		a = b
	# Le parapet : de l'autre côté du palier jusqu'à là où le rebord est plein.
	var de := fin + float(fiche.get("parapet_apres_palier_rad", 0.6))
	var jusqu_a := fin + TAU - plein
	var parapet_pas := deg_to_rad(10.0)
	var c := de
	while c < jusqu_a - 0.001:
		var d := minf(c + parapet_pas, jusqu_a)
		var m := (c + d) / 2.0
		var longueur := 2.0 * (dalle - 0.12) * sin((d - c) / 2.0) * 1.06
		var ou := Transform3D(Basis(Vector3.UP, -m), Vector3(cos(m), 0.0, sin(m)) * (dalle - 0.12) + Vector3.UP * (hauteur + 0.45))
		_bloc_oriente(corps, Vector3(0.24, 0.9, longueur), ou, _pierre, true, _modele == null)  # le modèle a ses créneaux
		c = d


# Là où l'on ne tient pas debout sous la rampe, de la pierre pleine jusqu'au sol. Le dessous est à
# 1,7 m du sol un peu plus d'un quart de tour après le départ : la taille du héros. Il y entrait en
# marchant et n'en sortait plus, ni en sautant ni au dash. Plus haut que DEBOUT_M, on passe dessous.
const DEBOUT_M := 2.2


func _combler_le_dessous(corps: StaticBody3D, depart: float, R: float, largeur: float, monte: float) -> void:
	var a := depart + 0.6 / monte  # plus bas, le socle est déjà plein
	var jusqu_a := depart + (DEBOUT_M + 0.3) / monte  # 0,3 m : l'épaisseur de la bande (_batir_le_dessus)
	while a < jusqu_a - 0.0001:
		var b := minf(a + deg_to_rad(6.0), jusqu_a)
		var haut := []
		var bas := []
		for coin: Vector2 in [Vector2(a, R - largeur / 2.0), Vector2(b, R - largeur / 2.0), Vector2(b, R + largeur / 2.0), Vector2(a, R + largeur / 2.0)]:
			var radial := Vector3(cos(coin.x), 0.0, sin(coin.x)) * coin.y
			haut.append(radial + Vector3.UP * ((coin.x - depart) * monte - 0.28))
			bas.append(radial + Vector3.DOWN * 0.3)
		_prisme(corps, haut, bas, "Dessous")
		a = b


# Sous le bas de la rampe, un socle de pierre aux flancs en pente jusqu'au sol : venu de
# côté, on y monte, rien ne bute sur la tranche basse d'une dalle (obstacles_visibles.gd).
func _socle(corps: StaticBody3D, dalle: Transform3D, taille: Vector3, abaisse: float) -> void:
	var pente := tan(deg_to_rad(30.0))
	var haut := []
	var bas := []
	for coin: Vector2i in [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(1, -1)]:  # (bout, flanc)
		var dessus: Vector3 = dalle * Vector3(coin.y * taille.x / 2.0, taille.y / 2.0, coin.x * taille.z / 2.0)
		var ecart: Vector3 = dalle.basis.x.normalized() * coin.y * (maxf(dessus.y, 0.0) / pente + 0.05)
		haut.append(dessus)
		bas.append(Vector3(dessus.x + ecart.x, -0.3, dessus.z + ecart.z))
	_prisme(corps, haut, bas, "Socle", abaisse)


# Un bloc de pierre à six faces : [param haut] et [param bas], quatre coins chacun, dans le
# même ordre. Il se voit et il porte ; [param abaisse] : son image a le dessus plus bas.
func _prisme(corps: StaticBody3D, haut: Array, bas: Array, nom: String, abaisse := 0.0) -> void:
	var vu := haut.map(func(p: Vector3) -> Vector3: return p + Vector3.DOWN * abaisse)
	var faces := [vu, [bas[0], bas[3], bas[2], bas[1]]]
	for k in 4:
		faces.append([vu[k], bas[k], bas[(k + 1) % 4], vu[(k + 1) % 4]])
	var trace := SurfaceTool.new()
	trace.begin(Mesh.PRIMITIVE_TRIANGLES)
	trace.set_smooth_group(-1)  # des arêtes vives
	var points := PackedVector3Array()
	for face: Array in faces:
		for k in [0, 1, 2, 0, 2, 3]:
			trace.add_vertex(face[k])
	for face: Array in [haut, bas]:
		points.append_array(PackedVector3Array(face))
	trace.generate_normals()
	_ajouter(corps, trace.commit(), Transform3D.IDENTITY, _pierre_rampe, nom)
	var forme := CollisionShape3D.new()
	var coque := ConvexPolygonShape3D.new()
	coque.points = points
	forme.shape = coque
	corps.add_child(forme)

func _batir_le_sommet() -> void:
	var r := float(reglages["tour"]["rayon_m"]) + float(reglages["tour"]["epaisseur_m"]) / 2.0
	var corps := StaticBody3D.new()
	corps.name = "Sommet"
	corps.collision_layer = Calques.DECOR
	add_child(corps)
	var forme := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = r
	cylindre.height = 0.4
	forme.shape = cylindre
	forme.position.y = hauteur - 0.2
	corps.add_child(forme)
	var dalle := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = r
	disque.bottom_radius = r
	disque.height = 0.4
	dalle.mesh = disque
	dalle.material_override = _pierre
	dalle.position.y = hauteur - 0.2
	add_child(dalle)
	# Le foyer : une vasque de fer pleine de charbon (BRAISES), une cage, un toit.
	var fer := _matiere([0.07, 0.07, 0.075])
	var vasque := MeshInstance3D.new()
	vasque.name = "Vasque"
	var coupe := CylinderMesh.new()
	coupe.top_radius = 0.7
	coupe.bottom_radius = 0.35
	coupe.height = 0.6
	coupe.radial_segments = 24  # 96 triangles
	coupe.rings = 0
	vasque.mesh = coupe
	_braises = ShaderMaterial.new()
	_braises.shader = Shader.new()
	_braises.shader.code = BRAISES
	_braises.set_shader_parameter("feu", 0.0)
	vasque.material_override = _braises
	vasque.position.y = hauteur + 0.5
	add_child(vasque)
	_noter("phare : le foyer, une vasque de fer rouillé pleine de charbon, %s" % ("ses braises luisent" if allume else "froid, de la cendre entre les morceaux"))
	for i in (6 if _modele == null else 0):  # le modèle a sa lanterne et sa coupole
		var a := TAU * i / 6.0
		var montant := MeshInstance3D.new()
		var barre := BoxMesh.new()
		barre.size = Vector3(0.08, 2.6, 0.08)
		montant.mesh = barre
		montant.material_override = fer
		montant.position = Vector3(cos(a) * 1.9, hauteur + 1.3, sin(a) * 1.9)
		add_child(montant)
	var toit := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 2.3
	cone.height = 1.2
	toit.mesh = cone
	toit.material_override = fer
	toit.position.y = hauteur + 3.2
	if _modele == null:
		add_child(toit)
	else:
		toit.free()
	foyer = GesteTenu.new("le feu du phare", "allumer le feu", float(reglages["sommet"]["foyer_tenir_s"]),
		float(reglages["sommet"]["portee_m"]), Vector3(1.4, 1.0, 1.4))
	foyer.position.y = hauteur
	foyer.permis = false
	add_child(foyer)
	if allume:
		foyer.fini = true
		foyer.remove_from_group(&"clic_droit")
	foyer.fait.connect(_allumer.bind(true))


# L'herbe de la lande suit le terrain, donc aussi dans la tour : son image du sol dit
# « pas ici » (comme le tumulus).
func _faucher_l_herbe() -> void:
	var rayon := float(reglages["tour"]["rayon_m"]) + 0.2
	var fauchees := 0
	for lande: Node in get_tree().get_nodes_in_group("herbe_lande"):
		var matiere := lande.get("herbe").material_override as ShaderMaterial if lande.get("herbe") != null else null
		var image: Texture2D = matiere.get_shader_parameter("masque") if matiere != null else null
		var masque: Image = image.get_image() if image != null else null
		if masque == null:
			continue
		var zone: Vector4 = matiere.get_shader_parameter("zone")
		var pas := Vector2(zone.z / masque.get_width(), zone.w / masque.get_height())
		var ici := Vector2(global_position.x - zone.x, global_position.z - zone.y)
		for x in range(maxi(int((ici.x - rayon) / pas.x), 0), mini(ceili((ici.x + rayon) / pas.x), masque.get_width())):
			for y in range(maxi(int((ici.y - rayon) / pas.y), 0), mini(ceili((ici.y + rayon) / pas.y), masque.get_height())):
				if ((Vector2(x, y) + Vector2.ONE * 0.5) * pas).distance_to(ici) < rayon:
					var teinte := masque.get_pixel(x, y)
					teinte.g = 0.0
					masque.set_pixel(x, y, teinte)
					fauchees += 1
		matiere.set_shader_parameter("masque", ImageTexture.create_from_image(masque))
	_noter("phare : l'herbe fauchée dans la tour (%d points)" % fauchees)


# --- Le mur du dedans ------------------------------------------------------------

func _ecrire_sur_le_mur() -> void:
	var fiche: Dictionary = reglages["ecrit"]
	var tour: Dictionary = reglages["tour"]
	var n := int(tour["pans"])
	var dedans := float(tour["rayon_m"]) - float(tour["epaisseur_m"]) / 2.0  # la face du dedans, plate
	var large := 2.0 * dedans * tan(PI / n) * 0.84  # un pan, sans ses coins : rien n'y est coupé
	var texte := str(fiche["texte"])
	var mains: Array[Font] = []
	for chemin in fiche.get("mains", []):
		if ResourceLoader.exists(str(chemin)):
			mains.append(load(str(chemin)))
	if mains.is_empty():
		mains.append(ThemeDB.fallback_font)
	var pixel := float(fiche.get("pixel_m", 0.0035))
	var tailles: Array = fiche.get("tailles", [22, 50])
	var encres: Array = fiche.get("encres", [[0.78, 0.76, 0.7]])
	var du_gardien := n / 2  # le pan du fond, en face de la porte : le gardien y a le front
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 4  # le même mur, à chaque partie
	var pris := {}  # pan -> les places déjà écrites
	var sous_l_escalier := []
	for i in int(MARCHES[2]):
		sous_l_escalier.append(wrapi(roundi((float(MARCHES[0]) + i * float(MARCHES[1])) / (TAU / n)), 0, n))
	var ecrits := 0
	for _essai in int(fiche["fois"]) * 40:
		if ecrits >= int(fiche["fois"]):
			break
		var pan := hasard.randi_range(1, n - 1)  # pas sur la porte
		var police: Font = mains[hasard.randi_range(0, mains.size() - 1)]
		var taille := hasard.randi_range(int(tailles[0]), int(tailles[1]))
		var mesure := police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille) * pixel
		if mesure.x > large:
			taille = int(taille * large / mesure.x)
			mesure = police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille) * pixel
		var penche := hasard.randf_range(-0.06, 0.06)
		var l := mesure.x * cos(penche) + mesure.y * absf(sin(penche))
		var h := mesure.x * absf(sin(penche)) + mesure.y * cos(penche)
		if l > large:
			continue
		var u := hasard.randf_range(-(large - l) / 2.0, (large - l) / 2.0)
		var y := hasard.randf_range(float(fiche["de_y"]) + h / 2.0, float(fiche["a_y"]) - h / 2.0)
		var place := Rect2(u - l / 2.0, y - h / 2.0, l, h)
		if pan == du_gardien and place.position.y < float(fiche.get("libre_sous_m", 2.2)):
			continue  # derrière lui, rien : son front touche la pierre nue
		if pan in sous_l_escalier and place.position.y < 2.0:
			continue  # les marches le cacheraient
		var libre := true
		for autre: Rect2 in pris.get(pan, []):
			if autre.grow(0.025).intersects(place):
				libre = false
				break
		if not libre:
			continue
		pris[pan] = pris.get(pan, []) + [place]
		var a := TAU * pan / n
		var radial := Vector3(cos(a), 0.0, sin(a))
		var ecrit := Label3D.new()
		ecrit.text = texte
		ecrit.font = police
		ecrit.font_size = taille
		ecrit.pixel_size = pixel
		ecrit.outline_size = 0
		var encre: Array = encres[hasard.randi_range(0, encres.size() - 1)]
		var use := hasard.randf_range(0.55, 1.0)  # usé : la pierre reprend le dessus
		ecrit.modulate = Color(encre[0], encre[1], encre[2]).lerp(Color(tour["pierre"][0], tour["pierre"][1], tour["pierre"][2]), 1.0 - use)
		ecrit.double_sided = false
		ecrit.shaded = true
		ecrit.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS  # dans la pierre : rien ne passe devant ce qui est devant
		# Collé au mur du dedans : son ombre ne se voit pas, et de dehors on ne le voit pas. Sans eux,
		# soixante écrits se dessinaient de toute la carte (lenteur du 31/12).
		ecrit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ecrit.visibility_range_end = float(fiche.get("vu_jusqu_m", 28.0))
		add_child(ecrit)
		ecrit.basis = Basis.looking_at(radial, Vector3.UP)  # lisible du dedans
		ecrit.position = radial * (dedans - 0.006) + Vector3(-radial.z, 0.0, radial.x) * u + Vector3.UP * y
		ecrit.rotate_object_local(Vector3.FORWARD, penche)
		ecrits += 1
	# Une bougie, presque finie, à ses pieds. C'est la seule lumière.
	var fiche_bougie: Dictionary = fiche.get("bougie", {})
	var cire := MeshInstance3D.new()
	var bout := CylinderMesh.new()
	bout.top_radius = 0.04
	bout.bottom_radius = 0.045
	bout.height = 0.16
	cire.mesh = bout
	cire.material_override = _matiere([0.82, 0.78, 0.66])
	cire.position = Vector3(-dedans + 0.6, 0.18, 0.45)
	add_child(cire)
	var flamme := MeshInstance3D.new()
	var goutte := SphereMesh.new()
	goutte.radius = 0.025
	goutte.height = 0.08
	flamme.mesh = goutte
	var feu := StandardMaterial3D.new()
	feu.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	feu.albedo_color = Color(1.0, 0.8, 0.45)
	feu.emission_enabled = true
	feu.emission = Color(1.0, 0.7, 0.35)
	feu.emission_energy_multiplier = 6.0
	flamme.material_override = feu
	flamme.position = cire.position + Vector3.UP * 0.12
	add_child(flamme)
	var bougie := OmniLight3D.new()
	bougie.light_color = Color(1.0, 0.68, 0.38)
	bougie.light_energy = float(fiche_bougie.get("energie", 1.8))
	bougie.omni_range = float(fiche_bougie.get("portee_m", 6.0))
	bougie.shadow_enabled = true  # le gardien, grand sur le mur
	bougie.position = flamme.position + Vector3.UP * 0.05
	LumieresAOmbre.regler(bougie, "phare, bougie du gardien")
	# Six faces pour elle seule : en deux demi-sphères, l'ombre du gardien sur le mur disparaît.
	# Éteinte de loin comme les autres, elle ne coûte que dans la tour.
	bougie.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	add_child(bougie)
	_bougie = bougie
	_noter("phare : « %s » écrit %d fois sur %d, vus à %.0f m au plus, sans ombre" % [texte, ecrits, int(fiche["fois"]), float(fiche.get("vu_jusqu_m", 28.0))])


# --- Le gardien ----------------------------------------------------------------------

# Avant le feu : debout, le front contre le mur. Il ne voit personne. Frappé, il se défend.
func _poser_le_gardien() -> void:
	if allume or _memoire().est_mort("gardien_phare"):
		return
	var r := float(reglages["tour"]["rayon_m"]) - float(reglages["tour"]["epaisseur_m"]) / 2.0 - 0.32
	_creer_le_gardien(Vector3(-r, 0.1, 0.0))
	gardien.distance_detection = 0.0
	if gardien.get("modele_racine") != null:
		gardien.modele_racine.global_rotation.y = -PI / 2.0 + float(gardien.get("decalage_orientation"))


# Le feu allumé : il se retourne, il sort, et il monte. Il arrive par la rampe, derrière
# le héros : en haut, là où elle finit.
func _lever_le_gardien() -> void:
	var a := deg_to_rad(float(reglages["rampe"]["depart_deg"]))
	var place := Vector3(cos(a), 0.0, sin(a)) * (float(reglages["tour"]["rayon_m"]) - 0.4) + Vector3.UP * (hauteur + 0.15)
	if gardien == null or not is_instance_valid(gardien):
		_creer_le_gardien(place)
	else:
		gardien.global_position = to_global(place)
		gardien.reset_physics_interpolation()
	gardien.distance_detection = float(reglages["gardien"].get("voit_m", 40.0))
	_noter("phare : le gardien se retourne, %s, en %s" % [get_node("/root/Debug").id_de(gardien),
		get_node("/root/Debug").lieu(gardien.global_position)])


func _creer_le_gardien(place: Vector3) -> void:
	gardien = Apparition.creer(str(reglages["gardien"]["pnj"]))
	gardien.set_meta("origine", "le phare")
	gardien.position = to_global(place)
	get_parent().add_child(gardien, true)
	gardien.route = null
	var sans_chemins := SansChemins.new()
	gardien.add_child(sans_chemins)
	gardien._navigation = sans_chemins
	gardien.distance_abandon = 0.0
	gardien.hauteur_abandon = 0.0
	gardien.reapparition = 0.0
	if gardien.get("personnage") != null:
		gardien.personnage.definir_nom(str(reglages["gardien"]["nom"]))
	gardien.mort.connect(_sur_mort_du_gardien)
	gardien.tree_exiting.connect(func() -> void: gardien = null)


# Entre les épaves, des morts debout qui regardent la mer. Ils ne voient le héros que de près.
func _lever_le_rivage() -> void:
	_rivage_leve = true
	var fiche: Dictionary = reglages["rivage"]
	var debout := 0
	for un: Dictionary in fiche["morts"]:
		var ou := to_global(Vector3(float(un["x"]), 0.0, float(un["z"])))
		var sol: Variant = PlaceDeCombat.terrain(self, ou + Vector3.UP * 60.0)
		if sol == null or float(sol) < float(reglages["eau_y"]) + 0.2:
			continue
		var mort := Apparition.creer(str(un["pnj"]))
		mort.set_meta("origine", "la côte aux épaves")
		mort.position = Vector3(ou.x, float(sol) + 0.1, ou.z)
		get_parent().add_child(mort, true)
		mort.reapparition = 0.0
		mort.distance_detection = float(fiche["voit_m"])
		if mort.get("modele_racine") != null:
			mort.modele_racine.global_rotation.y = -PI / 2.0 + float(mort.get("decalage_orientation"))
		debout += 1
	_noter("phare : %d morts debout sur la grève, tournés vers la mer" % debout)


# Abattu avant le feu, de dos, contre son mur : c'est un choix, et le monde s'en souvient.
func _sur_mort_du_gardien() -> void:
	var memoire = _memoire()
	memoire.noter("mort:gardien_phare")
	gardien = null
	if not allume:
		memoire.noter("choix:gardien", "de_dos")
		_noter("phare : le gardien est à terre, frappé contre son mur, avant le feu")
		return
	_noter("phare : le gardien est à terre")
	if _etape == "gardien":
		_passage("gardien", "gardien abattu")


# --- Le feu ------------------------------------------------------------------------

func _allumer(maintenant: bool) -> void:
	allume = true
	var fiche: Dictionary = reglages["feu"]
	var couleur := Color(fiche["couleur"][0], fiche["couleur"][1], fiche["couleur"][2])
	_braises.set_shader_parameter("feu", 1.0)
	_feu = Node3D.new()
	_feu.name = "Feu"
	_feu.position.y = hauteur + 1.1
	add_child(_feu)
	var flamme := MeshInstance3D.new()
	var boule := SphereMesh.new()
	boule.radius = 0.45
	boule.height = 1.1
	flamme.mesh = boule
	var lueur := StandardMaterial3D.new()
	lueur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lueur.albedo_color = couleur
	lueur.emission_enabled = true
	lueur.emission = couleur
	lueur.emission_energy_multiplier = 4.0
	flamme.material_override = lueur
	_feu.add_child(flamme)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = couleur
	lumiere.light_energy = float(fiche["energie"])
	lumiere.omni_range = float(fiche["portee_m"])
	lumiere.shadow_enabled = false  # la dalle du sommet n'arrête pas la lueur : la côte la voit
	_feu.add_child(lumiere)
	# Deux faisceaux, dos à dos, qui tournent : on les voit dans la nuit, et leur lumière
	# passe sur la côte et sur les épaves.
	_faisceau = Node3D.new()
	_faisceau.name = "Faisceau"
	_feu.add_child(_faisceau)
	var long := float(fiche.get("faisceau_vu_m", 70.0))
	var rayon := ShaderMaterial.new()
	rayon.shader = Shader.new()
	rayon.shader.code = RAYON
	rayon.set_shader_parameter("couleur", couleur)
	rayon.set_shader_parameter("longueur", long)
	rayon.set_shader_parameter("force", float(fiche.get("faisceau_force", 0.5)))
	for cote in 2:
		var axe := Node3D.new()
		axe.rotation = Vector3(-deg_to_rad(float(fiche.get("faisceau_penche_deg", 9.0))), PI * cote, 0.0)
		_faisceau.add_child(axe)
		var spot := SpotLight3D.new()
		spot.light_color = couleur
		spot.light_energy = float(fiche["energie"]) * 2.5
		spot.spot_range = float(fiche["faisceau_m"])
		spot.spot_angle = float(fiche.get("faisceau_angle_deg", 7.0))
		spot.spot_attenuation = 0.6
		axe.add_child(spot)
		var cone := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.bottom_radius = 0.45
		tube.top_radius = long * tan(deg_to_rad(spot.spot_angle))
		tube.height = long
		tube.cap_top = false
		tube.cap_bottom = false
		tube.radial_segments = 24
		cone.mesh = tube
		cone.material_override = rayon
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.rotation.x = -PI / 2.0  # son axe le long du faisceau, l'étroit au feu
		cone.position.z = -long / 2.0
		axe.add_child(cone)
	if maintenant:
		var son := str(fiche.get("son", ""))
		if son != "" and has_node("/root/Sons"):
			get_node("/root/Sons").jouer(son, _feu.global_position)
		_noter("phare : le feu est allumé")


func _process(delta: float) -> void:
	_temps += delta
	if _bougie != null:  # elle tremble, presque finie
		_bougie.light_energy = float(reglages["ecrit"].get("bougie", {}).get("energie", 1.8)) * (0.75 + 0.15 * sin(_temps * 7.3) + 0.1 * sin(_temps * 17.9 + 1.3))
	if is_instance_valid(gardien) and not allume and gardien.est_vivant() \
			and gardien.personnage.obtenir_pv() >= gardien.personnage.obtenir_pv_max():
		var barre := gardien.get_node_or_null("BarreVie") as Node3D  # rien ne dit qu'il se battra
		if barre != null:
			barre.visible = false
	if _faisceau != null:
		_faisceau.rotate_y(TAU * delta / float(reglages["feu"]["tour_s"]))


# --- Les épaves --------------------------------------------------------------------

func _poser_les_epaves() -> void:
	var bois := _matiere(reglages["bois"], reglages.get("matieres", {}).get("bois", []))
	var posees := 0
	for fiche: Dictionary in reglages["epaves"]:
		var epave := _poser_une_epave(fiche, bois, self)
		if epave != null:
			posees += 1
			epave.name = "Epave%d" % posees
	_noter("phare : %d épaves sur %d posées" % [posees, reglages["epaves"].size()])


## Une coque échouée, d'après sa fiche (modele, x, z, cap_deg, long_m, penche_deg,
## enfonce_m), autour de [param repere]. Sans son modèle : une coque en planches.
static func _poser_une_epave(fiche: Dictionary, bois: Material, repere: Node3D) -> Node3D:
	var chemin := str(fiche.get("modele", ""))
	var modele: Variant = load(chemin) if ResourceLoader.exists(chemin) else null
	var coque: Node3D
	if modele is PackedScene:
		coque = (modele as PackedScene).instantiate()
	else:
		coque = Node3D.new()
		var forme := MeshInstance3D.new()
		var boite := PrismMesh.new()
		boite.size = Vector3(3.0, 2.0, 10.0)
		forme.mesh = boite
		forme.rotation.z = PI
		forme.position.y = 1.0
		coque.add_child(forme)
	var porteur := Node3D.new()
	porteur.name = "Epave"
	repere.add_child(porteur)
	porteur.add_child(coque)
	var boite := _boite_de(coque)
	var long := maxf(boite.size.x, boite.size.z)
	if long > 0.01 and float(fiche.get("long_m", 0.0)) > 0.0:  # 0 : le modèle est déjà à l'échelle
		coque.scale = Vector3.ONE * float(fiche["long_m"]) / long
	coque.position = -boite.get_center() * coque.scale.x + Vector3.UP * boite.size.y * coque.scale.x / 2.0
	if fiche.get("repeindre", true):
		for maille in coque.find_children("*", "MeshInstance3D", true, false):
			(maille as MeshInstance3D).material_override = bois
	var place := repere.to_global(Vector3(float(fiche["x"]), 0.0, float(fiche["z"])))
	var sol: Variant = PlaceDeCombat.terrain(repere, Vector3(place.x, 80.0, place.z))
	porteur.global_position = Vector3(place.x, (float(sol) if sol != null else place.y) - float(fiche["enfonce_m"]), place.z)
	porteur.rotation = Vector3(0.0, deg_to_rad(float(fiche["cap_deg"])), deg_to_rad(float(fiche["penche_deg"])))
	return porteur


static func _boite_de(racine: Node3D) -> AABB:
	var boite := AABB()
	var premiere := true
	for maille in racine.find_children("*", "MeshInstance3D", true, false):
		var m := maille as MeshInstance3D
		if m.mesh == null:
			continue
		var la := _vers_racine(racine, m) * m.mesh.get_aabb()
		boite = la if premiere else boite.merge(la)
		premiere = false
	return boite


static func _vers_racine(racine: Node3D, noeud: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = noeud
	while n != null and n != racine:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


# --- Outils -----------------------------------------------------------------------

func _bloc(corps: StaticBody3D, taille: Vector3, centre: Vector3, tour_y: float) -> void:
	_bloc_oriente(corps, taille, Transform3D(Basis(Vector3.UP, tour_y), centre), _pierre)


# Un pan du mur. Avec le modèle, seule sa face du dedans se voit (une peau de 6 cm, où la phrase
# est écrite) : le dehors est celui du modèle. Le pan porte toujours de toute son épaisseur.
func _pan(corps: StaticBody3D, taille: Vector3, centre: Vector3, tour_y: float, radial: Vector3) -> void:
	if _modele == null:
		_bloc(corps, taille, centre, tour_y)
		return
	_bloc_oriente(corps, taille, Transform3D(Basis(Vector3.UP, tour_y), centre), _pierre, true, false)
	var peau := BoxMesh.new()
	peau.size = Vector3(0.06, taille.y, taille.z)
	_ajouter(corps, peau, Transform3D(Basis(Vector3.UP, tour_y), centre - radial * (taille.x - 0.06) / 2.0), _pierre)


## Le phare choisi le 30/12 (tour.modele) : déjà aux mesures du jeu, la porte en +x. Il ne porte
## rien : la tour, la rampe, la dalle et le foyer gardent leurs formes et leurs places.
func _poser_le_modele() -> void:
	var tour: Dictionary = reglages["tour"]
	var chemin := str(tour.get("modele", ""))
	if chemin == "" or not ResourceLoader.exists(chemin):
		_noter("phare : pas de modèle (%s), la tour en formes simples" % chemin.get_file())
		return
	# De près le modèle, de loin sa version légère ; ni l'un ni l'autre ne porte d'ombre : une
	# forme simple la porte pour eux (chaque ombre du ciel redessinait le modèle entier).
	var loin := float(tour.get("loin_m", 45.0))
	_modele = (load(chemin) as PackedScene).instantiate() as Node3D
	_modele.name = "Modele"
	add_child(_modele)
	var triangles := _sans_ombre(_modele, 0.0, loin)
	var de_loin := 0
	var chemin_loin := str(tour.get("modele_loin", ""))
	if ResourceLoader.exists(chemin_loin):
		var leger := (load(chemin_loin) as PackedScene).instantiate() as Node3D
		leger.name = "ModeleLoin"
		add_child(leger)
		de_loin = _sans_ombre(leger, loin, 0.0)
	else:
		_sans_ombre(_modele, 0.0, 0.0)  # sans version légère, le modèle se voit de partout
	var ombre := Node3D.new()
	ombre.name = "OmbreDuModele"
	add_child(ombre)
	var fiche: Dictionary = tour.get("ombre", {})
	var r := float(tour["rayon_m"]) + float(tour["epaisseur_m"]) / 2.0
	for forme: Array in [[r, hauteur, 0.0], [float(fiche.get("lanterne_rayon_m", 1.4)), float(fiche.get("haut_m", 19.5)) - hauteur, hauteur]]:
		var cylindre := CylinderMesh.new()
		cylindre.top_radius = forme[0]
		cylindre.bottom_radius = forme[0]
		cylindre.height = forme[1]
		cylindre.radial_segments = 16
		cylindre.rings = 1
		var vue := MeshInstance3D.new()
		vue.mesh = cylindre
		vue.position.y = float(forme[2]) + float(forme[1]) / 2.0
		vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		ombre.add_child(vue)
	_noter("phare : modèle posé, %s, %d triangles jusqu'à %.0f m, %d au-delà (%s), son ombre en formes simples, en %s" % [
		chemin.get_file(), triangles, loin, de_loin, chemin_loin.get_file(), get_node("/root/Debug").lieu(global_position)])


# Chaque maille de [param racine] : sans ombre, vue de [param de] à [param a] mètres (0 : sans
# limite). Rend ses triangles.
func _sans_ombre(racine: Node3D, de: float, a: float) -> int:
	var triangles := 0
	for maille: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		maille.visibility_range_begin = de
		maille.visibility_range_begin_margin = 4.0 if de > 0.0 else 0.0
		maille.visibility_range_end = a
		maille.visibility_range_end_margin = 4.0 if a > 0.0 else 0.0
		triangles += maille.mesh.get_faces().size() / 3
	return triangles


# La bougie du dedans ne compte pas le modèle dans son ombre : il est dehors, et ses triangles
# se compteraient six fois de plus à chaque image (le mur du jeu, dedans, garde l'ombre du gardien).
func _hors_de_l_ombre_de_la_bougie() -> void:
	if _modele == null or _bougie == null:
		return
	for nom: String in ["Modele", "ModeleLoin", "OmbreDuModele"]:
		var racine := get_node_or_null(nom)
		if racine == null:
			continue
		for maille: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
			maille.layers |= CALQUE_MODELE
	_bougie.shadow_caster_mask &= ~CALQUE_MODELE


## [param choc] faux : l'image seule. [param vu] faux : le choc seul.
func _bloc_oriente(corps: StaticBody3D, taille: Vector3, ou: Transform3D, matiere: Material, choc := true, vu := true) -> void:
	if choc:
		var forme := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		boite.size = taille
		forme.shape = boite
		forme.transform = ou
		corps.add_child(forme)
	if not vu:
		return
	var cube := BoxMesh.new()
	cube.size = taille
	_ajouter(corps, cube, ou, matiere)


# Chaque bloc va dans le maillage de son corps et de sa matière ; _reunir les pose. Les
# matières sont posées sur le monde (triplanaire) : réunies, les pièces ont la même image.
func _ajouter(corps: StaticBody3D, maillage: Mesh, ou: Transform3D, matiere: Material, nom := "Vue") -> void:
	var par_matiere: Dictionary = _a_reunir.get_or_add(corps, {})
	if not par_matiere.has(matiere):
		var trace := SurfaceTool.new()
		trace.begin(Mesh.PRIMITIVE_TRIANGLES)
		par_matiere[matiere] = [trace, nom, 0]
	var tas: Array = par_matiere[matiere]
	# Les boîtes de Godot ont une liste d'indices, les maillages tracés ici n'en ont pas : ajoutés
	# tels quels à des boîtes, leurs points sont là mais aucun triangle ne les prend, rien ne se voit.
	if maillage is ArrayMesh and maillage.surface_get_array_index_len(0) == 0:
		var indexe := SurfaceTool.new()
		indexe.create_from(maillage, 0)
		indexe.index()
		maillage = indexe.commit()
	(tas[0] as SurfaceTool).append_from(maillage, 0, ou)
	tas[2] = int(tas[2]) + 1


## Un dessin par corps et par matière, au lieu d'un par bloc : la tour, la rampe, son
## parapet et son rebord passent de près de deux cents dessins à quatre. Les formes qui
## arrêtent le héros ne changent pas. Rend (pièces, dessins).
func _reunir() -> Vector2i:
	var compte := Vector2i.ZERO
	for corps: StaticBody3D in _a_reunir:
		var par_matiere: Dictionary = _a_reunir[corps]
		for matiere: Material in par_matiere:
			var tas: Array = par_matiere[matiere]
			var vue := MeshInstance3D.new()
			vue.name = tas[1]
			vue.mesh = (tas[0] as SurfaceTool).commit()
			vue.material_override = matiere
			corps.add_child(vue, true)
			compte += Vector2i(int(tas[2]), 1)
	_a_reunir.clear()
	return compte


## [param images] : [texture, relief, échelle], posées sur le monde (triplanaire) : sans
## UV, une forme simple garde la taille du grain.
static func _matiere(teinte: Array, images: Array = []) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(teinte[0], teinte[1], teinte[2])
	m.roughness = 1.0
	if images.size() >= 1 and ResourceLoader.exists(str(images[0])):
		m.albedo_texture = load(str(images[0]))
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var echelle := float(images[2]) if images.size() >= 3 else 0.5
		m.uv1_scale = Vector3.ONE * echelle
		if images.size() >= 2 and ResourceLoader.exists(str(images[1])):
			m.normal_enabled = true
			m.normal_texture = load(str(images[1]))
	return m


func _memoire():
	return get_node("/root/Joueur").histoire


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)
