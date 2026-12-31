extends Node
## =========================================================================
## bench.gd — Banc d'essai de performance (toutes les variantes, un seul run)
## =========================================================================
## Pourquoi ce script existe : une première tentative relançait Godot une
## fois par réglage (15 lancements), ce qui ouvrait 15 fenêtres et faussait
## les mesures (le premier lancement compile les shaders et affiche un temps
## d'image ~4x plus élevé que les suivants). Ici, TOUT se mesure dans un seul
## processus, avec un vrai préchauffage avant la première mesure.
##
## Utilisation : instancier ce script comme Node dans une scène qui contient
## déjà une instance de scenes/main.tscn (par ex. un nœud "Bench" posé à côté
## du nœud "Main"). Ne jamais poser ce nœud dans main.tscn lui-même : le banc
## ne doit s'activer que s'il est explicitement ajouté, jamais pendant une
## partie normale.
##
## Déroulement :
##   1. Préchauffage : on laisse défiler des images jusqu'à ce que l'écart-
##      type du temps d'image sur une fenêtre glissante passe sous un seuil
##      (compilation de shaders terminée, caches chauds). Un plafond de
##      sécurité évite une boucle infinie si la stabilisation n'arrive jamais.
##   2. Pour chaque variante : restauration de l'état initial, application du
##      réglage, quelques images de stabilisation jetées, puis mesure sur N
##      images avec une moyenne tronquée (rejette les valeurs extrêmes, par
##      ex. la première image après le changement de réglage).
##   3. Une combinaison "cumule_recommande" est construite à partir des
##      résultats déjà mesurés (la meilleure option de chaque groupe exclusif
##      + les bascules indépendantes qui améliorent isolément "base").
##   4. "base" est remesurée en fin de série pour contrôler la dérive.
##   5. Rapport trié par coût (ms/image + % vs base), écrit sur stdout et
##      dans user://bench_AAAAMMJJ_HHMMSS.txt.
##
## IMPORTANT (rendu headless) : en --headless, il n'y a pas de rendu réel.
## Les temps d'image mesurés seront proches de zéro et les compteurs de rendu
## nuls — c'est attendu. En headless, ce script ne prouve que l'enchaînement
## complet des variantes et la bonne restauration d'état entre chacune. Une
## mesure de performance qui a du sens nécessite un lancement avec fenêtre.

# --- Réglages modifiables dans l'Inspecteur (nœud Bench) ------------------
@export var nb_images_mesure: int = 60             ## images mesurées par variante
@export var nb_images_stabilisation: int = 10       ## images jetées après un changement de réglage
@export var seuil_ecart_type_prechauffage: float = 0.001  ## secondes (1 ms) : écart-type visé pour juger le préchauffage stable
@export var taille_fenetre_glissante: int = 20      ## nombre d'images pour calculer l'écart-type de préchauffage
@export var nb_images_max_prechauffage: int = 1200  ## plafond de sécurité si la stabilisation n'est jamais détectée
@export var quitter_apres_rapport: bool = true      ## ferme l'application une fois le rapport écrit (pratique pour un run automatisé)

# --- Noms des nœuds recherchés dynamiquement dans la scène -----------------
const NOM_SOLEIL := "Sun"
const NOM_FORET_LOIN := "ForestFar"
const NOM_FORET_PROCHE := "DecorsForest"
const NOM_TERRAIN := "Terrain"
const NOM_CHATEAU := "Chateau"

## Ordre des variantes mesurées (hors cumule_recommande et base_final, qui
## sont ajoutées dynamiquement une fois les mesures individuelles connues).
const VARIANTES_FIXES: Array[String] = [
	"base",
	"ombres_off",
	"ombres_1split",
	"ombres_2splits",
	"ombres_dist50",
	"ombres_dist50_1split",
	"foret_loin_off",
	"foret_proche_off",
	"terrain_off",
	"chateau_off",
	"scale075",
	"scale05",
]

