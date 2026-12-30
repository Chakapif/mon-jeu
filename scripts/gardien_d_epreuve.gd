extends "res://scripts/gardien_de_vague.gd"
## =============================================================================
## gardien_d_epreuve.gd — Le gardien d'un coin de Jeanzantest
## =============================================================================
## Posé par epreuves.gd, directement sous le nœud des vagues. Les attaques sont celles d'un
## gardien de vague. Ce qui change : il garde son coin (marche_de_coin.gd), il a moins de
## vie, il s'énerve sous la moitié, et la cuirasse ne fait pas plus mal contre lui.
##
## Son coup prend aussi sa foule. Juste avant, les squelettes de la zone se figent : c'est le
## signal pour sortir. Puis son astuce dit ce qui leur arrive, et ce que cela lui coûte :
## scripts/astuces/astuce_ogre.gd pour « gardien_ogre ». Sans astuce, il paie, rien de plus.
## Si son coin a une clé « saut », il saute aussi sur le héros : saut_de_gardien.gd.
## Réglages : epreuves.json, son coin et « impact ».

## Il vient de tomber. Une seule fois.
signal vaincu

const CHEMIN_D_EPREUVE := "res://scripts/gardien_d_epreuve.gd"
const CHEMIN_EPREUVES := "res://scripts/epreuves.gd"  # il charge déjà ce fichier-ci
const MarcheDeCoin := preload("res://scripts/marche_de_coin.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const FouleDeCoin := preload("res://scripts/foule_de_coin.gd")
const SautDeGardien := preload("res://scripts/saut_de_gardien.gd")
const ASTUCES := "res://scripts/astuces/astuce_%s.gd"
const FIGE_APRES_S := 0.3      # ils restent figés un peu après le coup
const OR := Color(1.0, 0.85, 0.3)
const COINCEE := "Massue coincée !"
const TAILLE_DES_ETOILES := 2.5

## Lu par Styles.facteur_contre() et Explosion.force_contre().
var sans_contre := true
## Son coin, de 1 à 4.
var rang := 0
## Les chiffres de son astuce (epreuves.json, « astuce »).
var astuce := {}

var _enerve := false
var _coince := 0.0             # secondes avant de pouvoir relever son arme
var _mot: Label3D
var _etoiles: Node3D           # sonné, il en a au-dessus de la tête
var _saut: SautDeGardien       # null : il ne saute pas
var _son_astuce: GDScript


static func creer_pour(rang_: int) -> CharacterBody3D:
	var coin: Dictionary = (load(CHEMIN_EPREUVES) as GDScript).coin(rang_)
	var iles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	var gardien: CharacterBody3D = (load(SCENE) as PackedScene).instantiate()
	gardien.set_script(load(CHEMIN_D_EPREUVE))
	gardien.id_pnj = coin["gardien"]
	gardien.rang = rang_
	gardien.reglage = iles["monstres"][coin["gardien"]].merged(coin.get("reglage", {}), true)
	gardien.astuce = coin.get("astuce", {})
	gardien.reglage["degats_part"] = float(coin["degats_part"])
	gardien.reglage["annonce_s"] = float(gardien.reglage["annonce_s"]) * float(Assaut.reglages()["gardiens"]["annonce"])
	gardien.gains = iles["butin"]
	gardien.duree_corps = float(iles["duree_cadavre_s"])
	gardien.actif = true
	return gardien


func _ready() -> void:
	super()
	experience_donnee = int(_epreuves()["experience"])  # progression_joueur.gd la lit juste après
	var chemin := ASTUCES % id_pnj.trim_prefix("gardien_")
	if ResourceLoader.exists(chemin):
		_son_astuce = load(chemin)
	if not _fiche_du_saut().is_empty():
		_saut = SautDeGardien.new(self, _fiche_du_saut())
		add_child(_saut)


func _fiche_du_saut() -> Dictionary:
	return (load(CHEMIN_EPREUVES) as GDScript).coin(rang).get("saut", {})


func _clips_en_plus() -> Array:
	return super() + _fiche_du_saut().get("gestes", {}).values()


static func _epreuves() -> Dictionary:
	return (load(CHEMIN_EPREUVES) as GDScript).reglages()


## Une fois en place. Sa vie se fixe ici, d'après le niveau du héros. [param part_de_vie] :
## ce qu'il lui en reste.
func preparer_pour(rang_: int, part_de_vie := 1.0) -> void:
	rang = rang_
	var coin: Dictionary = (load(CHEMIN_EPREUVES) as GDScript).coin(rang)
	pv_max = get_node("/root/Joueur").personnage.degats_au_niveau(int(coin["vie"]))
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(clampi(roundi(pv_max * part_de_vie), 1, pv_max))
	set_meta("poids", int(_epreuves()["poids_au_chateau"]))
	_barre.definir(personnage.obtenir_nom(), pv_max)
	_barre.actualiser(personnage.obtenir_pv())


## Il est sur la route du château : ce qu'il faisait est oublié. Ses blessures, sa colère et son
## saut restent.
func prendre_la_route() -> void:
	_annuler()
	_coince = 0.0
	_effacer_le_mot()
	marche.pas_a_lui = float(_epreuves()["allure"])


# Dans son coin, il attend. Sur la route du château, il casse tout comme les autres.
func _suivre_sa_route(delta: float) -> void:
	if marche is MarcheDeCoin and marche.arrive():
		_regarder(marche.regard())
	else:
		super(delta)


func attaquer() -> bool:
	_s_enerver()
	return super()


func sous_la_moitie() -> bool:
	return personnage.obtenir_pv() * 2 <= pv_max


# Entre deux coups seulement : celui qui est annoncé garde sa durée.
func _s_enerver() -> void:
	if _enerve or not sous_la_moitie():
		return
	_enerve = true
	for duree: String in ["annonce_s", "repos_s"]:
		reglage[duree] = float(reglage[duree]) * float(_epreuves()["mi_vie_rythme"])


# --- Son coup prend aussi les siens ---------------------------------------------------------

func _preparer_l_impact(delta: float) -> void:
	var visees := zones.duplicate()
	var sur_la_herse := _vise_la_herse
	var fige_s := float(_epreuves()["impact"]["fige_s"])
	if annonce > fige_s and annonce - delta <= fige_s and not sur_la_herse:
		_figer_les_siens()
	super(delta)
	if zones.is_empty() and not sur_la_herse:
		_sur_impact(visees)


# Le geste finit quand son arme touche le sol, pas quand elle est revenue.
func _duree_du_geste(nom: String) -> float:
	return float(reglage["geste_s"]) if nom == anim_attaque and reglage.has("geste_s") else super(nom)


func _figer_les_siens() -> void:
	for ennemi in _les_siens_dans(zones):
		ennemi.etourdir(float(_epreuves()["impact"]["fige_s"]) + FIGE_APRES_S)


func _sur_impact(visees: Array) -> void:
	var pris := _les_siens_dans(visees)
	if _son_astuce != null:
		_son_astuce.sur_impact(self, pris)
	else:
		payer(pris.size())


## [param pris] meurent sous lui, et il le paie de sa vie.
func ecraser(pris: Array) -> void:
	for ennemi: Node in pris:
		FouleDeCoin.faire_tomber(ennemi)
	payer(pris.size())


# Tout ce qu'on peut bousculer : sa foule, et celle de la vague s'il a marché jusque-là.
func _les_siens_dans(visees: Array) -> Array:
	return get_tree().get_nodes_in_group("ennemis").filter(func(ennemi: Node3D) -> bool:
		return ennemi != self and ennemi.has_method("etourdir") and ennemi.est_vivant() and ennemi.repoussable() \
			and _dans_une_zone(visees, ennemi.global_position))


## Ce que lui coûtent [param pris] squelettes pris sous un seul coup. Écrit comme des dégâts,
## sans remplir la jauge du coup ultime. Renvoie les points perdus.
func payer(pris: int) -> int:
	var fiche: Dictionary = _epreuves()["impact"]
	var part := minf(pris * float(fiche["part_par_squelette"]), float(fiche["part_max"]))
	var perdus := mini(roundi(pv_max * part), personnage.obtenir_pv())
	if perdus <= 0:
		return 0
	set_meta(&"sans_jauge", true)
	personnage.modifier_pv(-perdus)
	remove_meta(&"sans_jauge")
	get_node("/root/Joueur").coup_donne.emit(self, id_pnj, perdus, perdus, "", false)
	get_node("/root/Debug").noter("epreuves", "%s : %d des siens pris, %d points perdus, il en reste %d" % [
		personnage.obtenir_nom(), pris, perdus, personnage.obtenir_pv()])
	if not personnage.est_vivant():
		_mourir()
	return perdus


# --- Sauter ---------------------------------------------------------------------------------

## Le héros est à sa portée : au coin, ou qui le frappe de plus loin, ou poursuivi sur la route
## du château.
func se_bat_ici() -> bool:
	if _joueur == null or marche == null or not _joueur_vivant():
		return false
	return marche.en_veut_a(_joueur) if marche is MarcheDeCoin else marche.en_poursuite()


## À l'image où il lèverait sa massue, les pieds au sol, et jamais par-dessus la herse.
func peut_sauter(delta: float) -> bool:
	return zones.is_empty() and _coince <= 0.0 and _attente <= delta and is_on_floor() and not _la_herse_le_separe(false)


## Le même repos qu'après sa massue.
func se_reposer() -> void:
	_attente = float(reglage["repos_s"])


# --- Coincé ---------------------------------------------------------------------------------

## Son arme reste dans le sol, ou il est sonné, [param duree] secondes : il ne bouge pas et ne
## frappe pas.
func rester_coince(duree: float, mot := COINCEE) -> void:
	if not est_vivant():
		return
	_coince = duree
	lecteur.pause()
	_ecrire(mot)
	if mot != COINCEE:
		_etoiles = Etourdissement.creer_etoiles(true)
		_etoiles.scale = Vector3.ONE * TAILLE_DES_ETOILES
		_etoiles.position = Vector3.UP * (float(reglage["taille"]) + 0.2)
		add_child(_etoiles)


func _physics_process(delta: float) -> void:
	_trouver_le_joueur()
	if _saut != null and etat != Etat.MORT and _saut.avancer(delta):
		vitesse_voulue = Vector3.ZERO
		_montrer_la_barre()
		return
	if _coince <= 0.0 or etat == Etat.MORT:
		super(delta)
		return
	vitesse_voulue = Vector3.ZERO
	velocity = Vector3.ZERO
	_attente -= delta
	_montrer_la_barre()
	if _etoiles != null:
		_etoiles.rotate_y(delta * 5.0)
	# Il la relève juste avant de repartir : la fin du geste resté en suspens.
	var releve := super._duree_du_geste(anim_attaque) - _duree_du_geste(anim_attaque)
	if _coince > releve and _coince - delta <= releve:
		lecteur.play()
	_coince -= delta
	if _coince <= 0.0:
		_effacer_le_mot()


func _ecrire(texte: String) -> void:
	_effacer_le_mot()
	_mot = Label3D.new()
	_mot.name = "MotDuCoin"
	_mot.text = texte
	_mot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mot.no_depth_test = true
	_mot.modulate = OR
	_mot.outline_size = 14
	_mot.font_size = 64
	_mot.pixel_size = 0.008
	_mot.position = Vector3.UP * (float(reglage["taille"]) + 0.6)
	add_child(_mot)


func _effacer_le_mot() -> void:
	if _mot != null:
		remove_child(_mot)
		_mot.queue_free()
		_mot = null
	if _etoiles != null:
		remove_child(_etoiles)
		_etoiles.queue_free()
		_etoiles = null


func _annuler() -> void:
	if _saut != null:
		_saut.oublier()
	super()


func _mourir() -> void:
	_coince = 0.0
	_effacer_le_mot()
	super()


# Ses trois objets sont l'affaire d'epreuves.gd.
func _laisser_butin() -> void:
	vaincu.emit()
