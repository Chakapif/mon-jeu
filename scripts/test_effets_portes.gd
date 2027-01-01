extends SceneTree
## =============================================================================
## test_effets_portes.gd — Les effets sur un ennemi ordinaire et sur le héros (effets_portes.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_effets_portes.gd
## Carte d'essai, douze squelettes devant le héros (/barres_essai). Un effet posé par
## LigneEffets.montrer se lit sur la barre plate du bon ennemi, avec son temps ; un ennemi
## étourdi par un contrôle en reçoit un sans rien demander ; le temps passé, retiré ou
## l'ennemi mort, il s'en va. Le héros étourdi : une petite ligne sous ses barres de vie,
## jamais au milieu de l'écran. Au journal : une ligne par effet montré ou fini, aucune
## par image. Rien ne tourne sans effet. Le système « effets_visibles » éteint : rien.
## Le dessin lui-même : sur un ennemi immobile, la vue immobile, le voile descend et les
## secondes changent (les barres plates redessinent pendant que l'effet s'écoule). Le système
## éteint pendant qu'un effet est montré : tout s'efface aussitôt.

const Cartes := preload("res://scripts/cartes.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")
const EffetsPortes := preload("res://scripts/effets_portes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")

var _echecs := 0
var _notes: Array[String] = []
var _temps := 0.0  # les secondes de jeu passées, quelle que soit l'allure de la machine


func _process(delta: float) -> bool:
	_temps += delta
	return false


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Effets sur les ennemis et le héros ===")
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void:
		if "[effet]" in t:
			_notes.append(t))
	Catalogue.choisir_reglages("essai")
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(40)
	var barres: CanvasLayer = get_first_node_in_group("barres_plates")
	_verifier(barres != null and LigneEffets.actif(), "carte d'essai : les barres plates sont là, le système « effets_visibles » est allumé")
	if barres == null:
		quit(1)
		return
	root.get_node("Joueur").personnage.invulnerable = true
	var heros := get_first_node_in_group("joueur") as Node3D
	var deja: Array = get_nodes_in_group("ennemis")
	load("res://scripts/commandes_terminal.gd").executer("/barres_essai")
	await _images(10)
	var douze: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return not e in deja)
	_verifier(douze.size() == 12, "douze squelettes devant le héros (%d)" % douze.size())
	for ennemi: Node in douze:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED  # immobiles : seuls les effets bougent
	await _images(40)
	_verifier(get_first_node_in_group(EffetsPortes.GROUPE) == null, "aucun effet encore : rien n'a été créé")
	await _sur_un_ennemi(barres, douze)
	await _le_voile_descend(barres, douze)
	await _sur_le_heros(heros)
	await _eteint_en_route(barres, douze[7], heros)
	await _systeme_eteint(douze[0])
	scene.free()
	await _images(2)
	# Les autres cartes : Jeanzantest reprend les réglages de la carte d'essai, pas ce système.
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_verifier(not LigneEffets.actif(), "Jeanzantest (%s) : le système reste éteint" % Cartes.CARTES["jeanzantest"]["reglages"])
	Catalogue.choisir_reglages("")
	_verifier(not LigneEffets.actif(), "carte de jeu : le système reste éteint")
	Catalogue.choisir_reglages("essai")
	_verifier(LigneEffets.actif(), "carte d'essai : allumé")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _sur_un_ennemi(barres: CanvasLayer, douze: Array) -> void:
	var brule: Node = douze[3]
	LigneEffets.montrer(brule, "Brûle", "brule", 3.0)
	var pose := _temps
	var portes := get_first_node_in_group(EffetsPortes.GROUPE)
	_verifier(portes != null and portes.is_in_group(barres.GROUPE_EFFETS), "au premier effet, le nœud des effets se crée et se présente aux barres plates")
	_verifier(_notes.size() == 1 and "Brûle, 3.0 s" in _notes[0] and "#" in _notes[0], "au journal : qui, quoi, combien de temps %s" % [_notes])
	await _images(40)
	var lus: Array = barres.barre_de(brule).effets
	var attendu := 3.0 - (_temps - pose)  # selon le temps de jeu passé, pas le nombre d'images
	_verifier(lus.size() == 1 and lus[0]["icone"] is Texture2D and absf(float(lus[0]["reste"]) - attendu) < 0.15
		and float(lus[0]["duree"]) == 3.0, "il se lit sur sa barre plate : une icône, %.2f s sur 3 (attendu %.2f s)" % [
			float(lus[0]["reste"]) if lus.size() == 1 else -1.0, attendu])
	_verifier(douze.all(func(e: Node) -> bool: return e == brule or barres.barre_de(e) == null or barres.barre_de(e).effets.is_empty()),
		"et sur aucune autre barre")
	# Un contrôle du héros : l'ennemi étourdi reçoit son effet sans rien demander.
	var sonne: Node = douze[4]
	sonne.etourdir(2.0)
	await _images(20)
	var etourdi: Array = portes.en_cours(sonne)
	_verifier(etourdi.size() == 1 and etourdi[0]["nom"] == "Étourdi" and barres.barre_de(sonne).effets.size() == 1
		and _notes.any(func(n: String) -> bool: return "Étourdi, " in n), "un ennemi étourdi : « Étourdi » sur sa barre et au journal %s" % [etourdi])
	LigneEffets.montrer(sonne, "Étourdi", "etourdi", float(etourdi[0]["reste"]) if etourdi.size() == 1 else 1.0)
	var lignes := _notes.size()
	# Le temps passe : une ligne à la fin, aucune entre-temps.
	await _images(130)
	_verifier(portes.en_cours(brule).is_empty() and barres.barre_de(brule).effets.is_empty()
		and _notes.any(func(n: String) -> bool: return "Brûle fini (son temps est passé)" in n), "son temps passé, l'effet quitte la barre, et le journal le dit")
	_verifier(_notes.size() <= lignes + 2, "aucune ligne au journal pendant qu'un effet dure (%d de plus)" % (_notes.size() - lignes))
	# Retiré plus tôt, puis un ennemi qui tombe avec son effet.
	LigneEffets.montrer(brule, "Ralenti", "ralenti", 9.0)
	LigneEffets.retirer(brule, "Ralenti")
	_verifier(portes.en_cours(brule).is_empty() and _notes.any(func(n: String) -> bool: return "Ralenti fini (retiré)" in n), "retiré plus tôt : parti, dit au journal")
	var mort: Node = douze[5]
	LigneEffets.montrer(mort, "Maudit", "maudit", 30.0)
	mort.process_mode = Node.PROCESS_MODE_INHERIT
	mort.subir_degats(10000000)
	await _images(150)
	_verifier(portes.en_cours(mort).is_empty() and _notes.any(func(n: String) -> bool: return "il est tombé" in n), "un ennemi tombé perd ses effets")
	_verifier(not portes.is_processing() and not portes.is_in_group(barres.GROUPE_EFFETS),
		"plus aucun effet : rien ne tourne, et les barres plates ne demandent plus rien")


