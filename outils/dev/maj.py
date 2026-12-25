"""maj.py : les mises à jour légères, celles que le jeu télécharge tout seul (projet/scripts/updater.gd et depart.gd).

  maj.py prepare "Une nouveauté" "Une autre"…   compare le jeu à ce qui est publié et range la différence dans mises_a_jour/
  maj.py essai                                  refait le jeu d'un joueur : programme d'origine et mises à jour posées dessus
  maj.py base                                   après une installation complète seulement : repart de zéro avec un nouveau programme

Le dossier mises_a_jour/ contient :
  maj.json            ce que lit le jeu : le programme concerné, puis chaque mise à jour (version, taille, empreinte, nouveautés)
  maj-<version>.pck   les fichiers changés depuis la version d'avant
  empreintes.txt      l'empreinte de chaque fichier du jeu publié, et celle de l'image ou du modèle dont il vient
  base/               le programme d'origine sans ses images ni ses modèles, pour les essais

Une mise à jour légère s'ouvre après le démarrage du moteur. Elle ne peut donc pas changer les réglages de project.godot, ni ajouter
ou déplacer un « class_name », ni toucher à depart.gd : prepare le vérifie. Un nouveau script s'utilise avec « preload »."""
import hashlib, json, os, re, shutil, struct, subprocess, sys, zlib

ICI = os.path.dirname(os.path.abspath(__file__))
JEU = os.path.dirname(os.path.dirname(ICI))
PROJET = os.path.join(JEU, "projet")
MAJ = os.path.join(JEU, "mises_a_jour")
ATELIER = os.environ.get("ATELIER", "/home/user/atelier")
MOTEUR = os.environ.get("GODOT", os.path.join(ATELIER, "godot-bin/Godot_v4.7.2-stable_linux.x86_64"))
MAXIMUM = 95 * 1048576                                          # GitHub refuse les fichiers de plus de 100 Mo
A_PART = {"project.binary", ".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin"}      # lus au démarrage, vérifiés à part


# --- Paquets ------------------------------------------------------------------------------------------

def lit(chemin):
    f = open(chemin, "rb")
    b = f.read(40)
    magie, version, _, _, _, drapeaux, base = struct.unpack("<4sIIIIIQ", b[:32])
    assert magie == b"GDPC" and version in (3, 4) and drapeaux == 2, "format inconnu : " + chemin
    f.seek(struct.unpack("<Q", b[32:40])[0])
    liste = {}
    for _ in range(struct.unpack("<I", f.read(4))[0]):
        nom = f.read(struct.unpack("<I", f.read(4))[0]).rstrip(b"\0").decode("utf-8")
        place, taille = struct.unpack("<QQ", f.read(16))
        md5 = f.read(16).hex()
        f.read(4)
        liste[nom[6:] if nom.startswith("res://") else nom] = (f, place + base, taille, md5)
    return liste


def contenu(e):
    e[0].seek(e[1])
    return e[0].read(e[2])


def ecrit(chemin, fichiers):
    """Mêmes fichiers, même paquet, à l'octet près."""
    table = []
    with open(chemin, "wb") as s:
        s.write(struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 7, 2, 2, 0, 0) + b"\0" * 64)
        s.write(b"\0" * (-s.tell() % 32))
        base = s.tell()
        for nom in sorted(fichiers):
            b = contenu(fichiers[nom])
            assert hashlib.md5(b).hexdigest() == fichiers[nom][3], "abîmé : " + nom
            table.append((nom.encode("utf-8"), s.tell() - base, len(b), bytes.fromhex(fichiers[nom][3])))
            s.write(b)
            s.write(b"\0" * (-s.tell() % 32))
        fin = s.tell()
        s.write(struct.pack("<I", len(table)))
        for nom, place, taille, md5 in table:
            nom += b"\0" * (-len(nom) % 4)
            s.write(struct.pack("<I", len(nom)) + nom + struct.pack("<QQ", place, taille) + md5 + struct.pack("<I", 0))
        s.seek(24)
        s.write(struct.pack("<QQ", base, fin))


def empreinte(chemin):
    h = hashlib.sha256()
    with open(chemin, "rb") as f:
        for morceau in iter(lambda: f.read(1 << 22), b""):
            h.update(morceau)
    return h.hexdigest()


# --- Le jeu tel qu'il est ici --------------------------------------------------------------------------

