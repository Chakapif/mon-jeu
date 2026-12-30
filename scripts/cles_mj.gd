extends RefCounted
## =============================================================================
## cles_mj.gd — Les clés des maîtres du jeu (MJ) : qui peut lancer une commande qui
## change la partie, et quels objets de MJ sont vrais
## =============================================================================
## Mode d'emploi : scripts/README_cles_mj.md. Ce que Godot fournit, rien d'autre :
## Crypto (generate_rsa, sign, verify, generate_random_bytes) et CryptoKey.
##
## - La clé privée d'un MJ est créée par le jeu (F1, « Créer ma clé de MJ ») dans
##   user://mj/cle_privee.key, en clair, et n'en sort jamais : ni journal, ni partie,
##   ni chat, ni porte MCP. Ce fichier ne l'écrit qu'à cet endroit et ne la lit que là.
## - La liste publique est data/cles_mj.json : une ligne par MJ (pseudo public, date,
##   état, clé publique). Retirer la ligne retire le droit.
## - Au lancement (Sauvegarde._ready), 32 octets tirés au hasard sont signés par la clé
##   locale puis vérifiés avec la liste : mode MJ, ou mode joueur.
## - Le verrou ne s'allume que si « verrou_allume » est vrai dans cles_mj.json ET que la
##   liste a ses deux MJ actifs. Avant, il tourne à blanc : rien n'est refusé, le journal
##   dit ce qui l'aurait été.
## - Une clé d'essai ne se pose que par un script de test (poser_pour_essai), jamais par
##   une option, un fichier, le chat ou la porte.

const LISTE := "res://scripts/bdd/data/cles_mj.json"
const CLASSEMENT := "res://scripts/bdd/data/commandes_mj.json"
const DOSSIER := "user://mj"
const NOM_CLE := "cle_privee.key"
const TAILLE_CLE := 3072
const MJ_ATTENDUS := 2
const REFUS := "Réservé aux maîtres du jeu"
const LIBRE := "libre"
const MJ := "mj"
## D'où vient une commande. « jeu » : le code du jeu (histoire, découverte), toujours permis.
const ORIGINES := ["clavier", "porte", "bouton", "jeu"]
const DEFI := "mon-jeu/mj/lancement/"  # ce qui est signé ne sert qu'à ça
const OBJET := "mon-jeu/mj/objet/"
const PSEUDO := "^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})$"  # un nom de compte GitHub
const DATE := "^\\d{4}-\\d{2}-\\d{2}$"
## Les fichiers livrés dont chaque ligne de commande est un bouton (lus dans res://).
const BOUTONS := "res://scripts/bdd/data/a_tester.json"
const FICHES := "res://scripts/bdd/data/fiches_essais"
## Les scripts qui peuvent poser une clé d'essai : des tests et des pilotes, lancés par -s.
const SCRIPTS_D_ESSAI := ["res://scripts/test_", "res://outils/"]


