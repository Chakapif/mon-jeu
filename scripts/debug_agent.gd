extends Node
## =========================================================================
## debug_agent.gd — Pilotage automatique du jeu par un processus externe
## =========================================================================
## Permet à un assistant (ou tout script externe) de piloter le joueur sans
## intervention humaine, pour tester le jeu en --headless.
##
## Deux canaux d'entrée, tous deux acceptant les mêmes commandes JSON :
##   1) Serveur TCP sur 127.0.0.1 (port --agent-port=NNNN, défaut 7777).
##      Protocole ligne par ligne : une commande JSON par ligne envoyée,
##      une réponse JSON par ligne reçue.
##   2) Fichier de scénario (--scenario=<chemin>) : une commande par ligne
##      (JSON ou syntaxe courte "avancer 2.0"), exécutées séquentiellement.
##      Le jeu se quitte à la fin, avec un code de sortie non nul si une
##      commande a échoué.
##
## Point technique central : le joueur (player.gd) lit les actions de la table
## d'entrées (project.godot), liées aux touches physiques, et la caméra
## (camera_rig.gd) ne traite la souris que si mouse_mode == CAPTURED.
## On pilote donc le jeu en injectant de VRAIS évènements via
## Input.parse_input_event() (InputEventKey / InputEventMouseMotion), et non
## en appelant Input.action_press(), qui court-circuiterait la liaison
## touche -> action qu'on veut justement tester.
##
## IMPORTANT (vérifié expérimentalement) : Input.parse_input_event() met la
## touche en file d'attente, l'effet n'est visible sur
## is_physical_key_pressed() qu'après le prochain passage de la boucle
## principale (soit ~1 frame de décalage). Sans incidence pratique ici, car
## les touches sont maintenues plusieurs frames, mais il NE FAUT PAS lire
## l'état juste après avoir appelé parse_input_event() dans la même frame.

## --- Réglages -------------------------------------------------------------
const PORT_PAR_DEFAUT := 7777
const ALLER_VERS_DUREE_MAX_PAR_DEFAUT := 15.0  # secondes
const ALLER_VERS_DISTANCE_ARRIVEE := 1.0       # m, mesurée à l'horizontale
const CHEMIN_CAPTURE_PAR_DEFAUT := "res://capture.png"

## Limites de prudence pour la commande "scene" (évite un arbre géant avec
## le terrain/les décors procéduraux).
const SCENE_PROFONDEUR_MAX := 6
const SCENE_NOEUDS_MAX := 400

## --- État interne -----------------------------------------------------
## À mettre à false avant add_child() pour piloter le joueur sans ouvrir de port.
var ecouter_tcp := true
var _serveur: TCPServer                      # serveur TCP (non bloquant)
var _clients: Array[Dictionary] = []          # {"pair":StreamPeerTCP,"tampon":String,"occupe":bool}
var _joueur: CharacterBody3D                  # trouvé dynamiquement dans la scène
var _bras_camera: Node3D                      # CameraPivot, enfant du joueur (camera_rig.gd)
var _temps_debut: float = 0.0                 # Time.get_ticks_msec()/1000.0 au démarrage

func _ready() -> void:
	_temps_debut = Time.get_ticks_msec() / 1000.0
	_joueur = _trouver_joueur(get_tree().root)
	if _joueur == null:
		push_warning("debug_agent.gd : aucun CharacterBody3D (joueur) trouvé dans la scène.")
	else:
		_bras_camera = _joueur.get_node_or_null("CameraPivot")

	var port := PORT_PAR_DEFAUT
	var chemin_scenario := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--agent-port="):
			var valeur := int(argument.substr("--agent-port=".length()))
			if valeur > 0:
				port = valeur
		elif argument.begins_with("--scenario="):
			chemin_scenario = argument.substr("--scenario=".length())

	if ecouter_tcp:
		_serveur = TCPServer.new()
		var erreur := _serveur.listen(port, "127.0.0.1")
		if erreur != OK:
			push_error("debug_agent.gd : échec de l'écoute TCP sur le port %d (code %d)" % [port, erreur])

	if chemin_scenario != "":
		_executer_scenario(chemin_scenario)  # asynchrone, ne bloque pas _ready()

