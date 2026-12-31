extends RefCounted
## =============================================================================
## carte_graphique.gd — La première ouverture règle l'image d'après la carte graphique
## =============================================================================
## Appelé une fois par lancement, à l'accueil (accueil.gd). Ce qui existe déjà :
## - le rendu : un jeu exporté s'ouvre directement dans celui de nos cartes (project.godot,
##   « rendering_method.template », la valeur de rendu.json) ; plus de question ni de relance.
##   Godot passe tout seul à OpenGL s'il ne trouve pas Vulkan, et à ANGLE (Direct3D) sous Windows
##   s'il ne trouve pas OpenGL 3.3 ; sans aucun des deux, c'est Godot qui le dit, avant le jeu.
## - la qualité : reglages_image.gd, gardée dans user://reglages.cfg, changée dans Échap > Options.
## Ici : si le joueur n'a encore aucune qualité, on en écrit une d'après la carte
## (bdd/data/carte_graphique.json) ; elle est ensuite gardée comme un choix. Une carte trop faible
## (image faite par le processeur, chemin de secours, peu de mémoire) : l'accueil le dit en mots
## simples, avec un bouton « Compris ». Tout va au journal (catégorie « image »).

const CHEMIN := "res://scripts/bdd/data/carte_graphique.json"
const ReglagesImage := preload("res://scripts/reglages_image.gd")
const CLE_AUTO := "auto"

## Déjà fait dans ce lancement : on ne refait rien en revenant à l'accueil.
static var _fait := false
## Seulement dans un jeu exporté : depuis les sources (éditeur, essais du serveur, photos), l'image
## ne change pas et rien ne s'écrit ; la carte est quand même notée. Un test le met à vrai.
static var actif := OS.has_feature("template")


static func donnees() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return lu if lu is Dictionary else {}


## La sorte de carte : {id, qualite, message}. Fonction pure : le test lui donne le nom.
static func classer(nom: String, fabricant: String, d: Dictionary) -> Dictionary:
	var texte := (nom + " " + fabricant).to_lower()
	var sortes: Array = d.get("sortes", [])
	for sorte: Dictionary in sortes:
		var mots: Array = sorte.get("mots", [])
		if mots.is_empty():
			return sorte
		var trouve := false
		for mot: String in mots:
			trouve = trouve or texte.contains(mot)
		for mot: String in sorte.get("sauf", []):
			trouve = trouve and not texte.contains(mot)
		if trouve:
			return sorte
	return sortes.back() if not sortes.is_empty() else {"id": "forte", "qualite": "entiere", "message": ""}


## Un niveau de qualité plus bas que [param id] (le dernier reste le dernier).
static func plus_bas(id: String) -> String:
	var niveaux: Array = ReglagesImage.listes["finesses"]
	for i in niveaux.size():
		if niveaux[i]["id"] == id:
			return niveaux[mini(i + 1, niveaux.size() - 1)]["id"]
	return id


## Ce que la première ouverture choisit : {sorte, qualite, messages}. Fonction pure.
static func decider(nom: String, fabricant: String, memoire_go: float, d: Dictionary) -> Dictionary:
	var sorte := classer(nom, fabricant, d)
	var qualite := String(sorte.get("qualite", "entiere"))
	var messages := PackedStringArray()
	var textes: Dictionary = d.get("messages", {})
	if String(sorte.get("message", "")) != "":
		messages.append(textes.get(sorte["message"], ""))
	if memoire_go > 0.0 and memoire_go < float(d.get("memoire_go", 0)):
		qualite = plus_bas(qualite)
		messages.append(String(textes.get("memoire", "")) % roundi(memoire_go))
	# Les ombres suivent la sorte de carte (« ombres » d'une sorte), sinon le départ : réduites.
	var ombres := String(sorte.get("ombres", ReglagesImage.listes.get("depart", {}).get("ombres", "")))
	return {"sorte": sorte.get("id", "forte"), "qualite": qualite, "ombres": ombres, "messages": messages}


