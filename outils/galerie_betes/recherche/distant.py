# Fichier distant lisible par morceaux (requêtes Range), pour zipfile.
import io, urllib.request
class Distant(io.RawIOBase):
    def __init__(self, url, bloc=1 << 20):
        self.url, self.pos, self.bloc, self.cache = url, 0, bloc, {}
        r = urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=60)
        self.taille = int(r.headers["Content-Length"]); self.url = r.url
    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos
    def seek(self, off, whence=0):
        self.pos = off if whence == 0 else self.pos + off if whence == 1 else self.taille + off
        return self.pos
    def _bloc(self, i):
        if i not in self.cache:
            a = i * self.bloc; b = min(self.taille, a + self.bloc) - 1
            req = urllib.request.Request(self.url, headers={"Range": f"bytes={a}-{b}"})
            for essai in range(4):
                try:
                    self.cache[i] = urllib.request.urlopen(req, timeout=120).read(); break
                except Exception:
                    if essai == 3: raise
            if len(self.cache) > 64: self.cache.pop(next(iter(self.cache)))
        return self.cache[i]
    def read(self, n=-1):
        if n < 0: n = self.taille - self.pos
        n = max(0, min(n, self.taille - self.pos)); out = bytearray()
        while n > 0:
            i, o = divmod(self.pos, self.bloc); d = self._bloc(i)[o:o + n]
            out += d; self.pos += len(d); n -= len(d)
        return bytes(out)
    def readinto(self, b):
        d = self.read(len(b)); b[:len(d)] = d; return len(d)
    def plage(self, a, n):
        req = urllib.request.Request(self.url, headers={"Range": f"bytes={a}-{a+n-1}"})
        return urllib.request.urlopen(req, timeout=300).read()