def numerote():
    """Donne un numéro fixe aux noeuds des scènes qui n'en ont pas. Sinon le moteur en tire un au hasard à chaque fabrication : deux
    machines n'obtiennent jamais les mêmes fichiers, et « essai » croit qu'il en manque."""
    for dossier, sous, noms in os.walk(PROJET):
        sous[:] = [d for d in sous if d != ".godot"]
        for nom in noms:
            if not nom.endswith(".tscn"):
                continue
            chemin = os.path.join(dossier, nom)
            texte = open(chemin, encoding="utf-8").read()
            cle = os.path.relpath(chemin, PROJET).replace(os.sep, "/")
            def pose(m):
                if "unique_id=" in m[1]:
                    return m[0]
                return "[node %s unique_id=%d]" % (m[1], 1 + zlib.crc32((cle + "/" + m[1]).encode("utf-8")) % 0x7FFFFFFE)
            neuf = re.sub(r"^\[node (.*)\]$", pose, texte, flags=re.M)
            if neuf != texte:
                with open(chemin, "w", encoding="utf-8") as f:
                    f.write(neuf)


def exporte(sortie):
    numerote()
    maison = os.path.join(ATELIER, "home_exp")
    os.makedirs(maison, exist_ok=True)
    env = dict(os.environ, HOME=maison, XDG_DATA_HOME=maison, XDG_CONFIG_HOME=maison)
    r = subprocess.run([MOTEUR, "--headless", "--path", PROJET, "--export-pack", "Mac", sortie], env=env, capture_output=True, text=True, errors="replace")
    soucis = [l for l in (r.stdout + r.stderr).splitlines() if re.search(r"SCRIPT ERROR|Parse Error|SHADER ERROR", l)]
    if r.returncode or soucis or not os.path.exists(sortie):
        sys.exit("Le paquet n'a pas pu être fabriqué :\n" + "\n".join(soucis[:10] or (r.stdout + r.stderr).splitlines()[-10:]))
    return lit(sortie)


def sources():
    """Fichier importé -> empreinte de ce dont il vient (l'original et ses réglages d'importation). Deux importations du même modèle ne
    donnent pas les mêmes octets : c'est l'original qui dit s'il a vraiment changé."""
    out = {}
    for dossier, sous, noms in os.walk(PROJET):
        sous[:] = [d for d in sous if d != ".godot"]
        for nom in noms:
            if not nom.endswith(".import"):
                continue
            chemin = os.path.join(dossier, nom)
            texte = open(chemin, encoding="utf-8").read()
            h = hashlib.md5(open(chemin[:-7], "rb").read() if os.path.exists(chemin[:-7]) else b"")
            h.update("\n".join(re.findall(r'^importer=.*$', texte, re.M)).encode())
            h.update(texte.split("[params]", 1)[-1].strip().encode())
            for cible in re.findall(r"res://(\.godot/imported/[^\"]+)", texte):
                out[cible] = h.hexdigest()
    return out


def constante(nom):
    return re.search(r'const %s := "([^"]+)"' % nom, open(os.path.join(PROJET, "scripts/game_version.gd"), encoding="utf-8").read()).group(1)


def reglages(texte):
    """project.godot sans ce qui a le droit de changer : le numéro de version, les commentaires et les lignes vides."""
    return [l for l in texte.splitlines() if l.strip() and not l.startswith((";", "config/version="))]


def classes(texte):
    return {m[1]: (m[0], m[2]) for m in re.findall(r'"base": &"([^"]*)",\s*"class": &"([^"]*)".*?"path": "([^"]*)"', texte, re.S)}


def plus_recente(a, b):
    f = lambda v: tuple(int(n) for n in v.split("."))
    return f(a) > f(b)


# --- Ce qui est publié ----------------------------------------------------------------------------------

def publie(nom, binaire=False):
    """Un fichier de mises_a_jour/ tel qu'il est en ligne (origin/main), et non tel qu'on est en train de le préparer."""
    subprocess.run(["git", "-C", JEU, "fetch", "-q", "origin", "+refs/heads/main:refs/remotes/origin/main"], capture_output=True)
    r = subprocess.run(["git", "-C", JEU, "show", "origin/main:mises_a_jour/" + nom], capture_output=True)
    if r.returncode:
        sys.exit("Rien n'est encore publié : mises_a_jour/%s manque dans origin/main." % nom)
    return r.stdout if binaire else r.stdout.decode("utf-8")