## La liste publique, lue et vérifiée. Ne garde que des clés publiques.
class Verificateur:
	var lignes: Array = []   # [{"pseudo", "date", "etat", "cle": CryptoKey}]
	var erreurs: Array = []

	func _init(entrees: Variant) -> void:
		if not entrees is Array:
			erreurs.append("« mj » doit être une liste")
			return
		var vus := {}
		for e: Variant in entrees:
			var raison := _refus(e, vus)
			if raison != "":
				erreurs.append(raison)
				continue
			var cle := CryptoKey.new()
			if cle.load_from_string(str(e["cle"]), true) != OK or not cle.is_public_only():
				erreurs.append("%s : clé publique illisible" % e["pseudo"])
				continue
			vus[str(e["pseudo"]).to_lower()] = true
			lignes.append({"pseudo": str(e["pseudo"]), "date": str(e["date"]), "etat": str(e.get("etat", "active")), "cle": cle})

	static func _refus(e: Variant, vus: Dictionary) -> String:
		if not e is Dictionary:
			return "une ligne n'est pas un objet"
		var pseudo := str(e.get("pseudo", ""))
		if not RegEx.create_from_string(PSEUDO).search(pseudo):
			return "pseudo absent ou illisible : « %s »" % pseudo.left(40)
		if vus.has(pseudo.to_lower()):
			return "%s : deux fois" % pseudo
		if not RegEx.create_from_string(DATE).search(str(e.get("date", ""))):
			return "%s : date absente (AAAA-MM-JJ)" % pseudo
		if str(e.get("etat", "active")) not in ["active", "perdue"]:
			return "%s : état « active » ou « perdue »" % pseudo
		var cle := str(e.get("cle", ""))
		if "PRIVATE" in cle or not cle.begins_with("-----BEGIN PUBLIC KEY-----"):
			return "%s : ce n'est pas une clé publique" % pseudo
		return ""

	func actives() -> int:
		return lignes.filter(func(l: Dictionary) -> bool: return l["etat"] == "active").size()

	## Le pseudo du MJ dont la clé a fait [param signature], "" sinon. [param pour_ouvrir] :
	## seules les clés actives ouvrent le mode MJ ; une clé « perdue » garde ses objets.
	func reconnait(donnees: PackedByteArray, signature: PackedByteArray, pour_ouvrir: bool) -> String:
		if signature.is_empty():
			return ""
		var hache := empreinte(donnees)
		var crypto := Crypto.new()
		for l: Dictionary in lignes:
			if pour_ouvrir and l["etat"] != "active":
				continue
			if crypto.verify(HashingContext.HASH_SHA256, hache, signature, l["cle"]):
				return l["pseudo"]
		return ""

	static func empreinte(donnees: PackedByteArray) -> PackedByteArray:
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(donnees)
		return h.finish()


static var _pret := false
static var _verif: Verificateur
static var _verrou_voulu := false
static var _pseudo := ""          # non vide : mode MJ
static var _cle: CryptoKey        # la clé privée locale, en mémoire seulement
static var _dossier := DOSSIER
static var _classement := {}
static var _boutons := {}
static var _d_essai := false
static var _signe: CanvasLayer


## Au lancement : lit la liste, fait signer le défi, ouvre ou non le mode MJ.
static func demarrer(arbre: SceneTree = null) -> void:
	_pret = true
	var lue: Variant = JSON.parse_string(FileAccess.get_file_as_string(LISTE)) if not _d_essai else null
	if not _d_essai:
		lue = lue if lue is Dictionary else {}
		_verif = Verificateur.new(lue.get("mj", []))
		_verrou_voulu = lue.get("verrou_allume", false) == true
	for e: String in _verif.erreurs:
		noter("liste publique : ligne écartée, %s" % e)
	_lire_classement()
	_cle = _charger_cle()
	_pseudo = defi(_cle, _verif) if _cle != null else ""
	if _pseudo != "":
		noter("mode MJ ouvert : %s" % _pseudo)
	elif _cle != null:
		noter("mode MJ refusé : la clé de ce PC n'est pas dans la liste publique")
	else:
		noter("mode joueur : pas de clé de MJ sur ce PC")
	noter("verrou %s (%d MJ sur %d dans la liste)" % ["allumé" if verrou_allume() else "à blanc", _verif.actives(), MJ_ATTENDUS])
	_montrer_le_signe(arbre)


static func _assurer() -> void:
	if not _pret:
		demarrer(Engine.get_main_loop() as SceneTree)


## Signe 32 octets tirés au hasard, puis cherche la clé publique qui les reconnaît.
## Une signature ne sert qu'une fois : le prochain défi tire d'autres octets.
static func defi(cle: CryptoKey, verif: Verificateur) -> String:
	if cle == null or cle.is_public_only() or verif == null:
		return ""
	var donnees := DEFI.to_utf8_buffer() + Crypto.new().generate_random_bytes(32)
	return verif.reconnait(donnees, signer(cle, donnees), true)