# Le dessin : un ennemi immobile, la vue immobile, personne de visé. Pendant que l'effet
# s'écoule, les barres plates redessinent, et ce qu'elles dessinent avance.
func _le_voile_descend(barres: CanvasLayer, douze: Array) -> void:
	var fige: Node = douze[8]
	LigneEffets.montrer(fige, "Ralenti", "ralenti", 8.0)
	await _images(60)  # sa barre a grandi, les voisines ont fini de glisser
	var sans_dessin := 0
	var sans_avance := 0
	var debut := _temps
	for fenetre in 10:
		var dessins: int = barres.dessins_faits
		var lus: Array = barres.barre_de(fige).effets
		var avant := float(lus[0]["reste"]) if lus.size() == 1 else -1.0
		var depart := _temps
		while _temps - depart < 0.3:
			await process_frame
		lus = barres.barre_de(fige).effets
		var apres := float(lus[0]["reste"]) if lus.size() == 1 else -1.0
		sans_dessin += int(barres.dessins_faits == dessins)
		sans_avance += int(not (apres < avant - 0.15))
	_verifier(sans_dessin == 0, "l'effet s'écoule sur un ennemi immobile : les barres redessinent (%d fenêtre(s) de 0,3 s sur 10 sans un dessin, %.1f s passées)"
		% [sans_dessin, _temps - debut])
	_verifier(sans_avance == 0, "et ce qu'elles dessinent avance : le temps lu baisse à chaque fenêtre (%d sur 10 sans baisse)" % sans_avance)
	LigneEffets.retirer(fige, "Ralenti")
	await _images(4)


