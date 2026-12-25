"""pack_unique.py <jeu.pck> <donnees.pck> <sortie.pck> [<correctif.pck>…] : réunit les paquets du jeu en un seul, pour la version des amis.
Les correctifs l'emportent, puis le premier paquet. Les images et les scènes remplacées depuis (plus aucun fichier « .import » ou « .remap » ne les cite)
sont laissées de côté. Même entrée, même sortie : l'empreinte affichée doit être la même partout."""
import hashlib, re, struct, sys


def lit(chemin):
    f = open(chemin, "rb")
    b = f.read(40)
    magie, version, _, _, _, drapeaux, base = struct.unpack("<4sIIIIIQ", b[:32])
    assert magie == b"GDPC" and version in (3, 4) and drapeaux == 2, "format inconnu : %s" % chemin
    f.seek(struct.unpack("<Q", b[32:40])[0])
    liste = {}
    for _ in range(struct.unpack("<I", f.read(4))[0]):
        n, = struct.unpack("<I", f.read(4))
        nom = f.read(n).rstrip(b"\0").decode("utf-8")
        place, taille = struct.unpack("<QQ", f.read(16))
        md5 = f.read(16)
        d, = struct.unpack("<I", f.read(4))
        assert d == 0, "fichier chiffré ou retiré : %s" % nom
        liste[nom[6:] if nom.startswith("res://") else nom] = (f, place + base, taille, md5)
    return liste


def contenu(e):
    e[0].seek(e[1])
    return e[0].read(e[2])


neuf, vieux = lit(sys.argv[1]), lit(sys.argv[2])
tout = dict(vieux)
tout.update(neuf)
for chemin in sys.argv[4:]:
    tout.update(lit(chemin))
cites = set()
for nom, e in tout.items():
    if nom.endswith((".import", ".remap")):
        cites.update(re.findall(r"res://(\.godot/(?:imported|exported)/[^\"\n]+)", contenu(e).decode("utf-8", "replace")))
garde = sorted(n for n in tout if not n.startswith((".godot/imported/", ".godot/exported/")) or n in cites)
absents = sorted(c for c in cites if c not in tout)

total = hashlib.sha256()
with open(sys.argv[3], "wb") as s:
    def ecrit(b):
        s.write(b)

    ALIGNE = 32
    ecrit(struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 7, 2, 2, 0, 0) + b"\0" * 64)
    ecrit(b"\0" * (-s.tell() % ALIGNE))
    base = s.tell()
    table = []
    for nom in garde:
        b = contenu(tout[nom])
        assert len(b) == tout[nom][2] and hashlib.md5(b).digest() == tout[nom][3], "abîmé : %s" % nom
        table.append((nom, s.tell() - base, len(b), tout[nom][3]))
        ecrit(b)
        ecrit(b"\0" * (-s.tell() % ALIGNE))
    fin = s.tell()
    ecrit(struct.pack("<I", len(table)))
    for nom, place, taille, md5 in table:
        n = nom.encode("utf-8")
        n += b"\0" * (-len(n) % 4)
        ecrit(struct.pack("<I", len(n)) + n + struct.pack("<QQ", place, taille) + md5 + struct.pack("<I", 0))
    s.seek(24)
    ecrit(struct.pack("<QQ", base, fin))
with open(sys.argv[3], "rb") as s:
    for morceau in iter(lambda: s.read(1 << 22), b""):
        total.update(morceau)
print(len(neuf), "+", len(vieux), "fichiers ->", len(garde), "gardés,", len(tout) - len(garde), "inutiles laissés de côté,",
      len(absents), "cités mais absents", absents[:5])
print("empreinte", total.hexdigest())