## Scrute le serveur et les clients à chaque frame, sans jamais bloquer.
func _process(_delta: float) -> void:
	if _serveur != null and _serveur.is_listening():
		while _serveur.is_connection_available():
			var pair := _serveur.take_connection()
			_clients.append({"pair": pair, "tampon": "", "occupe": false})

	# Parcours à l'envers : on retire les clients déconnectés en chemin.
	for i in range(_clients.size() - 1, -1, -1):
		var client: Dictionary = _clients[i]
		var pair: StreamPeerTCP = client["pair"]
		pair.poll()
		var statut := pair.get_status()
		if statut == StreamPeerTCP.STATUS_ERROR or statut == StreamPeerTCP.STATUS_NONE:
			_clients.remove_at(i)
			continue
		if statut != StreamPeerTCP.STATUS_CONNECTED:
			continue

		var disponibles := pair.get_available_bytes()
		if disponibles > 0:
			client["tampon"] += pair.get_utf8_string(disponibles)

		# Une seule commande en cours de traitement à la fois par client :
		# on laisse les octets suivants s'accumuler dans le tampon.
		if not client["occupe"]:
			var tampon: String = client["tampon"]
			var indice := tampon.find("\n")
			if indice != -1:
				var ligne: String = tampon.substr(0, indice)
				client["tampon"] = tampon.substr(indice + 1)
				client["occupe"] = true
				_traiter_ligne_client(client, ligne)

## Traite une ligne reçue d'un client TCP, puis renvoie la réponse JSON.
## Asynchrone : n'empêche pas les autres clients ni la boucle de jeu d'avancer.
func _traiter_ligne_client(client: Dictionary, ligne: String) -> void:
	var resultat := await _executer_ligne(ligne)
	var pair: StreamPeerTCP = client["pair"]
	if pair.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		pair.put_data((JSON.stringify(resultat) + "\n").to_utf8_buffer())
	client["occupe"] = false
	if bool(resultat.get("quitter", false)):
		# Commande "quitter" reçue par TCP : on laisse le temps à la réponse
		# de partir avant d'arrêter le jeu.
		call_deferred("_quitter_differe")

func _quitter_differe() -> void:
	get_tree().quit(0)

## Lit et exécute un fichier de scénario, une commande par ligne, dans
## l'ordre. Ignore les lignes vides et les commentaires ("# ..."). Quitte le
## jeu à la fin avec un code non nul si au moins une commande a échoué.
func _executer_scenario(chemin: String) -> void:
	var fichier := FileAccess.open(chemin, FileAccess.READ)
	if fichier == null:
		push_error("debug_agent.gd : impossible d'ouvrir le scénario '%s' (erreur %d)" % [
			chemin, FileAccess.get_open_error()
		])
		get_tree().quit(1)
		return

	var echec := false
	while fichier.get_position() < fichier.get_length():
		var ligne_brute := fichier.get_line()
		var ligne := ligne_brute.strip_edges()
		if ligne == "" or ligne.begins_with("#"):
			continue
		var resultat := await _executer_ligne(ligne)
		print("[scenario] ", ligne, " -> ", JSON.stringify(resultat))
		if not bool(resultat.get("ok", false)):
			echec = true
		if bool(resultat.get("quitter", false)):
			break
	fichier.close()
	get_tree().quit(1 if echec else 0)

## --- Analyse et dispatch des commandes -------------------------------------

## Transforme une ligne de texte (JSON ou syntaxe courte) en résultat JSON.
func _executer_ligne(ligne: String) -> Dictionary:
	var ligne_nettoyee := ligne.strip_edges()
	if ligne_nettoyee == "":
		return {"ok": true, "info": "ligne vide ignorée"}

	var commande_dict: Variant = _analyser_ligne(ligne_nettoyee)
	if typeof(commande_dict) != TYPE_DICTIONARY:
		return {"ok": false, "erreur": "ligne illisible : " + ligne_nettoyee}

	return await _executer_commande(commande_dict)

