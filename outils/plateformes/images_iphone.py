"""images_iphone.py <projet> <sortie.pck> <paquet de l'iPhone> [<correctif.pck>…] : les images que l'iPhone ne sait pas lire, refaites pour lui.

Les mises à jour du jeu portent des images pour ordinateur (s3tc, bptc). Un téléphone lit etc2 et astc : l'import fabrique déjà les deux, il suffit de
prendre les bonnes dans « .godot/imported ». Le petit paquet obtenu se donne en dernier à pack_unique.py."""
import hashlib, re, struct, sys

PROJET, SORTIE = sys.argv[1], sys.argv[2]


def imports(chemin):
    """Les fichiers « .import » d'un paquet, avec leur texte."""
    with open(chemin, "rb") as f:
        entete = f.read(40)
        base = struct.unpack("<4sIIIIIQ", entete[:32])[6]
        f.seek(struct.unpack("<Q", entete[32:40])[0])
        liste = []
        for _ in range(struct.unpack("<I", f.read(4))[0]):
            n, = struct.unpack("<I", f.read(4))
            nom = f.read(n).rstrip(b"\0").decode("utf-8")
            place, taille = struct.unpack("<QQ", f.read(16))
            f.read(20)
            if nom.endswith(".import"):
                liste.append((nom.removeprefix("res://"), place + base, taille))
        textes = {}
        for nom, place, taille in liste:
            f.seek(place)
            textes[nom] = f.read(taille).decode("utf-8")
        return textes


tout = {}
for paquet in sys.argv[3:]:
    tout.update(imports(paquet))
fichiers = {}
for nom, texte in tout.items():
    formats = dict(re.findall(r'^path\.(\w+)="res://([^"]+)"', texte, re.M))
    if not formats or "etc2" in formats or "astc" in formats:
        continue
    ici = dict(re.findall(r'^path\.(\w+)="res://([^"]+)"', open(PROJET + "/" + nom, encoding="utf-8").read(), re.M))
    bon = "astc" if "astc" in ici else "etc2"
    assert bon in ici, "pas de version pour téléphone : %s" % nom
    ligne = 'path.%s="res://%s"' % (bon, ici[bon])
    neuf = re.sub(r'(^path\.\w+="[^"]+"\n)+', ligne + "\n", texte, count=1, flags=re.M)
    assert neuf.count("path.") == 1, nom
    fichiers[nom] = neuf.encode("utf-8")
    fichiers[ici[bon]] = open(PROJET + "/" + ici[bon], "rb").read()

with open(SORTIE, "wb") as s:
    s.write(struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 7, 2, 2, 0, 0) + b"\0" * 64)
    s.write(b"\0" * (-s.tell() % 32))
    base, table = s.tell(), []
    for nom in sorted(fichiers):
        table.append((nom, s.tell() - base, fichiers[nom]))
        s.write(fichiers[nom])
        s.write(b"\0" * (-s.tell() % 32))
    fin = s.tell()
    s.write(struct.pack("<I", len(table)))
    for nom, place, b in table:
        n = nom.encode("utf-8")
        n += b"\0" * (-len(n) % 4)
        s.write(struct.pack("<I", len(n)) + n + struct.pack("<QQ", place, len(b)) + hashlib.md5(b).digest() + struct.pack("<I", 0))
    s.seek(24)
    s.write(struct.pack("<QQ", base, fin))
print("%d images pour l'iPhone, %.1f Mo : %s" % (len(fichiers) // 2, sum(map(len, fichiers.values())) / 1048576, SORTIE))