static func signer(cle: CryptoKey, donnees: PackedByteArray) -> PackedByteArray:
	return Crypto.new().sign(HashingContext.HASH_SHA256, Verificateur.empreinte(donnees), cle)


static func est_mj() -> bool:
	_assurer()
	return _pseudo != ""


static func pseudo() -> String:
	_assurer()
	return _pseudo


static func verrou_allume() -> bool:
	return _verrou_voulu and _verif != null and _verif.actives() >= MJ_ATTENDUS


# --- Les commandes ----------------------------------------------------------------

static func _lire_classement() -> void:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(CLASSEMENT))
	_classement = {}
	if lu is Dictionary:
		for nom: Variant in lu.get(LIBRE, []):
			_classement[str(nom)] = LIBRE
		for nom: Variant in lu.get(MJ, []):
			_classement[str(nom)] = MJ


## « libre », « mj », ou "" si personne ne l'a classée (elle est alors traitée en MJ).
static func classe(nom: String) -> String:
	_assurer()
	return _classement.get(nom, "")


## "" si la commande peut partir, sinon la phrase à répondre. Écrit au journal chaque
## commande de MJ, et à blanc ce qui aurait été refusé.
static func refus(nom: String, origine: String, ligne := "") -> String:
	_assurer()
	if classe(nom) == LIBRE or origine == "jeu":
		return ""
	if origine == "bouton" and est_un_bouton(ligne):
		return ""
	if _pseudo != "":
		noter("commande de MJ : /%s (%s), par %s" % [nom, _origine(origine), _pseudo])
		return ""
	if not verrou_allume():
		noter("à blanc : aurait refusé /%s (%s%s)" % [nom, _origine(origine), "" if classe(nom) != "" else ", non classée"])
		return ""
	noter("refusé : /%s (%s)" % [nom, _origine(origine)])
	return REFUS


static func _origine(origine: String) -> String:
	return origine if origine in ORIGINES else "origine non dite"


## Vrai si [param ligne] est mot pour mot la commande d'un bouton livré avec le jeu.
## Le fichier local du joueur (a_tester.jsonl) n'y compte pas.
static func est_un_bouton(ligne: String) -> bool:
	if _boutons.is_empty():
		_boutons = {"": false}
		_relever_boutons(JSON.parse_string(FileAccess.get_file_as_string(BOUTONS)))
		for f: String in DirAccess.get_files_at(FICHES):
			if f.ends_with(".json"):
				_relever_boutons(JSON.parse_string(FileAccess.get_file_as_string(FICHES.path_join(f))))
	return _boutons.has(_net(ligne)) and ligne.strip_edges() != ""


static func _relever_boutons(v: Variant) -> void:
	if v is Dictionary:
		for k: Variant in v:
			if k in ["commande", "retour"] and v[k] is String and str(v[k]).begins_with("/"):
				_boutons[_net(v[k])] = true
			else:
				_relever_boutons(v[k])
	elif v is Array:
		for w: Variant in v:
			_relever_boutons(w)


static func _net(ligne: String) -> String:
	return " ".join(ligne.strip_edges().split(" ", false))


# --- La clé de ce PC ----------------------------------------------------------------

static func _chemin_cle() -> String:
	return _dossier.path_join(NOM_CLE)


static func _charger_cle() -> CryptoKey:
	if not FileAccess.file_exists(_chemin_cle()):
		return null
	var cle := CryptoKey.new()
	if cle.load(_chemin_cle()) != OK or cle.is_public_only():
		noter("clé de ce PC illisible : le mode MJ reste fermé")
		return null
	return cle


static func a_une_cle() -> bool:
	_assurer()
	return _cle != null


