"""fabrique.py : range les scènes de la vidéo dans scenes.pck, à poser par-dessus le jeu le temps du tournage."""
import hashlib, os, struct, sys
ICI = os.path.dirname(os.path.abspath(__file__)); PROJET = os.path.join(ICI, "../../projet")
noms = ["_boulots.gd", "_carton.gd", "_cascade.gd", "_prepa_moteurs.gd", "_prises.gd", "_pub.gd", "_pub.tscn", "_pub2.gd", "_pub2.tscn", "_pub_banc.gd", "_pub_boulots.gd",
    "_pub_film.gd", "_pub_taxi.gd", "_pub_ville.res"]
noms = ["tests/" + n for n in noms] + sys.argv[1:]        # en plus : des fichiers du jeu corrigés depuis sa dernière version (shaders)
s = bytearray(struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 7, 2, 2, 0, 0) + b"\0" * 64)
s += b"\0" * (-len(s) % 32); base = len(s); table = []
for n in noms:
    b = open(os.path.join(PROJET, n), "rb").read()
    table.append((n, len(s) - base, len(b), hashlib.md5(b).digest())); s += b; s += b"\0" * (-len(s) % 32)
fin = len(s); s += struct.pack("<I", len(table))
for n, place, taille, md5 in table:
    n = n.encode(); n += b"\0" * (-len(n) % 4)
    s += struct.pack("<I", len(n)) + n + struct.pack("<QQ", place, taille) + md5 + struct.pack("<I", 0)
s[24:40] = struct.pack("<QQ", base, fin)
open(os.path.join(ICI, "scenes.pck"), "wb").write(s)
print(len(table), "fichiers,", len(s), "octets")
