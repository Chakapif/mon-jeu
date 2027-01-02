# Recherche stricte : vraies numérisations et auteurs sûrs d'abord, par famille.
import json, re, sys
FAM = json.load(open(sys.argv[1])); N = int(sys.argv[4])
LIC = {"cc0", "by", "by-nc", "by-nc-sa"}
BAN = re.compile(r"low[\s_-]?poly|lowpoly|styli[sz]ed|cartoon|toon|printable|3d[\s_-]?print|chibi|anime|kawaii|cute|funny|"
    r"pokemon|minecraft|fortnite|disney|pixar|zelda|mario|marvel|overwatch|skyrim|witcher|warcraft|genshin|roblox|lego|"
    r"fnaf|pubg|vr ?chat|vroid|mmd|furry|nsfw|nude|naked|sexy|hentai|bikini|voxel|origami|papercraft|robot|cyber|sci[\s_-]?fi|"
    r"demon|devil|zombie|undead|horror|toy|plush|keychain|logo|emoji|basemesh|base mesh|wip\b|test\b|untextured|no texture|"
    r"sculpt(ing)? (practice|study)|speed ?sculpt|homework|assignment|exercise|tutorial|balloon|candle|pendant|jewel|coin|medal|"
    r"vessel|ewer|vase|jug|cup\b|plate\b|bowl|spoon|button|badge|stamp|printing", re.I)
SCAN = re.compile(r"photogramm|3d ?scan|scanned|\bscan\b|taxiderm|stuffed|specimen|museum|reality ?capture|metashape|agisoft|"
    r"artec|lidar|naturalis|natural history|zoolog", re.I)
REEL = re.compile(r"realistic|realism|photoreal|photo-real|lifelike|real ?fur|fur\b|hair ?card|groom|xgen|substance|pbr|zbrush|marmoset|detailed|high ?poly|hd\b|4k|8k|scan", re.I)
cap3d = {}
for l in open(sys.argv[2].replace("fiches", "cap3d")):
    r = json.loads(l); cap3d[r["uid"]] = r
comp = {f: (re.compile(d["mots"], re.I), re.compile(d["sauf"], re.I) if d.get("sauf") else None) for f, d in FAM.items()}
res = {f: [] for f in FAM}
for l in open(sys.argv[2]):
    a = json.loads(l)
    if a["lic"] not in LIC or a["tri"] <= 5000 or a["uid"] not in cap3d: continue
    if "wildmesh" in (a["auteur"] + a["compte"]).lower().replace(" ", ""): continue
    txt = a["nom"] + " " + " ".join(a["tags"])
    if BAN.search(txt): continue
    for f, (m, sauf) in comp.items():
        if not m.search(a["nom"]): continue
        if FAM[f].get("cats") and not set(a["cats"]) & set(FAM[f]["cats"]): continue
        if sauf and sauf.search(txt): continue
        scan = bool(SCAN.search(txt + " " + a["auteur"] + " " + a["desc"][:200]))
        if FAM[f].get("scan") and not scan: continue
        a2 = dict(a, cap3d=cap3d[a["uid"]], scan=scan)
        reel = bool(REEL.search(txt))
        if FAM[f].get("reel") and not (scan or reel): continue
        a2["pop"] = a["likes"] + a["vues"] / 100 + (300 if scan else 0) + (200 if reel else 0) + (150 if a["anim"] else 0) + min(a["tri"], 500000) / 5000
        res[f].append(a2)
out = {}
for f, L in res.items():
    L.sort(key=lambda x: -x["pop"]); out[f] = L[:N]
    print(f, len(L), [x["nom"][:28] for x in L[:5]], file=sys.stderr)
json.dump(out, open(sys.argv[3], "w"), ensure_ascii=False)