## Crée la paire de clés de ce PC. Jamais par-dessus une clé qui existe : elle serait
## perdue. Rend la clé publique, à recopier dans data/cles_mj.json par une PR.
static func creer_cle() -> Dictionary:
	_assurer()
	if FileAccess.file_exists(_chemin_cle()):
		return {"ok": false, "texte": "Ce PC a déjà une clé de MJ : elle n'est pas remplacée.", "publique": cle_publique()}
	DirAccess.make_dir_recursive_absolute(_dossier)
	var cle := Crypto.new().generate_rsa(TAILLE_CLE)
	if cle == null or cle.save(_chemin_cle()) != OK:
		noter("clé de MJ : création ratée")
		return {"ok": false, "texte": "La clé n'a pas pu être enregistrée.", "publique": ""}
	FileAccess.set_unix_permissions(ProjectSettings.globalize_path(_chemin_cle()),
		FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	_cle = cle
	_pseudo = defi(_cle, _verif)
	noter("clé de MJ créée sur ce PC ; la clé publique est à ajouter à la liste")
	return {"ok": true, "texte": "Clé créée. Copie la clé publique et ajoute-la à data/cles_mj.json par une PR.",
		"publique": cle_publique()}


## La clé publique de ce PC (PEM), "" s'il n'en a pas. Jamais la privée.
static func cle_publique() -> String:
	_assurer()
	return _cle.save_to_string(true) if _cle != null else ""


## Ce que dit /mj : l'état, sans aucune clé.
static func etat() -> String:
	_assurer()
	return "%s ; verrou %s (%d MJ sur %d) ; %s ; clé d'essai : %s" % [
		"mode MJ : " + _pseudo if _pseudo != "" else "mode joueur",
		"allumé" if verrou_allume() else "à blanc", _verif.actives(), MJ_ATTENDUS,
		"ce PC a une clé" if _cle != null else "ce PC n'a pas de clé",
		"posée par un test" if _d_essai else "aucune"]


# --- Les objets de MJ -------------------------------------------------------------

## Ce que couvre la signature d'un objet : son identité, ses valeurs, son exemplaire,
## sa partie, son MJ et sa date. JSON aux clés triées : le même objet, les mêmes octets.
static func donnees_objet(e: Dictionary) -> PackedByteArray:
	var valeurs: Variant = _canonique(e.get("valeurs", {}))
	return (OBJET + JSON.stringify([str(e.get("cle", "")), valeurs, str(e.get("exemplaire", "")),
		str(e.get("partie", "")), str(e.get("mj", "")), str(e.get("date", ""))], "", true)).to_utf8_buffer()


## Relu de la partie, 1 devient 1.0 (JSON) : un nombre entier s'écrit toujours sans virgule.
static func _canonique(v: Variant) -> Variant:
	if v is float and is_finite(v) and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Dictionary:
		var d := {}
		for k: Variant in v:
			d[str(k)] = _canonique(v[k])
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _canonique(x))
	return v


## Une fiche d'objet signée par la clé de ce PC, {} hors du mode MJ.
static func signer_objet(cle_objet: String, valeurs: Dictionary, partie: String) -> Dictionary:
	_assurer()
	if _pseudo == "" or _cle == null:
		return {}
	var e := {"cle": cle_objet, "valeurs": valeurs, "exemplaire": Crypto.new().generate_random_bytes(16).hex_encode(),
		"partie": partie, "mj": _pseudo, "date": Time.get_date_string_from_system()}
	e["signature"] = Marshalls.raw_to_base64(signer(_cle, donnees_objet(e)))
	noter("objet signé : %s, exemplaire %s, par %s" % [cle_objet, e["exemplaire"].left(8), _pseudo])
	return e


## Range les fiches : {"bons": [...], "de_cote": [{"fiche", "raison"}]}. Rien n'est détruit.
static func examiner_objets(fiches: Array, partie: String) -> Dictionary:
	_assurer()
	var bons := []
	var de_cote := []
	var vus := {}
	for f: Variant in fiches:
		var raison := _raison_objet(f, partie, vus)
		if raison == "":
			bons.append(f)
			vus[str(f["exemplaire"])] = true
		else:
			de_cote.append({"fiche": f, "raison": raison})
	return {"bons": bons, "de_cote": de_cote}