## Variantes d'ombres : mutuellement exclusives (elles touchent les mêmes
## propriétés), on ne garde que la meilleure dans la combinaison recommandée.
const GROUPE_OMBRES: Array[String] = [
	"ombres_off", "ombres_1split", "ombres_2splits", "ombres_dist50", "ombres_dist50_1split",
]
## Résolution de rendu 3D : mutuellement exclusives elles aussi.
const GROUPE_ECHELLE: Array[String] = ["scale075", "scale05"]
## Bascules d'affichage indépendantes : cumulables, chacune ajoutée si elle
## améliore isolément le temps de "base".
const GROUPE_CUMULABLE: Array[String] = [
	"foret_loin_off", "foret_proche_off", "terrain_off", "chateau_off",
]

## États de la machine qui pilote le banc, une transition par image.
enum Etat { PRECHAUFFAGE, STABILISATION, MESURE, TERMINE }

# --- Nœuds de la scène, retrouvés dynamiquement (peuvent rester null) ------
var _soleil: DirectionalLight3D
var _foret_loin: Node3D
var _foret_proche: Node3D
var _terrain: Node3D
var _chateau: Node3D

# --- État initial sauvegardé, pour restauration identique entre variantes --
var _ombre_initiale: bool
var _mode_ombre_initial: int
var _distance_ombre_initiale: float
var _foret_loin_visible_initiale: bool
var _foret_proche_visible_initiale: bool
var _terrain_visible_initial: bool
var _chateau_visible_initial: bool
var _echelle_3d_initiale: float

# --- Machine d'état de la mesure -------------------------------------------
var _etat: Etat = Etat.PRECHAUFFAGE
var _indice_variante: int = -1
var _variante_courante: String = ""
var _compteur_images: int = 0
var _fenetre_glissante: Array[float] = []
var _echantillons_mesure: Array[float] = []
var _resultats: Array[Dictionary] = []
var _combo_calcule: bool = false
var _combo_choisi: Array[String] = []
var _base_finale_faite: bool = false


func _ready() -> void:
	# Pas de limite d'images ni de vsync : on veut le vrai coût de chaque
	# image, pas une valeur bridée. window_set_vsync_mode suppose une fenêtre
	# réelle : on protège l'appel pour le mode --headless (pas de fenêtre).
	Engine.max_fps = 0
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	_soleil = _trouver_noeud(NOM_SOLEIL) as DirectionalLight3D
	_foret_loin = _trouver_noeud(NOM_FORET_LOIN) as Node3D
	_foret_proche = _trouver_noeud(NOM_FORET_PROCHE) as Node3D
	_terrain = _trouver_noeud(NOM_TERRAIN) as Node3D
	_chateau = _trouver_noeud(NOM_CHATEAU) as Node3D

	_signaler_noeuds_manquants()
	_sauvegarder_etat_initial()
	_journaliser_etat("état initial")

	print("bench.gd : préchauffage en cours…")
	set_process(true)


func _process(delta: float) -> void:
	match _etat:
		Etat.PRECHAUFFAGE:
			_avancer_prechauffage(delta)
		Etat.STABILISATION:
			_compteur_images += 1
			if _compteur_images >= nb_images_stabilisation:
				_compteur_images = 0
				_etat = Etat.MESURE
		Etat.MESURE:
			_echantillons_mesure.append(delta)
			_compteur_images += 1
			if _compteur_images >= nb_images_mesure:
				_terminer_mesure()
		Etat.TERMINE:
			set_process(false)


