"""Règle l'import de Godot pour les personnages des mines. À lancer après fabriquer.py, avant Godot :

  python3 reglages_import.py

Un os immobile garde sa piste, sinon il resterait dans la pose du geste d'avant. Les gestes qui se
répètent sont en boucle. Les images sont comprimées pour la carte graphique. Les identifiants
déjà donnés par Godot sont gardés."""

import json
import os
import re

ICI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "mines", "personnages")
BOUCLES = ("Idle", "Walk", "Run", "Jump", "charge", "sonne", "Parler", "Repos", "Marche")
MODELE = {"nodes/root_type": "", "nodes/root_name": "", "nodes/root_script": None, "mesh_library/use_node_names_as_mesh_names": False,
	"mesh_library/create_categories_from_hierarchy": False, "array_mesh/deduplicate_surfaces": True, "nodes/apply_root_scale": True,
	"nodes/root_scale": 1.0, "nodes/import_as_skeleton_bones": False, "nodes/use_name_suffixes": False, "nodes/use_node_type_suffixes": False,
	"meshes/ensure_tangents": True, "meshes/generate_lods": True, "meshes/create_shadow_meshes": True, "meshes/light_baking": 0,
	"meshes/lightmap_texel_size": 0.2, "meshes/force_disable_compression": False, "skins/use_named_skins": True, "animation/import": True,
	"animation/fps": 30, "animation/trimming": False, "animation/remove_immutable_tracks": False, "animation/import_rest_as_RESET": False,
	"import_script/path": "", "materials/extract": 0, "materials/extract_format": 0, "materials/extract_path": "", "_subresources": {},
	"gltf/naming_version": 2, "gltf/embedded_image_handling": 1, "gltf/texture_map_mode": 1}
IMAGE = {"compress/mode": 2, "compress/high_quality": True, "compress/high_quality_mode": 0, "compress/lossy_quality": 0.7, "compress/uastc_level": 0,
	"compress/rdo_quality_loss": 0.0, "compress/hdr_compression": 1, "compress/normal_map": 0, "compress/channel_pack": 0, "mipmaps/generate": True,
	"mipmaps/limit": -1, "mipmaps/preserve_alpha_test_coverage": False, "mipmaps/alpha_test_threshold": 0.5, "roughness/mode": 0,
	"roughness/src_normal": "", "process/channel_remap/red": 0, "process/channel_remap/green": 1, "process/channel_remap/blue": 2,
	"process/channel_remap/alpha": 3, "process/fix_alpha_border": True, "process/premult_alpha": False, "process/normal_map_invert_y": False,
	"process/hdr_as_srgb": False, "process/hdr_clamp_exposure": False, "process/size_limit": 0, "detect_3d/compress_to": 0}


def gestes(chemin):
	octets = open(chemin, "rb").read()
	j = json.loads(octets[20:20 + int.from_bytes(octets[12:16], "little")])
	return [a["name"] for a in j.get("animations", [])]


def regler(chemin):
	fiche = chemin + ".import"
	ancien = open(fiche).read() if os.path.exists(fiche) else ""
	if chemin.endswith(".glb"):
		en_boucle = {g: {"settings/loop_mode": 1} for g in gestes(chemin) if g in BOUCLES}
		reglages = {**MODELE, "_subresources": {"animations": en_boucle} if en_boucle else {}}
		tete = '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n'
	else:
		relief = "_relief" in chemin
		reglages = {**IMAGE, "compress/normal_map": 1 if relief else 0, "compress/high_quality": not relief,
			"mipmaps/preserve_alpha_test_coverage": "_poils" in chemin, "mipmaps/alpha_test_threshold": 0.45 if "_poils" in chemin else 0.5}
		tete = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n'
	if "[params]" in ancien:
		tete = ancien[:ancien.index("[params]")]
	else:
		tete += '\n[deps]\n\nsource_file="res://assets/mines/personnages/%s"\n\n' % os.path.basename(chemin)
	lignes = ["%s=%s" % (k, json.dumps(v)) for k, v in reglages.items()]
	neuf = tete + "[params]\n\n" + "\n".join(lignes) + "\n"
	if re.sub(r"\s", "", neuf) != re.sub(r"\s", "", ancien):
		with open(fiche, "w") as f:
			f.write(neuf)
		return True
	return False


if __name__ == "__main__":
	print(sum(regler(os.path.join(ICI, x)) for x in sorted(os.listdir(ICI)) if x.endswith((".glb", ".webp"))), "réglages écrits")