## Détecte le format (JSON "{...}" ou syntaxe courte "mot arg1 arg2 ...") et
## renvoie un Dictionary de commande, ou null si l'analyse échoue.
func _analyser_ligne(ligne: String) -> Variant:
	if ligne.begins_with("{"):
		var analyse: Variant = JSON.parse_string(ligne)
		if typeof(analyse) != TYPE_DICTIONARY:
			return null
		return analyse

	var jetons := ligne.split(" ", false)
	if jetons.is_empty():
		return null
	var nom := jetons[0].to_lower()

	match nom:
		"avancer", "reculer", "gauche", "droite", "pivoter_gauche", "pivoter_droite", "attendre":
			return {"commande": nom, "duree": (float(jetons[1]) if jetons.size() > 1 else 1.0)}
		"regarder":
			return {
				"commande": nom,
				"yaw": (float(jetons[1]) if jetons.size() > 1 else 0.0),
				"pitch": (float(jetons[2]) if jetons.size() > 2 else 0.0),
			}
		"tourner":
			return {"commande": nom, "yaw": (float(jetons[1]) if jetons.size() > 1 else 0.0)}
		"aller_vers":
			# Pas de valeur par défaut pour la cible : un champ absent ou mal
			# formé est laissé de côté, et la commande échoue à l'exécution.
			var commande := {"commande": nom}
			var cles := ["x", "y", "z", "duree_max"]
			for i in range(mini(cles.size(), jetons.size() - 1)):
				if jetons[i + 1].is_valid_float():
					commande[cles[i]] = float(jetons[i + 1])
			return commande
		"teleporter":
			return {
				"commande": nom,
				"x": (float(jetons[1]) if jetons.size() > 1 else 0.0),
				"y": (float(jetons[2]) if jetons.size() > 2 else 0.0),
				"z": (float(jetons[3]) if jetons.size() > 3 else 0.0),
			}
		"capture":
			return {
				"commande": nom,
				"chemin": (jetons[1] if jetons.size() > 1 else CHEMIN_CAPTURE_PAR_DEFAUT),
			}
		"blesser", "soigner":
			return {"commande": nom, "montant": (float(jetons[1]) if jetons.size() > 1 else 1.0)}
		"etat", "sauter", "scene", "quitter":
			return {"commande": nom}
		_:
			# Commande inconnue : on la laisse passer telle quelle pour que
			# _executer_commande() renvoie l'erreur standard "inconnue".
			return {"commande": nom}

## Dispatch central : une seule commande, un seul résultat. Ne plante jamais
## (toute commande inconnue/malformée renvoie {"ok": false, "erreur": ...}).
func _executer_commande(cmd: Variant) -> Dictionary:
	if typeof(cmd) != TYPE_DICTIONARY:
		return {"ok": false, "erreur": "commande malformée (dictionnaire JSON attendu)"}

	var commande: Variant = cmd.get("commande", null)
	if typeof(commande) != TYPE_STRING or String(commande) == "":
		return {"ok": false, "erreur": "champ 'commande' manquant ou invalide"}

	match String(commande):
		"etat":
			return _etat()
		"avancer":
			return await _deplacer(KEY_W, cmd)
		"reculer":
			return await _deplacer(KEY_S, cmd)
		"gauche":
			return await _deplacer(KEY_Q, cmd)
		"droite":
			return await _deplacer(KEY_E, cmd)
		"pivoter_gauche":
			return await _deplacer(KEY_A, cmd)
		"pivoter_droite":
			return await _deplacer(KEY_D, cmd)
		"blesser", "soigner":
			return _changer_pv(String(commande), int(_nombre(cmd, "montant", 1.0)))
		"sauter":
			return await _sauter()
		"regarder":
			return await _regarder(_nombre(cmd, "yaw", 0.0), _nombre(cmd, "pitch", 0.0))
		"tourner":
			return await _regarder(_nombre(cmd, "yaw", 0.0), 0.0)
		"aller_vers":
			return await _aller_vers(cmd)
		"teleporter":
			return _teleporter(_nombre(cmd, "x", 0.0), _nombre(cmd, "y", 0.0), _nombre(cmd, "z", 0.0))
		"attendre":
			return await _attendre(_nombre(cmd, "duree", 1.0))
		"scene":
			return _resume_scene()
		"capture":
			return _capturer(String(cmd.get("chemin", CHEMIN_CAPTURE_PAR_DEFAUT)))
		"quitter":
			return {"ok": true, "quitter": true}
		_:
			return {"ok": false, "erreur": "commande inconnue : " + String(commande)}

## --- Implémentation des commandes ------------------------------------------

## État courant du joueur : position, vitesse, orientations (chevalier et
## caméra), PV (modèle et barre du HUD), sol, animation, fps, horloge.
func _etat() -> Dictionary:
	if _joueur == null:
		return {"ok": false, "erreur": "joueur introuvable dans la scène"}
	return {
		"ok": true,
		"position": _position_dict(),
		"vitesse": _vitesse_dict(),
		"chevalier_yaw_deg": _chevalier_yaw_deg(),
		"camera": _orientation_dict(),
		"pv": _pv_dict(),
		"au_sol": _joueur.is_on_floor(),
		"animation": _animation_courante(),
		"fps": Engine.get_frames_per_second(),
		"temps_ecoule": (Time.get_ticks_msec() / 1000.0) - _temps_debut,
	}