# Le système éteint (F1) pendant qu'un effet est montré : tout s'efface aussitôt, dit au journal.
func _eteint_en_route(barres: CanvasLayer, ennemi: Node, heros: Node3D) -> void:
	var portes := get_first_node_in_group(EffetsPortes.GROUPE)
	LigneEffets.montrer(ennemi, "Brûle", "brule", 20.0)
	LigneEffets.montrer(heros, "Maudit", "maudit", 20.0)
	await _images(20)
	_verifier(barres.barre_de(ennemi).effets.size() == 1 and portes.en_cours(heros).size() == 1, "un effet sur un ennemi, un sur le héros")
	_notes.clear()
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, false)
	await _images(20)
	_verifier(portes.en_cours(ennemi).is_empty() and portes.en_cours(heros).is_empty() and barres.barre_de(ennemi).effets.is_empty()
		and not portes.is_processing(), "le système éteint en route : la case de l'ennemi et la ligne du héros s'effacent aussitôt")
	_verifier(_notes.size() == 2 and _notes.all(func(n: String) -> bool: return "le système s'éteint" in n), "dit au journal, une ligne par effet %s" % [_notes])
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, true)
	await _images(4)


func _sur_le_heros(heros: Node3D) -> void:
	var portes := get_first_node_in_group(EffetsPortes.GROUPE)
	_notes.clear()
	LigneEffets.montrer(heros, "Maudit", "maudit", 5.0)
	await _images(6)
	var zone := heros.get_node("../Hud/Racine/ZoneVitales") as Control
	var ligne := zone.get_node_or_null("LigneEffets") as Control
	_verifier(ligne != null and portes.en_cours(heros).size() == 1 and _notes.any(func(n: String) -> bool: return "héros : Maudit, 5.0 s" in n),
		"un effet sur le héros : une ligne sous ses barres, et au journal %s" % [_notes])
	if ligne == null:
		return
	var rangee: Rect2 = (ligne.get_node("Rangee") as Control).get_global_rect()
	var ecran := root.get_visible_rect().size
	var voisins: Array = []
	for voisin: Node in zone.get_children():
		if voisin is Control and voisin != ligne and (voisin as Control).is_visible_in_tree() and (voisin as Control).get_global_rect().intersects(rangee):
			voisins.append(voisin.name)
	var potions := root.find_child("BarreEffets", true, false)
	if potions != null and potions.rangee.get_child_count() > 0 and potions.rangee.get_global_rect().intersects(rangee):
		voisins.append("BarreEffets")
	_verifier(voisins.is_empty(), "elle ne recouvre ni ses barres ni ses potions %s" % [voisins])
	_verifier(rangee.position.y >= zone.get_node("BarreMana").get_global_rect().end.y and rangee.end.x < ecran.x * 0.3 and rangee.end.y < ecran.y * 0.2,
		"près de ses barres, dans le coin, jamais au milieu de l'écran %s" % rangee)
	var texte := ((ligne.get_node("Rangee").get_child(0) as Node).get_child(1) as Label).text
	_verifier(texte == "Maudit 5 s", "elle se lit : « %s »" % texte)
	# Étourdi par un coup : l'effet vient seul, et part quand il se relève.
	Etourdissement.appliquer(heros, 2.0)
	await _images(6)
	var noms: Array = portes.en_cours(heros).map(func(e: Dictionary) -> String: return e["nom"])
	_verifier(Etourdissement.est_etourdi(heros) and "Étourdi" in noms and _notes.any(func(n: String) -> bool: return "héros : Étourdi, 2.0 s" in n),
		"le héros étourdi : « Étourdi » dans sa ligne et au journal (étourdi : %s, combat final : %s, effets : %s)" % [
			Etourdissement.est_etourdi(heros), get_first_node_in_group(Etourdissement.COMBAT_FINAL) != null, noms])
	Etourdissement.lever(heros)
	LigneEffets.retirer(heros, "Maudit")
	await _images(3)
	_verifier(portes.en_cours(heros).is_empty() and not ligne.visible and not ligne.is_processing(),
		"relevé, et l'autre effet retiré : la ligne se vide, se cache et ne calcule plus")


# Le système éteint (les autres cartes) : rien ne se crée, rien ne s'écrit.
func _systeme_eteint(ennemi: Node) -> void:
	var portes := get_first_node_in_group(EffetsPortes.GROUPE)
	portes.free()
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, false)
	_notes.clear()
	LigneEffets.montrer(ennemi, "Brûle", "brule", 3.0)
	LigneEffets.montrer(get_first_node_in_group("joueur"), "Maudit", "maudit", 3.0)
	await _images(3)
	_verifier(not LigneEffets.actif() and get_first_node_in_group(EffetsPortes.GROUPE) == null and _notes.is_empty(),
		"le système éteint : rien ne se crée, rien au journal")
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, true)
	await _images(2)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