static func _raison_objet(f: Variant, partie: String, vus: Dictionary) -> String:
	if not f is Dictionary or not f.get("signature") is String or str(f["signature"]) == "":
		return "sans signature"
	if vus.has(str(f.get("exemplaire", ""))):
		return "doublon d'un exemplaire"
	if str(f.get("partie", "")) != partie:
		return "venu d'une autre partie"
	var signature := Marshalls.base64_to_raw(str(f["signature"]))
	if _verif.reconnait(donnees_objet(f), signature, false) != str(f.get("mj", "")) or str(f.get("mj", "")) == "":
		return "signature fausse"
	return ""


## Le registre des objets de MJ, rangé avec le compte de la partie (Sauvegarde.ranger) :
## {"partie": identifiant, "objets": [fiches signées], "de_cote": [{"fiche", "raison", "date"}]}.
## Jamais de clé dedans. À blanc, rien ne bouge : le journal dit ce qui serait mis de côté.
const MORCEAU := "cles_mj"
static var _partie := ""
static var _objets: Array = []
static var _de_cote: Array = []


static func brancher(sauvegarde: Node) -> void:
	sauvegarde.ranger(MORCEAU, func() -> Variant: return registre(),
		func(valeur: Variant) -> void: relire(valeur), sauvegarde.COMPTE)


static func registre() -> Dictionary:
	return {"partie": _partie, "objets": _objets.duplicate(true), "de_cote": _de_cote.duplicate(true)}


static func partie() -> String:
	if _partie == "":
		_partie = Crypto.new().generate_random_bytes(16).hex_encode()
		noter("partie : identifiant donné %s" % _partie.left(8))
	return _partie


## À chaque partie relue : son identifiant (une vieille partie en reçoit un), puis chaque
## objet signé est revu. Ce qui ne colle pas est mis de côté, jamais détruit.
static func relire(valeur: Variant) -> void:
	_assurer()
	var lu: Dictionary = valeur if valeur is Dictionary else {}
	_partie = str(lu.get("partie", "")) if RegEx.create_from_string("^[0-9a-f]{32}$").search(str(lu.get("partie", ""))) else ""
	partie()
	_de_cote = (lu.get("de_cote", []) as Array).duplicate(true) if lu.get("de_cote") is Array else []
	var fiches: Array = lu.get("objets", []) if lu.get("objets") is Array else []
	var vus := examiner_objets(fiches, _partie)
	for d: Dictionary in vus["de_cote"]:
		var cle: String = str(d["fiche"].get("cle", "?")) if d["fiche"] is Dictionary else "?"
		if not verrou_allume():
			noter("à blanc : aurait mis de côté %s (%s)" % [cle, d["raison"]])
		else:
			noter("objet mis de côté : %s (%s)" % [cle, d["raison"]])
			_dire_a_l_ecran("Objet de MJ mis de côté : %s (%s). Il n'est pas perdu." % [cle, d["raison"]])
	if verrou_allume():
		_objets = vus["bons"]
		for d: Dictionary in vus["de_cote"]:
			_de_cote.append({"fiche": d["fiche"], "raison": d["raison"], "date": Time.get_datetime_string_from_system()})
	else:
		_objets = fiches.duplicate(true)


## Un objet vient d'être donné par une commande : en mode MJ, il est signé et inscrit.
static func objet_donne(cle_objet: String, quantite: int) -> void:
	var fiche := signer_objet(cle_objet, {"quantite": quantite}, partie())
	if fiche.is_empty():
		noter("objet donné par commande, sans signature (pas de mode MJ) : %s ×%d" % [cle_objet, quantite])
		return
	_objets.append(fiche)