## Inflige des dégâts ou soigne le joueur via son composant StatsVitales.
func _changer_pv(commande: String, montant: int) -> Dictionary:
	var stats := _stats_vitales()
	if stats == null:
		return {"ok": false, "erreur": "composant StatsVitales introuvable sur le joueur"}
	if commande == "blesser":
		stats.blesser(montant)
	else:
		stats.soigner(montant)
	return {"ok": true, "pv": _pv_dict()}

func _stats_vitales() -> StatsVitales:
	if _joueur == null:
		return null
	return _joueur.get_node_or_null("StatsVitales") as StatsVitales

## PV du composant du joueur, et ce qu'affiche réellement la barre du HUD.
func _pv_dict() -> Dictionary:
	var stats := _stats_vitales()
	if stats == null:
		return {}
	var resultat := {"courants": stats.pv_courants, "max": stats.pv_max}
	var scene := get_tree().current_scene
	var barre: ProgressBar = null
	if scene != null:
		barre = scene.get_node_or_null("Hud/Racine/ZoneVitales/BarrePV") as ProgressBar
	if barre != null:
		resultat["barre"] = barre.value
		resultat["barre_max"] = barre.max_value
	return resultat

func _chevalier_yaw_deg() -> float:
	var chevalier: Node3D = _joueur.get_node_or_null("Knight")
	return rad_to_deg(chevalier.rotation.y) if chevalier != null else 0.0

## Maintient une touche directionnelle pendant "duree" secondes puis la
## relâche. Asynchrone (await) : ne bloque jamais la boucle de jeu.
func _deplacer(touche: Key, cmd: Dictionary) -> Dictionary:
	if _joueur == null:
		return {"ok": false, "erreur": "joueur introuvable dans la scène"}
	var duree := _nombre(cmd, "duree", 1.0)
	if duree < 0.0:
		return {"ok": false, "erreur": "durée négative invalide"}
	await _tenir_touche(touche, duree)
	return {"ok": true, "duree": duree, "position": _position_dict(), "vitesse": _vitesse_dict()}