## Avance le préchauffage et détecte la stabilisation via l'écart-type sur
## une fenêtre glissante plutôt qu'un nombre fixe d'images deviné à l'avance
## (le temps de compilation des shaders varie trop pour ça).
func _avancer_prechauffage(delta: float) -> void:
	_fenetre_glissante.append(delta)
	if _fenetre_glissante.size() > taille_fenetre_glissante:
		_fenetre_glissante.pop_front()
	_compteur_images += 1

	var ecart_type_courant := _ecart_type(_fenetre_glissante)
	var stabilise := (
		_fenetre_glissante.size() >= taille_fenetre_glissante
		and ecart_type_courant < seuil_ecart_type_prechauffage
	)
	if stabilise:
		print(
			"bench.gd : préchauffage stabilisé après %d images (écart-type = %.4f ms)."
			% [_compteur_images, ecart_type_courant * 1000.0]
		)
		_demarrer_serie_de_mesures()
	elif _compteur_images >= nb_images_max_prechauffage:
		push_warning(
			"bench.gd : préchauffage non stabilisé après %d images (plafond de sécurité atteint), on mesure quand même."
			% _compteur_images
		)
		_demarrer_serie_de_mesures()


func _demarrer_serie_de_mesures() -> void:
	_fenetre_glissante.clear()
	_indice_variante = 0
	_demarrer_variante(VARIANTES_FIXES[0])


## Lance la mesure d'une variante : restaure l'état initial, applique le
## réglage demandé, puis bascule en stabilisation. Si un nœud requis est
## absent, la variante est signalée et simplement sautée (pas de plantage).
func _demarrer_variante(nom: String) -> void:
	_variante_courante = nom
	if not _noeud_requis_disponible(nom):
		push_warning("bench.gd : variante « %s » ignorée (nœud requis introuvable)." % nom)
		_variante_suivante()
		return

	_restaurer_etat_initial()
	_appliquer_variante(nom)
	_journaliser_etat("après application de « %s »" % nom)

	_compteur_images = 0
	_echantillons_mesure.clear()
	_etat = Etat.STABILISATION
	print("bench.gd : mesure de la variante « %s »…" % nom)


func _terminer_mesure() -> void:
	var moyenne_s := _moyenne_tronquee(_echantillons_mesure)
	_resultats.append({"nom": _variante_courante, "moyenne_ms": moyenne_s * 1000.0})
	print(
		"bench.gd :   → %s : %.4f ms/image (sur %d images)"
		% [_variante_courante, moyenne_s * 1000.0, _echantillons_mesure.size()]
	)
	_variante_suivante()


## Enchaîne sur la variante suivante. Une fois les variantes fixes épuisées :
## calcule et mesure "cumule_recommande", puis remesure "base" (contrôle de
## dérive), puis termine le banc et écrit le rapport.
func _variante_suivante() -> void:
	_indice_variante += 1
	if _indice_variante < VARIANTES_FIXES.size():
		_demarrer_variante(VARIANTES_FIXES[_indice_variante])
		return

	if not _combo_calcule:
		_combo_calcule = true
		_combo_choisi = _calculer_combo_recommandee()
		_demarrer_variante("cumule_recommande")
		return

	if not _base_finale_faite:
		_base_finale_faite = true
		_demarrer_variante("base_final")
		return

	_terminer_banc()


func _terminer_banc() -> void:
	_restaurer_etat_initial()
	_journaliser_etat("état final (restauré)")
	_etat = Etat.TERMINE
	_generer_rapport()
	if quitter_apres_rapport:
		get_tree().quit()


# --- Application / restauration des réglages -------------------------------

## Applique le réglage d'une variante nommée. "base" et "base_final" ne
## changent rien (l'état initial vient déjà d'être restauré par l'appelant).
func _appliquer_variante(nom: String) -> void:
	match nom:
		"base", "base_final":
			pass
		"cumule_recommande":
			for nom_reglage in _combo_choisi:
				_appliquer_reglage_simple(nom_reglage)
		_:
			_appliquer_reglage_simple(nom)


