extends Node3D
## =============================================================================
## nuit.gd — Le grand siège : une nuit à tenir
## =============================================================================
## L'attente (se préparer), les échelles (courir d'un poste à l'autre), le bélier (tenir la
## porte) sont ici ; le mur qui tombe, le repli et l'aube, dans suite.gd. Le héros va où il veut :
## on ne tient pas tout, on choisit ce qu'on perd. Tomber, à n'importe quel moment, est la mort de
## toutes les cartes : la partie est perdue, et la nuit avec elle. La porte de la grande salle
## enfoncée tue aussi. La nuit est gagnée si l'un et l'autre tiennent jusqu'à l'aube.
##
## Deux façons d'y venir. Du menu ou par « /lieu siege », c'est un essai : une partie à part, qui ne
## touche jamais la vraie. Le vrai siège (Sauvegarde.partir_en_visite()) se joue avec le héros du
## joueur : ce qu'il gagne revient avec lui, et sa mort est la vraie.
##
## À l'écran, l'état de cette porte et ce qu'on y joue (etat_de_la_porte.gd), et l'heure de la nuit
## (heure_de_la_nuit.gd). Pour le reste, les feux, les cors et la cadence disent où aller.
## Réglages : data/mondes/grand_siege/nuit.json. Trace : « [siege] » dans le journal.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Armee := preload("res://scripts/grand_siege/armee.gd")
const Ciel := preload("res://scripts/grand_siege/ciel.gd")
const Tenue := preload("res://scripts/grand_siege/tenue.gd")
const ToursDeFrappe := preload("res://scripts/tours_de_frappe.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Poste := preload("res://scripts/grand_siege/poste.gd")
const Porte := preload("res://scripts/grand_siege/porte.gd")
const Belier := preload("res://scripts/grand_siege/belier.gd")
const Preparatifs := preload("res://scripts/grand_siege/preparatifs.gd")
const Effort := preload("res://scripts/grand_siege/effort.gd")
const Defenseur := preload("res://scripts/grand_siege/defenseur.gd")
const Suite := preload("res://scripts/grand_siege/suite.gd")
const Traces := preload("res://scripts/grand_siege/traces.gd")
const Charge := preload("res://scripts/grand_siege/charge.gd")
const Flot := preload("res://scripts/grand_siege/flot.gd")
const Fleches := preload("res://scripts/grand_siege/fleches.gd")
const Archer := preload("res://scripts/grand_siege/archer.gd")
const Coffre := preload("res://scripts/grand_siege/coffre_de_l_aube.gd")
const EtatDeLaPorte := preload("res://scripts/grand_siege/etat_de_la_porte.gd")
const HeureDeLaNuit := preload("res://scripts/grand_siege/heure_de_la_nuit.gd")
const Calques := preload("res://scripts/calques.gd")
const Mission := preload("res://scripts/mission.gd")
const Apparition := preload("res://scripts/apparition.gd")
const FouleMortelle := preload("res://scripts/grand_siege/foule_mortelle.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const POTERNE := preload("res://scenes/porte_battante.tscn")
const Monde := preload("res://scripts/monde/monde.gd")
const Cartes := preload("res://scripts/cartes.gd")
const SOL := preload("res://scripts/grand_siege/sol.gdshader")
const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/nuit.json"
const MONDE := "grand_siege"
const POTERNE_OU := Vector3(24, 0, -1.3)
const CLE_POTERNE := "la poterne du Verrou"
const GROUPE := &"grand_siege"

enum Acte { ATTENTE, ECHELLES, BELIER, MINE, REPLI, AUBE, PERDU }

## Vrai : une nuit d'essai (découverte guidée, film), quoi qu'il arrive aucune partie n'est perdue.
## À mettre avant d'ouvrir la carte ; « --siege-sans-perte » fait pareil. Vaut jusqu'à la fermeture du jeu.
static var sans_perte := OS.get_cmdline_user_args().has("--siege-sans-perte")

signal acte_change(acte: Acte)
## Vrai : l'aube est là. Faux : la grande salle est prise.
signal finie(tenu: bool)

var _bilan := {}          # {qui : [coups, tués]} depuis la dernière ligne (compter_un_coup)
var _bilan_dans := 0.0
var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
var heure := 0.0
var acte := Acte.ATTENTE
var armee: Node3D
var ciel: Node3D
var _en_memoire: Array[Resource] = []  # les modèles des ennemis, chargés une fois
var porte: Node3D
var belier: Node3D
var preparatifs: Node3D
var effort: Node
var poterne: Node3D
var postes: Array[Node3D] = []
var defenseurs: Array[Node3D] = []
## Les hommes qui restent en réserve pour remonter aux postes (« renforts » dans nuit.json).
var renforts := 0
var _renfort_dans := 0.0
## Ce qui s'est passé depuis le début de la nuit, avec l'heure : de quoi comprendre une défaite.
var histoire: PackedStringArray = []
var flot: Node3D         # ceux qui entrent, et la foule simple
var fleches: Node3D      # celles de nos archers
var suite: Node3D
var charge: Node3D
var coffre: Node3D       # la récompense, seulement si la nuit est tenue
var traces: Node3D
var forteresse: Node3D
var hasard := RandomNumberGenerator.new()
## La brute du bélier est morte au moins une fois : la mine prend du retard.
var brute_abattue := false
var sol := ShaderMaterial.new()
## Combien d'ennemis dans la place au plus à la fois, vrais et simples, depuis le début : lu par les tests.
var plus_grand_nombre := 0

var _vif: Node3D                      # tout ce qui repart de zéro avec la nuit
var _vivants: Array[CharacterBody3D] = []
var _cadence := 0.0
var _coups_de_cadence := 0
var _coup_age := 99.0
var _attente_echelle := 0.0
var _dernier := -1
var _belier_dans := 0.0
var _heros_debout := true
var _tours: ToursDeFrappe     # qui a le droit de frapper le héros, et quand
var _dehors := 0.0
var _poterne_ouverte := false
var _suite_dans := 0.0
var _voile: ColorRect
var etat_porte: CanvasLayer
var horloge: CanvasLayer      # l'heure de la nuit, à l'écran
var _annonces := 0            # combien de phrases sur l'aube ont été dites
var _pour_essayer := false    # partie d'un bouton d'essai : elle ne coûte rien
var _marque_dans := 0.0       # secondes avant de revoir si quitter compte comme une mort
var _image_de_bruit: NoiseTexture2D


func _init() -> void:
	name = "GrandSiege"


func _ready() -> void:
	add_to_group(GROUPE)
	forteresse = Forteresse.new()
	add_child(forteresse)
	armee = Armee.new()
	armee.reglages = reglages["armee"]
	add_child(armee)
	var relief := Monde.image(MONDE, "relief.exr")
	relief.convert(Image.FORMAT_RH)  # une image à 32 bits ne se lisse pas partout
	var x := []
	for p: Dictionary in reglages["postes"]:
		x.append(float(p["x"]))
	armee.batir(ImageTexture.create_from_image(relief), Vector3(x[0], x[1], x[2]), float(reglages["belier"]["x"]))
	armee.frappe.connect(func() -> void: _coup_age = 0.0)
	effort = Effort.new()
	add_child(effort)
	_voiler()
	etat_porte = EtatDeLaPorte.new()
	add_child(etat_porte)
	horloge = HeureDeLaNuit.new()
	add_child(horloge)
	_installer()


## Le ciel, la pluie et la lune. À part : une image ou un test peut s'en passer.
func assombrir(monde: WorldEnvironment, soleil: DirectionalLight3D) -> void:
	ciel = Ciel.new()
	ciel.bruit = bruit()
	ciel.exposition = Vector2(reglages["lumiere"]["exposition"], reglages["lumiere"]["exposition_a_l_aube"])
	ciel.son_pluie = reglages["sons"].get("pluie", "")
	ciel.son_tonnerre = reglages["sons"].get("tonnerre", "")
	# À l'abri : la grande salle, et le passage de la porte.
	ciel.toits.append(AABB(Vector3(-10, 0, 80), Vector3(20, 17, 34)))
	ciel.toits.append(AABB(Vector3(10, 0, -5.2), Vector3(4, 5, 7.4)))
	add_child(ciel)
	ciel.assombrir(monde, soleil)
	_prechauffer()


# Une matière se compile à son premier dessin : sans cela, le premier ennemi de chaque sorte
# donnerait une saccade en haut de son échelle. Même recette que prechauffage_evenement.gd :
# leurs modèles, minuscules, sont dessinés quelques images sous le sol, devant la caméra.
func _prechauffer() -> void:
	var sortes := {reglages["belier"]["brute"]["pnj"]: true, suite.fiche_du_seigneur()["pnj"]: true}
	for ligne: Dictionary in reglages["grimpeurs"]:
		sortes.merge(ligne["ennemis"])
	var chemins := {}
	for id: String in sortes:
		var fiche := Catalogue.obtenir_pnj(id)
		var scene: String = fiche.get("scene", "")
		_en_memoire.append(load(scene if scene != "" else Apparition.ORDINAIRE))  # leur scène et ses scripts
		chemins[fiche.get("modele", "")] = true
		chemins[fiche.get("attaque", {}).get("modele", "")] = true
		for objet: Dictionary in fiche.get("equipement", []):
			chemins[objet["modele"]] = true
	chemins.erase("")
	var temoins := Node3D.new()
	temoins.name = "Prechauffage"
	temoins.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(temoins)
	for vue: Node3D in charge.temoins():
		temoins.add_child(vue)
	for chemin: String in chemins:
		var modele: Resource = load(chemin)
		_en_memoire.append(modele)
		if modele is PackedScene:
			var temoin: Node = modele.instantiate()
			temoins.add_child(temoin)
			if temoin is Node3D:
				temoin.scale = Vector3.ONE * 0.05
	for i in 15:
		await get_tree().process_frame
		if not is_inside_tree():
			return  # la carte s'est fermée entre-temps
		var camera := get_viewport().get_camera_3d()
		var lui := heros()
		if camera != null and lui != null:
			var ou := camera.global_position - camera.global_basis.z * 40.0
			ou.y = minf(ou.y, lui.global_position.y - 8.0)
			temoins.global_position = ou
	temoins.queue_free()


## La matière mouillée du terrain (terrain_monde.gd) : ses flaques sautent avec la cadence.
func habiller_le_sol(terrain: Node3D) -> void:
	if sol.shader == null:
		sol.shader = SOL
		sol.set_shader_parameter("matieres", ImageTexture.create_from_image(Monde.image(MONDE, "matieres.png")))
		sol.set_shader_parameter("terre", load("res://assets/grand_siege/matieres/boue.webp"))
		sol.set_shader_parameter("terre_relief", load("res://assets/grand_siege/matieres/boue_relief.webp"))
		sol.set_shader_parameter("roche", load("res://assets/grand_siege/matieres/falaise.webp"))
		sol.set_shader_parameter("roche_relief", load("res://assets/grand_siege/matieres/falaise_relief.webp"))
		sol.set_shader_parameter("dalles", load("res://assets/chateau_nord/pierre.webp"))
		sol.set_shader_parameter("dalles_relief", load("res://assets/chateau_nord/pierre_relief.webp"))
		sol.set_shader_parameter("bruit", bruit())
	terrain.habiller(sol)


## Le bruit de tout le siège : le ciel, les flaques, les fumées.
func bruit() -> Texture2D:
	if _image_de_bruit == null:
		var hasards := FastNoiseLite.new()
		hasards.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		hasards.frequency = 0.012
		hasards.fractal_octaves = 4
		_image_de_bruit = NoiseTexture2D.new()
		_image_de_bruit.width = 512
		_image_de_bruit.height = 512
		_image_de_bruit.seamless = true
		_image_de_bruit.generate_mipmaps = true
		_image_de_bruit.noise = hasards
	return _image_de_bruit


## Le sol tremble une fois sous leurs sabots : les flaques sautent.
func trembler() -> void:
	_coup_age = 0.0


## La hauteur du terrain, en mètres.
func hauteur(x: float, z: float) -> float:
	return Monde.hauteur(MONDE, x, z)


# --- Une nuit neuve --------------------------------------------------------------------

func _installer() -> void:
	var coups: Dictionary = reglages["coups"]
	_tours = ToursDeFrappe.new(coups["tours_s"], float(coups["entre_gros_coups_s"]), float(coups["entre_parades_s"]))
	var graine := int(reglages["graine"])
	if graine != 0:
		hasard.seed = graine
	else:
		hasard.randomize()
	_vif = Node3D.new()
	_vif.name = "Vif"
	add_child(_vif)
	postes.clear()
	for k in reglages["postes"].size():
		var poste := Poste.new()
		poste.nuit = self
		poste.rang = k
		poste.fiche = reglages["postes"][k]
		poste.position = Vector3(float(poste.fiche["x"]), 9.0, 0.0)
		poste.pris.connect(_un_poste_de_moins)
		_vif.add_child(poste)
		postes.append(poste)
	porte = Porte.new()
	porte.nuit = self
	porte.position = Vector3(float(reglages["belier"]["x"]), 0.0, float(reglages["porte"]["z"]))
	porte.tombee.connect(_ouvrir_a_l_armee)
	_vif.add_child(porte)
	belier = Belier.new()
	belier.nuit = self
	belier.parti.connect(func(_vaincu: bool) -> void: _belier_dans = float(reglages["belier"]["apres_perte_s"]))
	_vif.add_child(belier)
	flot = Flot.new()
	flot.nuit = self
	_vif.add_child(flot)
	fleches = Fleches.new()
	_vif.add_child(fleches)
	suite = Suite.new()
	suite.nuit = self
	_vif.add_child(suite)
	coffre = null
	charge = Charge.new()
	charge.nuit = self
	_vif.add_child(charge)
	traces = Traces.new()
	traces.nuit = self
	_vif.add_child(traces)
	_poster_les_defenseurs()
	poterne = POTERNE.instantiate()
	poterne.ouverture = Vector2(1.7, 2.35)
	poterne.battant = Forteresse.maille("poterne_battant")
	poterne.epaisseur = 1.0
	poterne.position = POTERNE_OU
	poterne.rotation_degrees.y = 180.0
	_vif.add_child(poterne)
	var foule := FouleMortelle.new()
	foule.nuit = self
	_vif.add_child(foule)
	preparatifs = Preparatifs.new()
	preparatifs.nuit = self
	_vif.add_child(preparatifs)
	heure = 0.0
	_cadence = 0.0
	_coups_de_cadence = 0
	_attente_echelle = 0.0
	_dernier = -1
	_belier_dans = 0.0
	_dehors = 0.0
	_poterne_ouverte = false
	brute_abattue = false
	_annonces = 0
	_dire_si_c_est_un_essai()
	armee.remettre()
	_fixer_le_retour()
	_passer(Acte.ATTENTE)
	etat_porte.montrer(1.0)
	etat_porte.dire(ce_qu_on_joue())
	noter("la nuit commence : %d soldats au loin" % armee.soldats)


func _poster_les_defenseurs() -> void:
	defenseurs.clear()
	var regles: Dictionary = reglages["defenseurs"]
	for poste in postes:
		for p: Array in regles["places"]:
			_poster(Defenseur.new(), poste, poste.position + Vector3(p[0], p[1], p[2]))
		for p: Array in regles["archers"]:
			var archer := Archer.new()
			var x: float = regles["second_mur"]["x"][defenseurs.filter(func(h: Node3D) -> bool: return h is Archer).size()]
			archer.au_second_mur = Vector3(x, regles["second_mur"]["y"], regles["second_mur"]["z"])
			_poster(archer, poste, poste.position + Vector3(p[0], p[1], p[2]))
	for p: Array in regles["porte"]:  # derrière la grande porte, dans la cour basse
		var garde := Defenseur.new()
		garde.a_la_porte = true
		_poster(garde, null, Vector3(p[0], p[1], p[2]))
	for p: Array in regles["reserve"]:  # devant la salle, dès le début : la dernière ligne
		var homme := Defenseur.new()
		homme.de_reserve = true
		_poster(homme, null, Vector3(p[0], p[1], p[2]))
	renforts = int(regles["renforts"]["nombre"])
	_renfort_dans = float(regles["renforts"]["releve_s"])


## Quand un poste s'éclaircit, un homme de la réserve monte prendre la place d'un tombé, toutes
## les « releve_s » au plus ; la réserve a « nombre » hommes, pas un de plus. Le mur tombé,
## personne ne monte plus.
func _envoyer_les_renforts(delta: float) -> void:
	_renfort_dans -= delta
	if _renfort_dans > 0.0 or renforts <= 0 or suite.mur_tombe:
		return
	var regles: Dictionary = reglages["defenseurs"]["renforts"]
	var vise: Node3D = null
	var tombe: Node3D = null
	var moins := 0
	for poste in postes:
		if poste.est_pris:
			continue
		var a_terre: Array = poste.defenseurs.filter(func(h: Node3D) -> bool: return not h.debout() and not h.has_meta("remplace"))
		if a_terre.size() > moins:
			moins = a_terre.size()
			vise = poste
			tombe = a_terre[0]
	if vise == null:
		return
	_renfort_dans = float(regles["releve_s"])
	renforts -= 1
	tombe.set_meta("remplace", true)
	var de: Array = regles["de"]
	var homme := Defenseur.new()
	_poster(homme, vise, Vector3(de[0], de[1], de[2]))
	homme.monter_a(tombe.place + Vector3(0.6, 0, 0))
	noter("un renfort monte de la salle vers %s : il y a %d des nôtres à terre ; %d restent en réserve" % [vise.fiche["nom"], moins, renforts])
	if renforts == 0:
		noter("plus de renfort : la réserve est vide")


func _poster(homme: Node3D, poste: Node3D, place: Vector3) -> void:
	var regles: Dictionary = reglages["defenseurs"]
	var salle: Array = regles["salle"]
	var rang := defenseurs.size()
	var file := int(regles["salle_de_front"])
	homme.nuit = self
	homme.poste = poste
	homme.place = place
	homme.a_la_salle = Vector3(salle[0] + (rang % file - (file - 1) / 2.0) * float(regles["salle_ecart_m"]), salle[1], salle[2] - (rang / file) * 1.5)
	_vif.add_child(homme)
	if poste != null:
		poste.defenseurs.append(homme)
	defenseurs.append(homme)


## Tous ceux qui sont debout lèvent leur feu et regardent là-bas.
func alerter(ou: Vector3) -> void:
	for homme in defenseurs:
		homme.alerter(ou)


func _ranger() -> void:
	effort.couper("la nuit recommence")
	for ennemi in vivants():
		ennemi.queue_free()
	_vivants.clear()
	Navigation.pour(self).fermer_passage(CLE_POTERNE)
	Navigation.pour(self).fermer_passage(Porte.CLE_CHEMIN)
	var barree: bool = preparatifs.fait("barricade")
	_vif.free()
	if barree:
		Navigation.refaire(self)  # la barricade n'est plus là : la cour se retraverse


## « /nuit belier » : la nuit repart de ce moment, pour l'essayer (nuit.json, « moments »).
func aller_au_moment(mots: PackedStringArray) -> String:
	if get_node("/root/Sauvegarde").en_visite():
		return _refus_de_l_histoire(" ".join(mots).to_lower())
	var moments: Dictionary = reglages["moments"]
	var nom := " ".join(mots).to_lower()
	if nom.is_valid_float() and float(nom) >= 0.0:
		return _repartir(nom + " min", _moment_a(float(nom) * 60.0))
	if not moments.has(nom):
		return "La nuit a ces moments : %s. Ou une minute : /nuit 11" % ", ".join(moments.keys())
	return _repartir(nom, moments[nom])


# La nuit de l'histoire compte : elle ne repart pas d'un moment. Pourquoi, et où l'essayer.
func _refus_de_l_histoire(nom: String) -> String:
	noter("moment « %s » refusé : c'est la nuit de l'histoire" % nom)
	return "Pas pendant le siège de l'histoire : cette nuit compte. Une fois finie, choisis « %s » sur l'écran d'accueil pour essayer ce moment." % Cartes.CARTES[MONDE]["nom"]


# Une minute de la nuit : la place du héros et l'acte sont ceux du moment d'avant.
func _moment_a(voulue: float) -> Dictionary:
	var avant := {}
	for m: Dictionary in reglages["moments"].values():
		if not m.get("a_part", false) and float(m["heure"]) <= voulue and (avant.is_empty() or float(m["heure"]) >= float(avant["heure"])):
			avant = m
	var acte_d_alors: int = Acte.ECHELLES if int(avant["acte"]) == Acte.ATTENTE and voulue >= float(reglages["attente"]["duree_s"]) else int(avant["acte"])
	return {"acte": acte_d_alors, "ou": avant["ou"], "heure": minf(voulue, float(reglages["suite"]["aube_s"]) - 1.0)}


func _repartir(nom: String, m: Dictionary) -> String:
	if get_tree().get_first_node_in_group("retour_au_spawn").en_cours():
		return "Attends d'être relevé"
	_pour_essayer = true
	recommencer()
	heure = float(m["heure"])
	_passer(int(m["acte"]) as Acte)
	if acte != Acte.ATTENTE:
		armee.front = float(reglages["armee"]["assaut_m"]) + 1.0
		armee.avancer(float(reglages["armee"]["assaut_m"]), 1.0)
		etat_porte.dire("")
	_annonces = _annonces_dues()  # celles d'avant sont passées
	if m.has("belier_avance_s"):
		_passer(Acte.BELIER)
		belier.venir(float(m["belier_avance_s"]))
	if m.has("chef_part"):
		suite.chef_entame = float(m["chef_part"])
	if m.get("herse_baissee", false):
		suite.ouvrir_sur_la_herse()
	if m.has("armee_m"):
		armee.front = float(m["armee_m"])
		armee.avancer(armee.front, 1.0)
	var lui := heros()
	lui.global_position = Vector3(m["ou"][0], m["ou"][1], m["ou"][2])
	lui.velocity = Vector3.ZERO
	lui.reset_physics_interpolation()
	noter("essai : la nuit repart à « %s »" % nom)
	return "La nuit repart : %s" % nom


## Une nuit d'essai reste un essai jusqu'à ce que la carte soit rouverte.
func recommencer() -> void:
	histoire.clear()
	_ranger()
	if ciel != null:
		ciel.aube(0.0)
		ciel.palir(0.0)
		ciel.percer(0.0)
		ciel.tarir(0.0)
		sol.set_shader_parameter("reflet", Color(0.34, 0.42, 0.52))
		armee.eclairer(0.0)
	_installer()
	var lui := heros()
	if lui != null:
		var ou: Array = reglages["depart"]
		lui.global_position = Vector3(ou[0], ou[1], ou[2])
		lui.velocity = Vector3.ZERO
		lui.reset_physics_interpolation()
		if not get_node("/root/Sauvegarde").en_visite():
			Tenue.remplir(get_node("/root/Joueur"), reglages["heros"])
		get_node("/root/Joueur").personnage.restaurer_tout()


# --- Ce que les autres demandent -------------------------------------------------------

func attente() -> bool:
	return acte == Acte.ATTENTE


func en_cours() -> bool:
	return acte < Acte.AUBE


# Où commence une partie neuve, et où le héros se relève dans un essai (retour_au_spawn.gd).
func _fixer_le_retour() -> void:
	var lui := heros()
	var point := lui.get_parent().get_node_or_null("SpawnPoint") as Node3D if lui != null else null
	if point != null:
		var ou: Array = reglages["depart"]
		point.global_position = Vector3(ou[0], ou[1], ou[2])


func postes_pris() -> int:
	return postes.filter(func(p: Node3D) -> bool: return p.est_pris).size()


func belier_la() -> bool:
	return belier.la()


func vivants() -> Array[CharacterBody3D]:
	_vivants.assign(_vivants.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant()))
	return _vivants


## [param ennemi] est-il un soldat du rang ? Ni une brute, ni leur chef.
func est_un_soldat(ennemi: Node) -> bool:
	return ennemi.has_meta("soldat")


## Il n'est pas mort, il quitte seulement les vrais ennemis (flot.gd).
func oublier(ennemi: CharacterBody3D) -> void:
	_vivants.erase(ennemi)


## Une place est gardée pour la brute qui monte avec le bélier, et pour le seigneur des morts.
## Celle de la herse a la sienne à part (herse.gd).
func place_libre() -> bool:
	var gardee := 1 if belier.etat == belier.Etat.MONTE or suite.attend_le_seigneur() else 0
	return vivants().size() + gardee < int(reglages["debout_max"])


func noter(message: String) -> void:
	var ligne := "%d:%02d %s" % [int(heure) / 60, int(heure) % 60, message]
	histoire.append(ligne)
	get_node("/root/Debug").noter("siege", ligne)


func son(nom: String, ou: Variant = null) -> void:
	var evenement: String = reglages["sons"].get(nom, "")
	var sons := get_node_or_null("/root/Sons")
	# Un son provisoire n'existe que là où sa couche est allumée : ailleurs, rien.
	if evenement != "" and sons != null and sons.evenements.has(evenement):
		sons.jouer(evenement, ou)


func creer(id: String, ou: Vector3, origine: String) -> CharacterBody3D:
	var ennemi := Apparition.creer(id)
	ennemi.position = ou
	ennemi.set_meta("poste_bulle", true)  # il ne réapparaît pas (ennemi.gd)
	ennemi.set_meta("origine", "grand siège, %s" % origine)
	_vif.add_child(ennemi)
	ennemi.tours = _tours
	ennemi.coup_final = _coup_ordinaire
	_vivants.append(ennemi)
	plus_grand_nombre = maxi(plus_grand_nombre, flot.nombre())
	return ennemi


# Un héros mort ne revient pas dans la nuit. Ce que coûte sa mort est écrit une seule fois,
# pour toutes les cartes : sauvegarde.gd, perdre_la_partie().
func _surveiller_le_heros() -> void:
	var debout: bool = get_node("/root/Joueur").personnage.est_vivant()
	if debout == _heros_debout:
		return
	_heros_debout = debout
	if not debout:
		perdre("le héros est tombé")


# Vrai de sa chute jusqu'à ce qu'il soit relevé.
func _au_sol() -> bool:
	var lui := heros()
	return lui != null and lui.has_node("RetourAuSpawn") and lui.get_node("RetourAuSpawn").en_cours()


# Quitter pendant l'assaut, c'est mourir, comme au combat final : la partie porte la marque tant
# qu'on peut perdre. Un plantage ne coûte rien (sauvegarde.gd, quitte_expres()).
func _tenir_la_marque(delta: float) -> void:
	_marque_dans -= delta
	if _marque_dans > 0.0:
		return
	_marque_dans = 0.5
	var sauvegarde := get_node("/root/Sauvegarde")
	if sauvegarde.mort_en_quittant and get_tree().get_first_node_in_group("prechauffage") == null:
		sauvegarde.mort_en_quittant = false
		etat_porte.dire(reglages["la_mort"]["phrase_quitte"])
	var risque: bool = en_cours() and not attente() and _heros_debout and not _sans_risque()
	if sauvegarde.quitter_tue == risque:
		return
	sauvegarde.quitter_tue = risque
	sauvegarde.demander_sauvegarde()
	noter("quitter le jeu %s" % ("compte maintenant comme une mort" if risque else "ne coûte plus rien"))


# Un essai, /immortel, ou la case « Invincible » de F1.
func _sans_risque() -> bool:
	var lui := heros()
	return not vraie_mort() or get_node("/root/Joueur").personnage.immortel \
		or lui != null and lui.has_node("StatsVitales") and lui.get_node("StatsVitales").invincible


# Le groupe « mort_gratuite » dit à la sauvegarde que mourir ne fait rien perdre.
func _dire_si_c_est_un_essai() -> void:
	if not vraie_mort():
		add_to_group("mort_gratuite")
	elif is_in_group("mort_gratuite"):
		remove_from_group("mort_gratuite")


# Ce que retire un coup ordinaire au héros équipé comme prévu : une erreur se paie, sans tuer.
# Les gros coups, annoncés, ont leur part dans la fiche de l'ennemi (« geste_annonce »).
func _coup_ordinaire(ennemi: CharacterBody3D) -> int:
	var part: float = float(reglages["coups"]["ordinaire_part"]) * ennemi.force
	return roundi(get_node("/root/Joueur").personnage.pv_max_sans_equipement() * RegleDegats.avant_armure(part, ennemi.rarete_de_reference()))


## Un soldat de l'armée, tiré au sort parmi ceux de l'heure, avec leur force (« grimpeurs »).
func creer_un_soldat(ou: Vector3, origine: String) -> CharacterBody3D:
	var ligne: Dictionary = reglages["grimpeurs"][0]
	for l: Dictionary in reglages["grimpeurs"]:
		if heure >= float(l["des_s"]):
			ligne = l
	var tous: Array[String] = []
	for id: String in ligne["ennemis"]:
		for i in int(ligne["ennemis"][id]):
			tous.append(id)
	var soldat := creer(tous[hasard.randi() % tous.size()], ou, origine)
	soldat.renforcer(float(ligne["vie"]), float(ligne["degats"]))
	soldat.set_meta("soldat", true)
	return soldat


## Il a pris pied sur le mur : il s'en prend au feu du poste, puis à ce qui reste à prendre.
func envoyer(ennemi: CharacterBody3D, poste: Node3D) -> void:
	var but: Node3D = poste.but() if poste != null and not poste.est_pris else _suivante(ennemi)
	var mission := Mission.donner(ennemi, but, {"repere_m": float(reglages["repere_m"]), "serre_m": 1.0, "degats": float(reglages["flot"]["degats"])})
	mission.suivante = _suivante
	mission.peut_poursuivre = _peut_poursuivre
	# Ils se traversent, comme ailleurs (ennemi.gd) : « serre_m » les tient écartés, et une foule serrée à la
	# brèche ou à la herse ne coûte plus ses chocs à la physique (0,3 ms par ennemi et par image).
	ennemi.collision_mask &= ~Calques.PERSONNAGES


var _contre_lui_des := 0.0   # l'heure où un de plus peut s'en prendre au héros


## Peu à la fois contre le héros (« contre_le_heros_max »), et un de plus toutes les « contre_le_heros_s » : les autres montent, entrent et
## frappent nos soldats et nos portes. Celui que le héros frappe se retourne quand même.
func _peut_poursuivre(ennemi: CharacterBody3D) -> bool:
	var contre := 0
	for e: CharacterBody3D in vivants():
		if e != ennemi and e.is_physics_processing() and (e.marche == null or e.marche.has_method("en_poursuite") and e.marche.en_poursuite()):
			contre += 1
	if contre < int(reglages["contre_le_heros_max"]):
		# Un de plus à la fois, pas tous d'un coup : celui qu'il abat n'est pas remplacé dans la seconde.
		if heure < _contre_lui_des and heure > _contre_lui_des - float(reglages["contre_le_heros_s"]):
			return false
		_contre_lui_des = heure + float(reglages["contre_le_heros_s"])
		return true
	if not ennemi.has_meta("laisse_le_heros"):  # une fois chacun
		ennemi.set_meta("laisse_le_heros", true)
		noter("%s laisse le héros aux autres : %d s'en prennent déjà à lui" % [get_node("/root/Debug").id_de(ennemi), contre])
	return false


func _suivante(ennemi: Node3D) -> Node3D:
	return but_de(ennemi.global_position)


## Ce qu'un ennemi doit prendre, de l'endroit où il est.
func but_de(ici: Vector3) -> Node3D:
	for poste in postes:  # encore sur le mur : il finit d'abord ce poste
		if acte < Acte.MINE and not poste.est_pris and ici.distance_to(poste.global_position) < 9.0:
			return poste.but()
	var garde := _garde_de_la_porte(ici)
	if garde != null:
		return garde.cible
	if not porte.est_tombee() and acte < Acte.MINE:
		return porte.cible
	return suite.but_de(ici)


# Dans la cour basse, le plus proche de ceux qui gardent la grande porte, à moins de 9 m, s'il
# n'a pas déjà trois ennemis sur lui : on le tue avant de passer.
func _garde_de_la_porte(ici: Vector3) -> Node3D:
	if ici.z < porte.global_position.z and not porte.est_tombee():
		return null  # dehors, la porte fermée entre eux
	var choisi: Node3D = null
	var loin := 9.0
	for homme: Node3D in defenseurs:
		if homme.a_la_porte and homme.etat == homme.Etat.DEBOUT and homme.cible.est_debout() and ici.y < 3.0:
			var a := homme.global_position.distance_to(ici)
			if a < loin and flot.pres_de(homme.global_position, 1.9) < 3:
				loin = a
				choisi = homme
	return choisi


# --- Le déroulement --------------------------------------------------------------------

func _passer(nouvel: Acte) -> void:
	acte = nouvel
	horloge.visible = acte != Acte.PERDU
	acte_change.emit(acte)


## Un des nôtres blesse un vrai ennemi. S'il l'abat, le corps ne laisse rien à fouiller : ce que les nôtres
## tuent n'est pas au héros, et leurs signes cachaient la bataille sur le rempart (choix provisoire).
func blesser(ennemi: CharacterBody3D, montant: int, de: String, avec: String) -> void:
	ennemi.set_meta(&"sans_butin", true)
	Mission.blesser(ennemi, montant, de, avec)
	if ennemi.est_vivant():
		ennemi.remove_meta(&"sans_butin")


## Un coup des nôtres (defenseur.gd, archer.gd), ou un des nôtres à terre : compté pour la
## ligne du journal qui dit, toutes les « bilan_s », ce qu'ils ont fait.
func compter_un_coup(qui: String, tue: bool) -> void:
	var compte: Array = _bilan.get(qui, [0, 0])
	compte[0] += 1
	if tue:
		compte[1] += 1
	_bilan[qui] = compte


func _dire_le_bilan(delta: float) -> void:
	_bilan_dans -= delta
	if _bilan_dans > 0.0:
		return
	_bilan_dans = float(reglages["defenseurs"]["bilan_s"])
	if _bilan.is_empty():
		return
	var parts: Array[String] = []
	for qui: String in _bilan:
		var compte: Array = _bilan[qui]
		parts.append("%s %d" % [qui, compte[0]] if qui.begins_with("tombés") else "%s : %d coups, %d tués" % [qui, compte[0], compte[1]])
	noter("les nôtres, ces %.0f s : %s" % [float(reglages["defenseurs"]["bilan_s"]), " ; ".join(parts)])
	_bilan.clear()


func _physics_process(delta: float) -> void:
	_tours.avancer(delta)
	_dire_le_bilan(delta)
	_surveiller_le_heros()
	_tenir_la_marque(delta)
	_dire_l_heure()
	_coup_age += delta
	match acte:
		Acte.ATTENTE:
			heure += delta
			_attendre(delta)
		Acte.ECHELLES, Acte.BELIER:
			heure += delta
			_mener_les_echelles(delta)
			_mener_le_belier(delta)
			_faire_entrer(delta)
			_surveiller_la_poterne(delta)
			if en_cours() and heure >= float(reglages["belier"]["fin_s"]):
				_reculer("le mur a tenu ; %d poste(s) pris, porte à %d coup(s) sur %d" % [postes_pris(), porte.coups, int(reglages["porte"]["coups"])])
		Acte.MINE, Acte.REPLI:
			heure += delta
			_surveiller_la_poterne(delta)
			suite.pas(delta)
			charge.pas(delta)
			if acte == Acte.MINE and suite.mur_tombe:
				_passer(Acte.REPLI)
			if en_cours() and _est_gagnee():
				_voir_l_aube()
		Acte.AUBE:
			heure += delta
			suite.faire_lever_le_jour(delta)
			charge.pas(delta)
			if coffre == null and suite.depuis_l_aube() >= float(reglages["recompense"]["apres_s"]):
				_poser_le_coffre()
		Acte.PERDU:
			_suite_dans -= delta
			_voile.color.a = clampf(1.0 - (_suite_dans - 1.0) / 3.0, 0.0, 1.0)
			# Une vraie mort recharge la carte ; dans un essai, le héros se relève d'abord.
			if _suite_dans <= 0.0 and not _au_sol():
				recommencer()
	if acte != Acte.PERDU and _voile.color.a > 0.0:
		_voile.color.a = maxf(_voile.color.a - delta * 0.6, 0.0)
	_voile.visible = _voile.color.a > 0.0


func _process(_delta: float) -> void:
	if sol.shader != null:
		sol.set_shader_parameter("horloge", armee.horloge())
		sol.set_shader_parameter("coup_age", _coup_age)
		sol.set_shader_parameter("coup_force", clampf(1.35 - armee.front / 140.0, 0.25, 1.0))
		sol.set_shader_parameter("front", armee.front)


# L'heure à l'écran, et l'aube qui s'annonce : chaque phrase une fois (nuit.json, « heure »).
func _dire_l_heure() -> void:
	horloge.montrer(heure if acte != Acte.AUBE else INF, suite.aube_s())
	if not en_cours() or _annonces_dues() <= _annonces:
		return
	_annonces = _annonces_dues()
	var annonce: Dictionary = reglages["heure"]["annonces"][_annonces - 1]
	var phrase: String = annonce["phrase"]
	if float(annonce["avant_l_aube_s"]) <= 0.0 and suite.chef_abattu():
		return  # la nuit finit là, il n'y a plus rien à faire
	etat_porte.dire(phrase)
	noter("annonce : %s" % phrase.replace("\n", " "))
	son("cloche_de_l_aube")


func _annonces_dues() -> int:
	return reglages["heure"]["annonces"].filter(func(a: Dictionary) -> bool:
		return heure >= suite.aube_s() - float(a["avant_l_aube_s"])).size()


# Des feux au fond de la gorge, ils avancent, s'arrêtent. Tout se tait. Puis la cadence.
func _attendre(delta: float) -> void:
	var a: Dictionary = reglages["attente"]
	if heure >= float(a["feux_s"]) and heure - delta < float(a["feux_s"]):
		armee.avancer(float(reglages["armee"]["arret_m"]), float(a["arret_s"]) - float(a["feux_s"]))
		noter("les premiers feux au fond de la gorge")
		son("cor_des_morts")
	if heure >= float(a["arret_s"]) + float(a["silence_s"]):
		_cadence -= delta
		if _cadence <= 0.0 and _coups_de_cadence < int(a["coups_de_cadence"]):
			_cadence = float(a["cadence_s"])
			_coups_de_cadence += 1
			armee.frapper_le_sol()
			son("cadence")
	if heure >= float(a["duree_s"]):
		_passer(Acte.ECHELLES)
		armee.avancer(float(reglages["armee"]["assaut_m"]), float(reglages["armee"]["assaut_en_s"]))
		noter("l'assaut commence ; préparé : %s" % ", ".join(preparatifs.faits))
		son("cor_du_mur")


func _mener_les_echelles(delta: float) -> void:
	_envoyer_les_renforts(delta)
	_attente_echelle -= delta
	var actives := postes.filter(func(p: Node3D) -> bool: return p.echelle in [p.Echelle.FILE, p.Echelle.LEVEE, p.Echelle.POSEE]).size()
	var voulues := 2 if heure >= float(reglages["echelles"]["deux_des_s"]) and not belier.la() else 1
	if actives >= voulues or _attente_echelle > 0.0 or porte.est_tombee():
		return
	var libres := postes.filter(func(p: Node3D) -> bool: return p.libre())
	if libres.size() > 1:
		libres = libres.filter(func(p: Node3D) -> bool: return p.rang != _dernier)
	if libres.is_empty():
		return
	var choisi: Node3D = libres[hasard.randi() % libres.size()]
	if belier.la():  # au plus loin de la porte : il faut choisir
		for p: Node3D in libres:
			if absf(p.position.x - porte.position.x) > absf(choisi.position.x - porte.position.x):
				choisi = p
	_dernier = choisi.rang
	choisi.dresser(int(reglages["echelles"]["grimpeurs"]))
	var pause: Array = reglages["echelles"]["pause_s"]
	_attente_echelle = hasard.randf_range(pause[0], pause[1])


func _mener_le_belier(delta: float) -> void:
	var b: Dictionary = reglages["belier"]
	if heure < float(b["debut_s"]) or porte.est_tombee() or belier.la():
		return
	_belier_dans -= delta
	# Il faut le temps qu'il monte et qu'il frappe : sinon, plus de bélier. Et une place pour sa brute.
	if _belier_dans <= 0.0 and vivants().size() < int(reglages["debout_max"]) and heure < float(b["fin_s"]) - float(b["montee_s"]) - 20.0:
		if acte == Acte.ECHELLES:
			_passer(Acte.BELIER)
		belier.venir()


# La porte est tombée : le flot passe par là, vers la grande salle.
func _ouvrir_a_l_armee() -> void:
	flot.attendre(1.2)
	belier.repartir()


func _faire_entrer(delta: float) -> void:
	if porte.est_tombee():
		flot.verser(delta, "porte")


# Dehors par la poterne : passé un moment, la foule envoie du monde.
func _surveiller_la_poterne(delta: float) -> void:
	if poterne.ouverte != _poterne_ouverte:
		_poterne_ouverte = poterne.ouverte
		noter("la poterne %s" % ("s'ouvre" if _poterne_ouverte else "se ferme"))
		if _poterne_ouverte:
			Navigation.pour(self).ouvrir_passage(CLE_POTERNE, POTERNE_OU, Vector3(0, 0, 1.6), Vector3(0.75, 0, 0))
		else:
			Navigation.pour(self).fermer_passage(CLE_POTERNE)
	var lui := heros()
	if lui == null or lui.global_position.z > -2.6 or lui.global_position.y > 4.0:
		_dehors = 0.0
		return
	var avant := _dehors
	_dehors += delta
	var limite := float(reglages["sortie"]["rentrer_s"])
	if avant < limite and _dehors >= limite:
		noter("la foule a vu le héros dehors")
		for i in int(reglages["sortie"]["poursuivants"]):
			if place_libre():
				var x := 16.0 + i * 3.0
				var ennemi := creer_un_soldat(Vector3(x, hauteur(x, -20.0) + 0.1, -20.0), "sortie de la foule")
				ennemi.distance_abandon = 0.0
				ennemi.distance_detection = 60.0


func _un_poste_de_moins() -> void:
	if acte < Acte.MINE and postes_pris() == postes.size():
		_reculer("les trois postes sont pris")


# Fin du troisième acte : les échelles et le bélier s'en vont. La suite est dans suite.gd.
func _reculer(pourquoi: String) -> void:
	noter(pourquoi)
	_passer(Acte.MINE)
	for poste in postes:
		poste.retirer()
	belier.repartir()
	armee.avancer(float(reglages["armee"]["arret_m"]), 20.0)


func perdre(pourquoi: String) -> void:
	if not en_cours():
		return
	noter("la nuit est perdue : %s" % pourquoi)
	_passer(Acte.PERDU)
	_suite_dans = float(reglages["second_souffle_s"])
	son("cor_des_morts")
	if not vraie_mort():
		noter("un essai : la partie n'est pas perdue")
	finie.emit(false)
	if _heros_debout and vraie_mort():
		_tuer_le_heros()


## Vrai si tomber, ou perdre la porte, coûte la partie, comme sur la carte d'essai.
func vraie_mort() -> bool:
	return not sans_perte and not _pour_essayer


## Dit avant l'assaut, en une phrase.
func ce_qu_on_joue() -> String:
	return reglages["la_mort"]["phrase" if vraie_mort() else "phrase_sans_perte"]


# La porte enfoncée le tue. Un héros immortel reste debout : la nuit recommence.
func _tuer_le_heros() -> void:
	var lui := heros()
	if lui == null:
		return
	get_node("/root/Joueur").personnage.protege = false  # aucune bulle n'arrête cela
	get_node("/root/Debug").annoncer_attaque("porte de la grande salle", "enfoncée")
	lui.get_node("CombatJoueur").tuer(true, "la porte de la grande salle, enfoncée")


# La charge vient à chaque aube. Si elle finit la bataille, le choc la gagne ; sinon il reste leur
# chef à abattre. Jamais sans le choc : l'armée tient jusque-là.
func _est_gagnee() -> bool:
	return charge.a_choque and (charge.finit_la_bataille() or suite.chef_abattu())


func _voir_l_aube() -> void:
	noter("l'aube : la nuit est tenue ; l'armée ne s'en va pas, la charge la brise sur place")
	_passer(Acte.AUBE)
	son("cor_des_secours")
	finie.emit(true)


func _poser_le_coffre() -> void:
	var regles: Dictionary = reglages["recompense"]
	var debout := defenseurs.filter(func(d: Node3D) -> bool: return d.debout()).size()
	var part: float = Coffre.merite(debout, defenseurs.size())
	coffre = Coffre.new()
	coffre.position = Vector3(regles["ou"][0], regles["ou"][1], regles["ou"][2])
	_vif.add_child(coffre)
	coffre.remplir(int(regles["choix"]), Coffre.raretes(part, regles), hasard)
	noter("un coffre attend : %d défenseur(s) debout, la nuit vaut %d %%, il propose %s" % [
		debout, roundi(100.0 * part), ", ".join(coffre.objets)])


func _voiler() -> void:
	var couche := CanvasLayer.new()
	couche.layer = 50
	_voile = ColorRect.new()
	_voile.color = Color(0, 0, 0, 0)
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.visible = false
	couche.add_child(_voile)
	add_child(couche)


func heros() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D