def lit_empreintes(texte):
    out = {}
    for l in texte.splitlines():
        md5, source, nom = l.split(" ", 2)
        out[nom] = (md5, source)
    return out


def ecrit_empreintes(neuf, src):
    with open(os.path.join(MAJ, "empreintes.txt"), "w", encoding="utf-8") as f:
        for nom in sorted(neuf):
            f.write("%s %s %s\n" % (neuf[nom][3], src.get(nom, "-"), nom))


def ecrit_liste(liste):
    with open(os.path.join(MAJ, "maj.json"), "w", encoding="utf-8") as f:
        json.dump(liste, f, ensure_ascii=False, indent=1)
        f.write("\n")


def pareil(nom, e, src, avant):
    """Ce fichier est-il déjà chez les joueurs ?"""
    if nom not in avant:
        return False
    md5, source = avant[nom]
    return md5 == e[3] or (source != "-" and source == src.get(nom))


# --- Commandes ------------------------------------------------------------------------------------------

def prepare(nouveautes):
    if not nouveautes:
        sys.exit("Dis ce que la mise à jour apporte, en français simple : maj.py prepare \"…\" \"…\"")
    liste = json.loads(publie("maj.json"))
    avant = lit_empreintes(publie("empreintes.txt"))
    version, base = constante("NUMBER"), liste["base"]
    derniere = liste["paquets"][-1]["version"] if liste["paquets"] else base
    projet = open(os.path.join(PROJET, "project.godot"), encoding="utf-8").read()
    if not plus_recente(version, derniere):
        sys.exit("GameVersion.NUMBER vaut %s, mais la %s est déjà publiée : augmente-le (scripts/game_version.gd et project.godot)." % (version, derniere))
    if 'config/version="%s"' % version not in projet:
        sys.exit("project.godot n'a pas le même numéro que scripts/game_version.gd (%s)." % version)
    neuf = exporte(os.path.join(ATELIER, "complet.pck"))
    src = sources()
    change = {n: e for n, e in neuf.items() if n not in A_PART and not pareil(n, e, src, avant)}
    soucis = []
    if reglages(projet) != reglages(open(os.path.join(MAJ, "base/project.godot"), encoding="utf-8").read()):
        soucis.append("project.godot a changé : une mise à jour légère ne peut pas l'emporter.")
    vieux = lit(os.path.join(MAJ, "base/code.pck"))
    a, b = (classes(contenu(p[".godot/global_script_class_cache.cfg"]).decode("utf-8")) for p in (vieux, neuf))
    for nom in sorted(b):
        if nom not in a:
            soucis.append("class_name %s est nouveau (%s) : retire-le et utilise « const %s := preload(\"%s\") »." % (nom, b[nom][1], nom, b[nom][1]))
        elif a[nom] != b[nom]:
            soucis.append("class_name %s a changé de fichier ou de parent : %s -> %s." % (nom, a[nom], b[nom]))
    if any(n.startswith("scripts/depart.gd") for n in change):
        soucis.append("depart.gd a changé : il est lu avant les mises à jour, qui ne peuvent donc pas le remplacer.")
    if not change:
        soucis.append("Rien n'a changé depuis la %s." % derniere)
    poids = sum(e[2] for e in change.values())
    if poids > MAXIMUM:
        soucis.append("%.0f Mo, c'est trop : publie ces changements en deux versions." % (poids / 1048576))
    for n, e in sorted(change.items(), key=lambda x: -x[1][2])[:12]:
        print("%8.2f Mo  %s" % (e[2] / 1048576, n))
    print("%d fichiers changés sur %d, %.1f Mo" % (len(change), len(neuf), poids / 1048576))
    if soucis:
        sys.exit("IMPOSSIBLE EN MISE À JOUR LÉGÈRE\n- " + "\n- ".join(soucis))
    for vieux_paquet in os.listdir(MAJ):                        # une préparation précédente, jamais publiée
        if vieux_paquet.endswith(".pck") and vieux_paquet not in ["maj-%s.pck" % p["version"] for p in liste["paquets"]]:
            os.remove(os.path.join(MAJ, vieux_paquet))
    sortie = os.path.join(MAJ, "maj-%s.pck" % version)
    ecrit(sortie, change)
    liste["paquets"].append({"version": version, "taille": os.path.getsize(sortie), "sha256": empreinte(sortie), "nouveau": nouveautes})
    ecrit_liste(liste)
    ecrit_empreintes(neuf, src)
    print("PRÊTE : %s, %.1f Mo. Lance maintenant « maj.py essai »." % (os.path.basename(sortie), os.path.getsize(sortie) / 1048576))


