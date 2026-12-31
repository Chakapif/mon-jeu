"""Prend les os et les muscles de `os_bp3d.txt` dans l'archive publique de BodyParts3D
(© The Database Center for Life Science, CC-BY 4.0), sans la télécharger en entier :
python3 -I outils/squelettes/prendre_os.py <atelier> [liste, os_bp3d.txt sans rien]"""
import io, os, struct, sys, time, urllib.request, zipfile, zlib

ARCHIVE = 'https://dbarchive.biosciencedbc.jp/data/bodyparts3d/LATEST/isa_BP3D_4.0_obj_99.zip'
ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(sys.argv[1], 'neuf', 'obj')


def morceau(debut, fin):
    demande = urllib.request.Request(ARCHIVE, headers={'Range': f'bytes={debut}-{fin - 1}'})
    reponse = urllib.request.urlopen(demande, timeout=300)
    assert reponse.status == 206, reponse.status
    return reponse.read()


class Distant(io.RawIOBase):
    """l'archive lue à distance : juste de quoi en connaître la table"""
    def __init__(self):
        tete = urllib.request.urlopen(urllib.request.Request(ARCHIVE, method='HEAD'), timeout=60)
        self.taille, self.place = int(tete.headers['Content-Length']), 0

    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.place

    def seek(self, ou, base=0):
        self.place = ou + (0, self.place, self.taille)[base]
        return self.place

    def read(self, n=-1):
        n = self.taille - self.place if n < 0 else min(n, self.taille - self.place)
        if n == 0:
            return b''
        self.place += n
        return morceau(self.place - n, self.place)


os.makedirs(SORTIE, exist_ok=True)
LISTE = sys.argv[2] if len(sys.argv) > 2 else ICI + '/os_bp3d.txt'
voulus = {l.split('\t')[0] for l in open(LISTE, encoding='utf-8') if '\t' in l}
table = sorted((i.header_offset, i.compress_size, i.file_size, os.path.basename(i.filename)[:-4]) for i in zipfile.ZipFile(Distant()).infolist())
suivant = {a[0]: b[0] for a, b in zip(table, table[1:])}
lots = []
for ligne in table:
    if ligne[3] not in voulus or os.path.exists(f'{SORTIE}/{ligne[3]}.obj'):
        continue
    fin = suivant.get(ligne[0], ligne[0] + ligne[1] + 400)
    if lots and ligne[0] - lots[-1][1] < 400000:
        lots[-1][1] = fin
        lots[-1][2].append(ligne)
    else:
        lots.append([ligne[0], fin, [ligne]])
for debut, fin, lignes in lots:
    octets = morceau(debut, fin)
    for ou, serre, taille, nom in lignes:
        q = ou - debut
        assert octets[q:q + 4] == b'PK\3\4'
        methode, = struct.unpack('<H', octets[q + 8:q + 10])
        a, b = struct.unpack('<HH', octets[q + 26:q + 30])
        brut = octets[q + 30 + a + b:q + 30 + a + b + serre]
        brut = zlib.decompress(brut, -15) if methode == 8 else brut
        assert len(brut) == taille
        open(f'{SORTIE}/{nom}.obj', 'wb').write(brut)
    print(len(octets) // 1024, 'Ko', flush=True)
    time.sleep(2)
print(len(os.listdir(SORTIE)), 'fichiers')