## /mj_signer_anciens : en mode MJ, signe une fois ce qui est de côté (vieille partie,
## clé retirée), puis le remet au registre. Rien ne se perd.
static func signer_anciens() -> String:
	if not est_mj():
		return REFUS
	var signes := 0
	for d: Variant in _de_cote:
		var fiche: Dictionary = d.get("fiche", {}) if d is Dictionary and d.get("fiche") is Dictionary else {}
		var nouvelle := signer_objet(str(fiche.get("cle", "?")), fiche.get("valeurs", {}) if fiche.get("valeurs") is Dictionary else {}, partie())
		if not nouvelle.is_empty():
			_objets.append(nouvelle)
			signes += 1
	_de_cote = []
	noter("signer les anciens : %d objet(s) signé(s) par %s" % [signes, _pseudo])
	return "%d objet(s) de côté signé(s) et remis au registre" % signes


static func _dire_a_l_ecran(texte: String) -> void:
	var arbre := Engine.get_main_loop() as SceneTree
	var terminal: Node = arbre.get_first_node_in_group("terminal") if arbre != null else null
	if terminal != null and terminal.has_method("noter"):
		terminal.noter(texte)


## Les objets réservés aux MJ (« mj_seulement » dans leur fiche du catalogue) ne
## s'équipent qu'en mode MJ. À blanc : permis, et noté.
static func peut_equiper(objet: Dictionary) -> bool:
	if not objet.get("mj_seulement", false) or est_mj():
		return true
	if not verrou_allume():
		noter("à blanc : aurait refusé d'équiper %s (réservé aux MJ)" % objet.get("id", "?"))
		return true
	noter("refusé : %s ne s'équipe qu'en mode MJ" % objet.get("id", "?"))
	return false


# --- Pour les tests seulement -----------------------------------------------------

## Vrai si [param boucle] est un script de test ou un pilote lancé par -s. Une partie
## ouverte normalement (éditeur, godot --path ., version exportée) a une boucle sans script.
static func permis_d_essai(boucle: MainLoop) -> bool:
	var script: Script = boucle.get_script() if boucle != null else null
	if script == null:
		return false
	return SCRIPTS_D_ESSAI.any(func(debut: String) -> bool: return script.resource_path.begins_with(debut))


## Pose une liste et un dossier de clé d'essai. Refusé, et noté, hors d'un script de test.
static func poser_pour_essai(entrees: Array, dossier: String, verrou := true) -> bool:
	if not permis_d_essai(Engine.get_main_loop()):
		noter("clé d'essai refusée : la partie n'est pas un script de test")
		return false
	_d_essai = true
	_verif = Verificateur.new(entrees)
	_verrou_voulu = verrou
	_dossier = dossier
	demarrer(Engine.get_main_loop() as SceneTree)
	return true


# --- Le journal et l'écran -----------------------------------------------------------

## Une ligne au journal de partie, catégorie « mj ». Jamais une clé ni un morceau de clé.
static func noter(message: String) -> void:
	var arbre := Engine.get_main_loop() as SceneTree
	var debug: Node = arbre.root.get_node_or_null("Debug") if arbre != null else null
	if debug != null:
		debug.noter("mj", message)


## Un petit « MJ » discret en haut à droite, en mode MJ seulement.
static func _montrer_le_signe(arbre: SceneTree) -> void:
	if is_instance_valid(_signe):
		_signe.queue_free()
	if _pseudo == "" or arbre == null or DisplayServer.get_name() == "headless":
		return
	_signe = CanvasLayer.new()
	_signe.name = "SigneMJ"
	_signe.layer = 90
	var mot := Label.new()
	mot.text = "MJ"
	mot.tooltip_text = "Mode maître du jeu : %s" % _pseudo
	mot.modulate = Color(1, 1, 1, 0.45)
	mot.add_theme_font_size_override("font_size", 12)
	mot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mot.position += Vector2(-28, 4)
	_signe.add_child(mot)
	arbre.root.add_child.call_deferred(_signe)