## Écrit la qualité si le fichier n'en a pas encore. Rend ce qui a été fait, pour le journal.
static func ecrire_si_absente(chemin: String, choix: Dictionary, nom: String) -> String:
	if chemin == "":
		return "rien d'écrit : pas de fichier de réglages (sans fenêtre)"
	var fichier := ConfigFile.new()
	var erreur := fichier.load(chemin)
	if erreur != OK and erreur != ERR_FILE_NOT_FOUND:
		return "rien d'écrit : %s illisible (erreur %d)" % [chemin, erreur]
	if fichier.has_section_key(ReglagesImage.SECTION, "finesses"):
		return "qualité déjà gardée (%s), on n'y touche pas" % fichier.get_value(ReglagesImage.SECTION, "finesses")
	fichier.set_value(ReglagesImage.SECTION, "finesses", choix["qualite"])
	if String(choix.get("ombres", "")) != "" and not fichier.has_section_key(ReglagesImage.SECTION, "ombres"):
		fichier.set_value(ReglagesImage.SECTION, "ombres", choix["ombres"])
	fichier.set_value(ReglagesImage.SECTION, CLE_AUTO, "%s, %s" % [choix["sorte"], nom])
	erreur = fichier.save(chemin)
	return "première ouverture : qualité %s, ombres %s écrites%s" % [choix["qualite"], choix.get("ombres", "-"), "" if erreur == OK else ", NON ENREGISTRÉE (erreur %d)" % erreur]


## À l'accueil : une fois par lancement. Note la carte, règle la première qualité, montre
## les messages sur [param accueil].
static func au_lancement(accueil: Control) -> void:
	if _fait:
		return
	_fait = true
	var debug := accueil.get_node("/root/Debug")
	var nom := RenderingServer.get_video_adapter_name()
	var fabricant := RenderingServer.get_video_adapter_vendor()
	var memoire_go := float(OS.get_memory_info().get("physical", 0)) / (1024.0 * 1024.0 * 1024.0)
	var choix := decider(nom, fabricant, memoire_go, donnees())
	var ecran := DisplayServer.screen_get_size()
	debug.noter("image", "carte graphique : %s (%s), pilote %s, rendu %s (%s), sorte %s, mémoire %.1f Go, écran %dx%d, jeu exporté : %s" % [
		nom, fabricant, RenderingServer.get_video_adapter_api_version(),
		RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(),
		choix["sorte"], memoire_go, ecran.x, ecran.y, "oui" if OS.has_feature("template") else "non"])
	if not actif:
		debug.noter("image", "première qualité non réglée : lancé depuis les sources, pas un jeu exporté (aurait été %s)" % choix["qualite"])
		return
	debug.noter("image", ecrire_si_absente(ReglagesImage.chemin_reglages, choix, nom))
	var messages: PackedStringArray = choix["messages"]
	if messages.is_empty():
		return
	debug.noter("image", "message à l'accueil (carte %s) : %s" % [choix["sorte"], " | ".join(messages).replace("\n", " ")])
	accueil.add_child(_panneau(messages, debug))


static func _panneau(messages: PackedStringArray, debug: Node) -> Control:
	var panneau := PanelContainer.new()
	panneau.name = "AvisCarteGraphique"
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.offset_top = 16
	var marge := MarginContainer.new()
	for cote in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, 14)
	panneau.add_child(marge)
	var colonne := VBoxContainer.new()
	marge.add_child(colonne)
	var texte := Label.new()
	texte.name = "Texte"
	texte.text = "\n\n".join(messages)
	texte.custom_minimum_size.x = 720
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.add_theme_font_size_override("font_size", 18)
	colonne.add_child(texte)
	var bouton := Button.new()
	bouton.name = "Compris"
	bouton.text = String(donnees().get("bouton", "Compris"))
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bouton.pressed.connect(func() -> void:
		debug.noter("image", "bouton « %s » du message sur la carte graphique : message fermé" % bouton.text)
		panneau.queue_free())
	colonne.add_child(bouton)
	return panneau