## Applique UN réglage simple (brique de base, utilisée seule ou combinée
## dans "cumule_recommande"). Chaque nœud est vérifié avant modification.
func _appliquer_reglage_simple(nom: String) -> void:
	match nom:
		"ombres_off":
			if _soleil != null:
				_soleil.shadow_enabled = false
		"ombres_1split":
			if _soleil != null:
				_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		"ombres_2splits":
			if _soleil != null:
				_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		"ombres_dist50":
			if _soleil != null:
				_soleil.directional_shadow_max_distance = 50.0
		"ombres_dist50_1split":
			if _soleil != null:
				_soleil.directional_shadow_max_distance = 50.0
				_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		"foret_loin_off":
			if _foret_loin != null:
				_foret_loin.visible = false
		"foret_proche_off":
			if _foret_proche != null:
				_foret_proche.visible = false
		"terrain_off":
			if _terrain != null:
				_terrain.visible = false
		"chateau_off":
			if _chateau != null:
				_chateau.visible = false
		"scale075":
			get_viewport().scaling_3d_scale = 0.75
		"scale05":
			get_viewport().scaling_3d_scale = 0.5
		_:
			push_warning("bench.gd : réglage inconnu « %s », rien appliqué." % nom)


## Remet exactement l'état sauvegardé au départ : les mesures doivent être
## indépendantes les unes des autres, aucun réglage ne doit "fuiter" d'une
## variante à la suivante.
func _restaurer_etat_initial() -> void:
	if _soleil != null:
		_soleil.shadow_enabled = _ombre_initiale
		_soleil.directional_shadow_mode = _mode_ombre_initial
		_soleil.directional_shadow_max_distance = _distance_ombre_initiale
	if _foret_loin != null:
		_foret_loin.visible = _foret_loin_visible_initiale
	if _foret_proche != null:
		_foret_proche.visible = _foret_proche_visible_initiale
	if _terrain != null:
		_terrain.visible = _terrain_visible_initial
	if _chateau != null:
		_chateau.visible = _chateau_visible_initial
	get_viewport().scaling_3d_scale = _echelle_3d_initiale


func _sauvegarder_etat_initial() -> void:
	if _soleil != null:
		_ombre_initiale = _soleil.shadow_enabled
		_mode_ombre_initial = _soleil.directional_shadow_mode
		_distance_ombre_initiale = _soleil.directional_shadow_max_distance
	if _foret_loin != null:
		_foret_loin_visible_initiale = _foret_loin.visible
	if _foret_proche != null:
		_foret_proche_visible_initiale = _foret_proche.visible
	if _terrain != null:
		_terrain_visible_initial = _terrain.visible
	if _chateau != null:
		_chateau_visible_initial = _chateau.visible
	_echelle_3d_initiale = get_viewport().scaling_3d_scale


## Indique si le(s) nœud(s) requis par une variante sont disponibles. "base",
## "base_final", "cumule_recommande", "scale075"/"scale05" ne dépendent que du
## viewport, toujours présent.
func _noeud_requis_disponible(nom: String) -> bool:
	match nom:
		"ombres_off", "ombres_1split", "ombres_2splits", "ombres_dist50", "ombres_dist50_1split":
			return _soleil != null
		"foret_loin_off":
			return _foret_loin != null
		"foret_proche_off":
			return _foret_proche != null
		"terrain_off":
			return _terrain != null
		"chateau_off":
			return _chateau != null
		_:
			return true


func _signaler_noeuds_manquants() -> void:
	var a_verifier := [
		[NOM_SOLEIL, _soleil],
		[NOM_FORET_LOIN, _foret_loin],
		[NOM_FORET_PROCHE, _foret_proche],
		[NOM_TERRAIN, _terrain],
		[NOM_CHATEAU, _chateau],
	]
	for entree in a_verifier:
		if entree[1] == null:
			push_warning(
				"bench.gd : nœud « %s » introuvable dans la scène, les variantes associées seront ignorées."
				% entree[0]
			)


## Cherche un nœud par nom exact n'importe où dans l'arbre (pas seulement
## sous ce nœud Bench), pour fonctionner quel que soit l'endroit où la scène
## contenant main.tscn a placé ce nœud Bench.
func _trouver_noeud(nom: String) -> Node:
	return get_tree().root.find_child(nom, true, false)


