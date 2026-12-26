"""allege_images.py <paquet.pck> <sortie.pck> [mots à garder, séparés par des virgules] : la même version du jeu, avec des images faites pour un téléphone.

Chaque image compressée de 2048 points ou plus perd sa plus grande taille : la suivante, deux fois plus petite, est déjà dans le fichier. Rien n'est
recompressé, et le jeu voit toujours la taille d'origine. Les images dont le nom contient un des mots gardés ne changent pas (peaux et cadrans :
on les regarde de près)."""
import hashlib, os, struct, sys

GRAND = 2048
# Format Godot : (octets par bloc de 4 × 4 points). ETC2 couleur, ETC2 avec transparence, EAC deux canaux, ASTC 4x4.
source, sortie = sys.argv[1], sys.argv[2]
garde = [m for m in (sys.argv[3] if len(sys.argv) > 3 else "skin_,cadrans").split(",") if m]


def tailles(w, h, etages):
    for _ in range(etages + 1):
        yield w, h
        w, h = max(1, w >> 1), max(1, h >> 1)


def blocs(w, h):
    return ((w + 3) // 4) * ((h + 3) // 4)


def allege(b):
    """L'image sans son plus grand étage, ou None si elle n'est pas du bon genre."""
    if b[:4] != b"GST2":
        return None
    genre, w, h, etages, fmt = struct.unpack("<IHHII", b[36:52])
    if genre != 0 or etages < 3 or max(w, h) < GRAND:
        return None
    total = sum(blocs(a, c) for a, c in tailles(w, h, etages))
    corps = b[52:]
    octets = len(corps) // total
    if octets not in (8, 16) or octets * total != len(corps):
        # Le moteur arrête la suite des tailles à 4 × 4 points pour certains formats : on recompte ainsi.
        total = 0
        a, c = w, h
        for _ in range(etages + 1):
            total += blocs(a, c)
            a, c = max(4, a >> 1), max(4, c >> 1)
        octets = len(corps) // total
        if octets not in (8, 16) or octets * total != len(corps):
            return None
    return b[:36] + struct.pack("<IHHII", 0, w >> 1, h >> 1, etages - 1, fmt) + corps[octets * blocs(w, h):]


f = open(source, "rb")
tete = f.read(112)
magie, version, _, _, _, drapeaux, base, table = struct.unpack("<4sIIIIIQQ", tete[:40])
assert magie == b"GDPC" and version in (3, 4) and drapeaux == 2, "format inconnu"
f.seek(table)
liste = []
for _ in range(struct.unpack("<I", f.read(4))[0]):
    n, = struct.unpack("<I", f.read(4))
    nom = f.read(n)
    liste.append((nom, *struct.unpack("<QQ", f.read(16)), f.read(16), f.read(4)))
avant = apres = changes = 0
refuses = []
with open(sortie, "wb") as s:
    s.write(tete)
    s.write(b"\0" * (base - s.tell()))
    neuf = []
    for nom, place, taille, md5, d in liste:
        f.seek(base + place)
        b = f.read(taille)
        assert hashlib.md5(b).digest() == md5, "abîmé : %r" % nom
        titre = nom.rstrip(b"\0").decode("utf-8")
        avant += taille
        if titre.endswith(".ctex") and not any(m in os.path.basename(titre) for m in garde):
            petit = allege(b)
            if petit is not None:
                b, md5, changes = petit, hashlib.md5(petit).digest(), changes + 1
            elif b[:4] == b"GST2" and max(struct.unpack("<HH", b[40:44])) >= GRAND:
                refuses.append(os.path.basename(titre))
        neuf.append((nom, s.tell() - base, len(b), md5, d))
        s.write(b)
        s.write(b"\0" * (-s.tell() % 32))
        apres += len(b)
    fin = s.tell()
    s.write(struct.pack("<I", len(neuf)))
    for nom, place, taille, md5, d in neuf:
        s.write(struct.pack("<I", len(nom)) + nom + struct.pack("<QQ", place, taille) + md5 + d)
    s.seek(32)
    s.write(struct.pack("<Q", fin))
print("%d images allégées, %d Mo -> %d Mo ; grandes images laissées telles quelles : %s" % (changes, avant >> 20, apres >> 20, refuses or "aucune"))
