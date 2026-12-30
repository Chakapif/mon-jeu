# Index compact des annotations Objaverse : une ligne JSON par fiche utile.
import gzip, json, sys, glob, os
src, dst = sys.argv[1], sys.argv[2]
n = k = 0
with open(dst, "w") as out:
    for f in sorted(glob.glob(os.path.join(src, "*.json.gz"))):
        d = json.load(gzip.open(f))
        for uid, a in d.items():
            n += 1
            lic = (a.get("license") or "").lower()
            th = (a.get("thumbnails") or {}).get("images") or []
            thumb = ""
            if th:
                th = sorted(th, key=lambda t: t.get("width", 0))
                for t in th:
                    if t.get("width", 0) >= 400: thumb = t.get("url", ""); break
                thumb = thumb or th[-1].get("url", "")
            u = a.get("user") or {}
            rec = dict(uid=uid, nom=a.get("name", ""), lic=lic, tri=a.get("faceCount") or 0,
                       anim=a.get("animationCount") or 0, likes=a.get("likeCount") or 0,
                       vues=a.get("viewCount") or 0, auteur=u.get("displayName", ""), compte=u.get("username", ""),
                       tags=[t.get("name", "") for t in a.get("tags") or []],
                       cats=[c.get("name", "") for c in a.get("categories") or []],
                       desc=(a.get("description") or "")[:400], thumb=thumb)
            out.write(json.dumps(rec, ensure_ascii=False) + "\n"); k += 1
print(n, k)