# --- Statistiques ------------------------------------------------------------

## Écart-type (population) d'un tableau de durées en secondes.
func _ecart_type(valeurs: Array[float]) -> float:
	var n := valeurs.size()
	if n == 0:
		return INF
	var moyenne := 0.0
	for v in valeurs:
		moyenne += v
	moyenne /= n
	var somme_carres := 0.0
	for v in valeurs:
		somme_carres += (v - moyenne) * (v - moyenne)
	return sqrt(somme_carres / n)


## Moyenne tronquée : écarte ~10 % des valeurs aux deux extrémités (valeurs
## aberrantes, par ex. une image en dents de scie juste après un changement
## de réglage) avant de calculer la moyenne du reste.
func _moyenne_tronquee(valeurs: Array[float]) -> float:
	if valeurs.is_empty():
		return 0.0
	var copie := valeurs.duplicate()
	copie.sort()
	var a_ecarter := int(copie.size() * 0.1)
	var debut := a_ecarter
	var fin := copie.size() - a_ecarter
	if fin <= debut:
		debut = 0
		fin = copie.size()
	var somme := 0.0
	for i in range(debut, fin):
		somme += copie[i]
	return somme / float(fin - debut)


# --- Combinaison recommandée -------------------------------------------------

## Construit "cumule_recommande" à partir des résultats déjà mesurés : la
## meilleure variante de chaque groupe exclusif (ombres, échelle de rendu) si
## elle bat "base", plus chaque bascule indépendante qui bat "base" seule.
func _calculer_combo_recommandee() -> Array[String]:
	var combo: Array[String] = []
	var base_r: Variant = _trouver_resultat("base")
	if base_r == null:
		push_warning("bench.gd : résultat « base » manquant, cumule_recommande restera vide.")
		return combo

	var base_ms: float = base_r["moyenne_ms"]

	var meilleure_ombre := _meilleure_du_groupe(GROUPE_OMBRES, base_ms)
	if meilleure_ombre != "":
		combo.append(meilleure_ombre)

	var meilleure_echelle := _meilleure_du_groupe(GROUPE_ECHELLE, base_ms)
	if meilleure_echelle != "":
		combo.append(meilleure_echelle)

	for nom in GROUPE_CUMULABLE:
		var r: Variant = _trouver_resultat(nom)
		if r != null and r["moyenne_ms"] < base_ms:
			combo.append(nom)

	return combo


## Parmi un groupe de variantes mutuellement exclusives, renvoie celle dont le
## temps mesuré est le plus bas, seulement si elle bat "base" ; sinon "".
func _meilleure_du_groupe(noms: Array[String], base_ms: float) -> String:
	var meilleur_nom := ""
	var meilleur_temps := base_ms
	for nom in noms:
		var r: Variant = _trouver_resultat(nom)
		if r != null and r["moyenne_ms"] < meilleur_temps:
			meilleur_temps = r["moyenne_ms"]
			meilleur_nom = nom
	return meilleur_nom


func _trouver_resultat(nom: String) -> Variant:
	for r in _resultats:
		if r["nom"] == nom:
			return r
	return null


# --- Journalisation et rapport -----------------------------------------------

## Journalise l'état des réglages suivis, pour prouver (notamment en
## --headless, où les temps d'image ne veulent rien dire) que la
## restauration entre variantes fonctionne réellement.
func _journaliser_etat(etiquette: String) -> void:
	var etat_ombre := "n/a"
	if _soleil != null:
		etat_ombre = "shadow_enabled=%s mode=%d distance=%.1f" % [
			_soleil.shadow_enabled, _soleil.directional_shadow_mode, _soleil.directional_shadow_max_distance,
		]
	print(
		"bench.gd : [%s] soleil(%s) | foret_loin.visible=%s | foret_proche.visible=%s | terrain.visible=%s | chateau.visible=%s | echelle_3d=%.2f"
		% [
			etiquette,
			etat_ombre,
			(_foret_loin.visible if _foret_loin != null else "n/a"),
			(_foret_proche.visible if _foret_proche != null else "n/a"),
			(_terrain.visible if _terrain != null else "n/a"),
			(_chateau.visible if _chateau != null else "n/a"),
			get_viewport().scaling_3d_scale,
		]
	)