def essai():
    """Le programme d'origine (son code, avec les images et modèles d'ici) et la chaîne des mises à jour, comme chez un joueur."""
    liste = json.load(open(os.path.join(MAJ, "maj.json"), encoding="utf-8"))
    banc = os.path.join(ATELIER, "banc_maj")
    shutil.rmtree(banc, ignore_errors=True)
    os.makedirs(os.path.join(banc, "maj"))
    complet = os.path.join(ATELIER, "complet.pck")
    neuf = lit(complet) if os.path.exists(complet) else exporte(complet)
    chaine, cfg = {}, []
    for p in liste["paquets"]:
        chemin = os.path.join(MAJ, "maj-%s.pck" % p["version"])
        assert empreinte(chemin) == p["sha256"] and os.path.getsize(chemin) == p["taille"], "maj.json ne correspond pas à " + chemin
        chaine.update(lit(chemin))
        shutil.copyfile(chemin, os.path.join(banc, "maj", "maj-%s-%s.pck" % (p["version"], p["sha256"][:8])))
        cfg.append('{\n"sha256": "%s",\n"version": "%s"\n}' % (p["sha256"], p["version"]))
    # chaque fichier du jeu d'ici doit arriver chez le joueur : par une mise à jour, ou parce qu'il l'a déjà
    code, src = lit(os.path.join(MAJ, "base/code.pck")), sources()
    empreintes = lit_empreintes(open(os.path.join(MAJ, "empreintes.txt"), encoding="utf-8").read())
    manque = [n for n, e in neuf.items() if n not in A_PART and not pareil(n, e, src, empreintes)]
    manque += [n for n, e in chaine.items() if n in neuf and e[3] != neuf[n][3] and empreintes[n][1] == "-"]
    manque += [n for n, e in neuf.items() if n in code and n not in A_PART and n not in chaine and code[n][3] != e[3]]
    if manque:
        sys.exit("INCOMPLÈTE, il manque : " + ", ".join(sorted(set(manque))[:12]))
    ecrit(os.path.join(banc, "jeu.pck"), {**neuf, **code})
    with open(os.path.join(banc, "maj/liste.cfg"), "w", encoding="utf-8") as f:
        f.write('[maj]\n\nbase="%s"\npaquets=[%s]\nessais=0\n' % (liste["base"], ", ".join(cfg)))
    print("PRÊT : %s, programme %s avec %d mise(s) à jour. Lance « tout_pack.sh %s »." % (banc, liste["base"], len(cfg), banc))


def base():
    projet = open(os.path.join(PROJET, "project.godot"), encoding="utf-8").read()
    numero = re.search(r'^maj/base="([^"]+)"', projet, re.M).group(1)
    if not numero == constante("NUMBER") == re.search(r'^config/version="([^"]+)"', projet, re.M).group(1):
        sys.exit("project.godot (config/version et maj/base) et scripts/game_version.gd (NUMBER) doivent avoir le même numéro.")
    neuf = exporte(os.path.join(ATELIER, "complet.pck"))
    shutil.rmtree(MAJ, ignore_errors=True)
    os.makedirs(os.path.join(MAJ, "base"))
    ecrit(os.path.join(MAJ, "base/code.pck"), {n: e for n, e in neuf.items() if not n.startswith((".godot/imported/", "assets/region/"))})
    shutil.copyfile(os.path.join(PROJET, "project.godot"), os.path.join(MAJ, "base/project.godot"))
    ecrit_liste({"base": numero, "paquets": []})
    ecrit_empreintes(neuf, sources())
    print("Programme %s : %d fichiers, code %.1f Mo." % (numero, len(neuf), os.path.getsize(os.path.join(MAJ, "base/code.pck")) / 1048576))


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "prepare":
        prepare(sys.argv[2:])
    elif sys.argv[1:] == ["essai"]:
        essai()
    elif sys.argv[1:] == ["base"]:
        base()
    else:
        sys.exit(__doc__)