## Simule un appui bref sur Espace (au moins deux frames physiques tenues,
## pour être certain d'être vu par le "front montant" de player.gd).
func _sauter() -> Dictionary:
	if _joueur == null:
		return {"ok": false, "erreur": "joueur introuvable dans la scène"}
	_envoyer_touche(KEY_SPACE, true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_envoyer_touche(KEY_SPACE, false)
	return {"ok": true, "position": _position_dict(), "vitesse": _vitesse_dict()}

## Fait pivoter la caméra d'un delta yaw/pitch (en degrés), avec la MÊME
## convention de signe qu'un déplacement relatif de souris dans
## camera_rig.gd : yaw_deg > 0 équivaut à une souris déplacée vers la
## droite (rotation.y diminue), pitch_deg > 0 équivaut à une souris
## déplacée vers le bas (PitchPivot.rotation.x diminue, borné à
## [pitch_min_deg, pitch_max_deg]).
##
## SOLUTION DE REPLI (vérifiée expérimentalement) : l'approche "normale"
## consisterait à injecter un vrai InputEventMouseMotion pendant que
## mouse_mode == MOUSE_MODE_CAPTURED, comme le fait un joueur humain — c'est
## ce que camera_rig.gd écoute dans son _unhandled_input(). Mais en
## --headless, il n'existe aucun curseur système à capturer : régler
## Input.mouse_mode = MOUSE_MODE_CAPTURED n'a AUCUN EFFET, la valeur relue
## reste MOUSE_MODE_VISIBLE (vérifié : un test isolé confirme que le mode
## ne bascule jamais en headless). Le garde-fou de camera_rig.gd
## ("if ... and Input.mouse_mode == MOUSE_MODE_CAPTURED") est donc toujours
## faux en headless, et un InputEventMouseMotion injecté y serait ignoré en
## silence (aucune erreur, mais aucun effet non plus).
## On applique donc la rotation DIRECTEMENT sur CameraPivot.rotation.y et
## PitchPivot.rotation.x, avec la même formule et les mêmes bornes que
## camera_rig.gd, plutôt que de dépendre du pipeline d'évènements. La
## bascule de mouse_mode est conservée (sans effet en headless, utile si ce
## script tourne un jour avec un vrai affichage) puis restaurée, comme
## demandé.
func _regarder(yaw_deg: float, pitch_deg: float) -> Dictionary:
	if _bras_camera == null:
		return {"ok": false, "erreur": "caméra (CameraPivot) introuvable"}
	var pitch_pivot: Node3D = _bras_camera.get_node_or_null("PitchPivot")
	if pitch_pivot == null:
		return {"ok": false, "erreur": "PitchPivot introuvable sous CameraPivot"}

	var mode_initial := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var pitch_min_deg: float = _bras_camera.get("pitch_min_deg")
	var pitch_max_deg: float = _bras_camera.get("pitch_max_deg")
	if pitch_min_deg == null:
		pitch_min_deg = -60.0
	if pitch_max_deg == null:
		pitch_max_deg = 20.0

	_bras_camera.rotation.y -= deg_to_rad(yaw_deg)
	pitch_pivot.rotation.x = clampf(
		pitch_pivot.rotation.x - deg_to_rad(pitch_deg),
		deg_to_rad(pitch_min_deg),
		deg_to_rad(pitch_max_deg)
	)
	await get_tree().process_frame

	Input.mouse_mode = mode_initial
	return {
		"ok": true,
		"yaw_delta": yaw_deg,
		"pitch_delta": pitch_deg,
		"orientation": _orientation_dict(),
	}

## Avance (touche W) jusqu'à moins d'un mètre du point monde visé, en
## réorientant la caméra vers lui à chaque frame physique. Seuls x et z
## comptent : la hauteur suit le terrain. Échoue si la cible n'est pas
## atteinte en "duree_max" secondes (obstacle sur la ligne droite, par ex.).
func _aller_vers(cmd: Dictionary) -> Dictionary:
	if _joueur == null or _bras_camera == null:
		return {"ok": false, "erreur": "joueur ou caméra introuvable dans la scène"}
	var camera: Node3D = _bras_camera.get_node_or_null("PitchPivot/SpringArm3D/Camera3D")
	if camera == null:
		return {"ok": false, "erreur": "Camera3D introuvable sous CameraPivot"}
	if not (cmd.has("x") and cmd.has("z")):
		return {"ok": false, "erreur": "usage : aller_vers <x> <y> <z> [duree_max_s]"}

	var cible := Vector2(_nombre(cmd, "x", 0.0), _nombre(cmd, "z", 0.0))
	var duree_max := _nombre(cmd, "duree_max", ALLER_VERS_DUREE_MAX_PAR_DEFAUT)
	var duree := 0.0
	var touche_tenue := false
	var distance := 0.0
	while true:
		var vers := cible - Vector2(_joueur.global_position.x, _joueur.global_position.z)
		distance = vers.length()
		if distance < ALLER_VERS_DISTANCE_ARRIVEE or duree >= duree_max:
			break
		# Même "avant" horizontal que player.gd : le -Z de la caméra.
		var avant := -camera.global_basis.z
		avant.y = 0.0
		_bras_camera.rotation.y += avant.signed_angle_to(Vector3(vers.x, 0.0, vers.y), Vector3.UP)
		if not touche_tenue:
			_envoyer_touche(KEY_W, true)
			touche_tenue = true
		await get_tree().physics_frame
		duree += get_physics_process_delta_time()
	if touche_tenue:
		_envoyer_touche(KEY_W, false)

	var resultat := {
		"ok": distance < ALLER_VERS_DISTANCE_ARRIVEE,
		"duree": duree,
		"distance_restante": distance,
		"position": _position_dict(),
	}
	if not resultat["ok"]:
		resultat["erreur"] = "cible non atteinte en %.1f s" % duree_max
	return resultat

## Téléporte directement le joueur (pas d'évènement : simple affectation
## d'état). Remet la vitesse à zéro pour éviter un comportement physique
## imprévisible juste après le déplacement.
func _teleporter(x: float, y: float, z: float) -> Dictionary:
	if _joueur == null:
		return {"ok": false, "erreur": "joueur introuvable dans la scène"}
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = Vector3(x, y, z)
	_joueur.reset_physics_interpolation()
	return {"ok": true, "position": _position_dict()}

## Attend "duree" secondes (temps simulé du moteur) sans toucher aux entrées.
func _attendre(duree: float) -> Dictionary:
	if duree < 0.0:
		return {"ok": false, "erreur": "durée négative invalide"}
	if duree > 0.0:
		await get_tree().create_timer(duree).timeout
	return {"ok": true, "duree": duree}

## Résumé textuel de l'arbre de scène (type + nom), profondeur et nombre de
## nœuds bornés pour rester lisible même avec un terrain/décor procédural.
func _resume_scene() -> Dictionary:
	var racine := get_tree().current_scene
	if racine == null:
		racine = get_tree().root
	var lignes: Array[String] = []
	var compte := {"n": 0}
	_decrire_noeud(racine, 0, lignes, compte)
	return {"ok": true, "nombre_noeuds": compte["n"], "arbre": "\n".join(lignes)}

func _decrire_noeud(noeud: Node, profondeur: int, lignes: Array[String], compte: Dictionary) -> void:
	if compte["n"] >= SCENE_NOEUDS_MAX:
		return
	lignes.append("\t".repeat(profondeur) + noeud.name + " (" + noeud.get_class() + ")")
	compte["n"] += 1
	if profondeur >= SCENE_PROFONDEUR_MAX:
		return
	for enfant in noeud.get_children():
		if compte["n"] >= SCENE_NOEUDS_MAX:
			lignes.append("\t".repeat(profondeur + 1) + "… (troncature : limite de nœuds atteinte)")
			return
		_decrire_noeud(enfant, profondeur + 1, lignes, compte)

## Capture d'écran du viewport. En --headless il n'y a aucun rendu réel :
## on renvoie une erreur propre plutôt que de planter.
func _capturer(chemin: String) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {
			"ok": false,
			"erreur": "capture impossible : mode --headless, aucun rendu disponible",
		}

	var vue := get_viewport()
	if vue == null:
		return {"ok": false, "erreur": "viewport introuvable"}

	var image := vue.get_texture().get_image()
	if image == null:
		return {"ok": false, "erreur": "impossible de récupérer l'image du viewport"}

	var erreur := image.save_png(chemin)
	if erreur != OK:
		return {"ok": false, "erreur": "échec d'écriture du fichier (code %d)" % erreur}
	return {"ok": true, "chemin": chemin}

## --- Fonctions utilitaires --------------------------------------------------

## Maintient une touche physique pressée pendant "duree" secondes (temps
## simulé) puis la relâche. N'empêche jamais la boucle de jeu d'avancer.
func _tenir_touche(touche: Key, duree: float) -> void:
	_envoyer_touche(touche, true)
	if duree > 0.0:
		await get_tree().create_timer(duree).timeout
	else:
		await get_tree().process_frame
	_envoyer_touche(touche, false)

## Injecte un évènement clavier physique (pressé ou relâché) dans le moteur.
func _envoyer_touche(touche: Key, pressee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = touche
	evenement.keycode = touche
	evenement.pressed = pressee
	Input.parse_input_event(evenement)

## Lit un champ numérique d'une commande, avec une valeur par défaut si le
## champ est absent ou n'est pas un nombre (jamais d'erreur de type).
func _nombre(cmd: Dictionary, cle: String, defaut: float) -> float:
	var valeur: Variant = cmd.get(cle, defaut)
	if typeof(valeur) == TYPE_FLOAT or typeof(valeur) == TYPE_INT:
		return float(valeur)
	return defaut

func _position_dict() -> Dictionary:
	if _joueur == null:
		return {}
	var p := _joueur.global_position
	return {"x": p.x, "y": p.y, "z": p.z}

func _vitesse_dict() -> Dictionary:
	if _joueur == null:
		return {}
	var v: Vector3 = _joueur.velocity
	return {"x": v.x, "y": v.y, "z": v.z}

func _orientation_dict() -> Dictionary:
	if _bras_camera == null:
		return {}
	var pitch_pivot: Node3D = _bras_camera.get_node_or_null("PitchPivot")
	return {
		"yaw_deg": rad_to_deg(_bras_camera.rotation.y),
		"pitch_deg": (rad_to_deg(pitch_pivot.rotation.x) if pitch_pivot != null else 0.0),
	}

## Nom de l'animation en cours sur le joueur (vide si introuvable).
func _animation_courante() -> String:
	if _joueur == null:
		return ""
	var lecteur: AnimationPlayer = _joueur.get_node_or_null("AnimationPlayer")
	if lecteur == null:
		return ""
	return lecteur.get_current_animation()

## Cherche récursivement le premier CharacterBody3D de l'arbre (le joueur).
func _trouver_joueur(depart: Node) -> CharacterBody3D:
	if depart is CharacterBody3D:
		return depart as CharacterBody3D
	for enfant in depart.get_children():
		var trouve := _trouver_joueur(enfant)
		if trouve != null:
			return trouve
	return null