## Construit le rapport final (tableau trié par coût + contrôle de dérive +
## combinaison recommandée) et l'écrit sur stdout et dans user://.
func _generer_rapport() -> void:
	var base_initiale: Variant = _trouver_resultat("base")
	var base_finale: Variant = _trouver_resultat("base_final")

	var resultats_principaux: Array[Dictionary] = []
	for r in _resultats:
		if r["nom"] != "base_final":
			resultats_principaux.append(r)
	resultats_principaux.sort_custom(func(a, b): return a["moyenne_ms"] < b["moyenne_ms"])

	var lignes: Array[String] = []
	lignes.append("==================================================================")
	lignes.append("Banc d'essai de performance — %s" % ProjectSettings.get_setting("application/config/name"))
	lignes.append("Date : " + Time.get_datetime_string_from_system())
	lignes.append("==================================================================")
	lignes.append("")
	lignes.append("%-24s %14s %14s" % ["Variante", "ms/image", "vs base"])
	lignes.append("-".repeat(54))

	for r in resultats_principaux:
		var pourcentage := 0.0
		if base_initiale != null and base_initiale["moyenne_ms"] > 0.0:
			pourcentage = (
				(r["moyenne_ms"] - base_initiale["moyenne_ms"]) / base_initiale["moyenne_ms"] * 100.0
			)
		lignes.append("%-24s %11.4f ms %+11.2f %%" % [r["nom"], r["moyenne_ms"], pourcentage])

	lignes.append("")
	lignes.append("--- Contrôle de dérive (remesure de « base » en fin de série) ---")
	if base_initiale != null and base_finale != null:
		var derive := 0.0
		if base_initiale["moyenne_ms"] > 0.0:
			derive = (
				(base_finale["moyenne_ms"] - base_initiale["moyenne_ms"]) / base_initiale["moyenne_ms"] * 100.0
			)
		lignes.append(
			"base initiale = %.4f ms/image, base finale = %.4f ms/image, dérive = %+.2f %%"
			% [base_initiale["moyenne_ms"], base_finale["moyenne_ms"], derive]
		)
		if absf(derive) > 10.0:
			lignes.append(
				"ATTENTION : dérive supérieure à 10%% — les mesures ont pu être faussées en cours de série "
				+ "(charge système, montée en température, etc.). À relancer si possible."
			)
	else:
		lignes.append("Dérive non calculable (mesure « base » initiale ou finale manquante).")

	lignes.append("")
	if _combo_choisi.is_empty():
		lignes.append("Combinaison recommandée (cumule_recommande) : aucune amélioration mesurée vs base.")
	else:
		lignes.append("Combinaison recommandée (cumule_recommande) : " + ", ".join(_combo_choisi))

	lignes.append("")
	lignes.append(
		"NOTE : en --headless, le rendu est factice (temps d'image proches de zéro, compteurs de rendu "
		+ "nuls). Ces chiffres ne valident que l'enchaînement du banc, pas une vraie performance."
	)

	var texte := "\n".join(lignes)
	print(texte)

	var dt := Time.get_datetime_dict_from_system()
	var horodatage := "%04d%02d%02d_%02d%02d%02d" % [
		dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"], dt["second"],
	]
	var chemin := "user://bench_%s.txt" % horodatage
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	if fichier != null:
		fichier.store_string(texte)
		fichier.close()
		print("bench.gd : rapport écrit dans %s (chemin réel : %s)" % [chemin, ProjectSettings.globalize_path(chemin)])
	else:
		push_error(
			"bench.gd : impossible d'écrire le rapport dans %s (erreur %d)."
			% [chemin, FileAccess.get_open_error()]
		)
