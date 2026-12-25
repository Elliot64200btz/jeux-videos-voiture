"""entretien.py : l'entretien du jeu sur le Mac. Jeu fermé. Rien n'est effacé, et tout est vérifié avant d'être mis en place.

  entretien.py maj  <Rouille et Gomme.app> <dossier des données du jeu>   installe les mises à jour en ligne, comme le bouton « Installer »
  entretien.py amis <Rouille et Gomme.app> <dossier « pour les amis »>    refait les versions Windows et Mac à donner, mises à jour comprises

Les versions précédentes des amis passent dans « anciennes versions », à côté de « pour les amis ». Il faut 6 Go libres le temps du travail.
EN_LIGNE : une autre adresse que GitHub, pour les essais."""
import concurrent.futures, filecmp, glob, hashlib, json, os, shutil, struct, subprocess, sys, tempfile, time

EN_LIGNE = os.environ.get("EN_LIGNE", "https://raw.githubusercontent.com/Elliot64200btz/jeux-videos-voiture/main")
PAQUET = "/Contents/Resources/Rouille et Gomme.pck"
debut = time.time()


def dit(*mots):
    print("%4.0f s " % (time.time() - debut), *mots, flush=True)


def lance(*commande, **plus):
    r = subprocess.run(commande, capture_output=True, text=True, errors="replace", **plus)
    if r.returncode:
        sys.exit("ARRÊT, rien n'a été mis en place : %s\n%s%s" % (" ".join(commande)[:300], r.stdout[-800:], r.stderr[-800:]))
    return r.stdout


def prend(chemin, sortie):
    lance("curl", "-fsSL", "--retry", "3", "-m", "180", "-o", sortie, EN_LIGNE + "/" + chemin)
    return sortie


def empreinte(chemin):
    h = hashlib.sha256()
    with open(chemin, "rb") as f:
        for b in iter(lambda: f.read(1 << 22), b""):
            h.update(b)
    return h.hexdigest()


def reglages(paquet):
    """Les réglages de type texte du programme installé, lus dans son project.binary."""
    with open(paquet, "rb") as f:
        t = struct.unpack("<4sIIIIIQQ", f.read(40))
        assert t[0] == b"GDPC", "ce n'est pas un paquet du jeu : " + paquet
        f.seek(t[7])
        for _ in range(struct.unpack("<I", f.read(4))[0]):
            nom = f.read(struct.unpack("<I", f.read(4))[0]).rstrip(b"\0").decode("utf-8")
            place, taille = struct.unpack("<QQ", f.read(16))
            f.read(20)
            if nom.replace("res://", "") == "project.binary":
                f.seek(t[6] + place)
                b = f.read(taille)
                break
        else:
            sys.exit("pas de project.binary dans " + paquet)
    out, i = {}, 8
    for _ in range(struct.unpack("<I", b[4:8])[0]):
        n, = struct.unpack("<I", b[i:i + 4])
        nom = b[i + 4:i + 4 + n].rstrip(b"\0").decode("utf-8")
        t, = struct.unpack("<I", b[i + 4 + n:i + 8 + n])
        v = b[i + 8 + n:i + 8 + n + t]
        i += 8 + n + t
        if v[:4] == struct.pack("<I", 4):
            out[nom] = v[8:8 + struct.unpack("<I", v[4:8])[0]].decode("utf-8")
    return out


def rang(version):
    return [int(x) for x in version.split(".")]


def paquets(app, dossier):
    """La liste publiée, avec les paquets plus récents que le programme installé, téléchargés et vérifiés."""
    r = reglages(app + PAQUET)
    liste = json.load(open(prend("mises_a_jour/maj.json", dossier + "/maj.json"), encoding="utf-8"))
    if r["rouille/maj/base"] != liste["base"]:
        sys.exit("ARRÊT : programme %s, mises à jour pour %s. Il faut une installation complète." % (r["rouille/maj/base"], liste["base"]))
    choix = [p for p in liste["paquets"] if rang(p["version"]) > rang(r["application/config/version"])]
    for p in choix:
        p["nom"] = "maj-%s-%s.pck" % (p["version"], p["sha256"][:8])
        f = prend("mises_a_jour/maj-%s.pck" % p["version"], dossier + "/" + p["nom"])
        if os.path.getsize(f) != p["taille"] or empreinte(f) != p["sha256"]:
            sys.exit("ARRÊT, paquet abîmé : " + p["nom"])
    dit("programme %s, mises à jour vérifiées : %s" % (r["application/config/version"], ", ".join(p["version"] for p in choix) or "aucune"))
    return liste["base"], choix


def ouvert(app):
    return subprocess.run(["pgrep", "-f", os.path.basename(app) + "/Contents/MacOS/"], capture_output=True).returncode == 0


def texte(t):
    return '"' + t.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


# --- Le jeu du joueur ----------------------------------------------------------------------------------

def maj(app, donnees):
    if ouvert(app):
        sys.exit("LE JEU EST OUVERT : rien n'a été touché.")
    if not os.path.isdir(donnees):
        sys.exit("dossier introuvable : " + donnees)
    with tempfile.TemporaryDirectory() as t:
        base, choix = paquets(app, t)
        if not choix:
            return dit("le jeu est déjà à jour")
        cible = donnees + "/maj"
        os.makedirs(cible, exist_ok=True)
        for p in choix:
            shutil.copyfile(t + "/" + p["nom"], cible + "/" + p["nom"])
            assert empreinte(cible + "/" + p["nom"]) == p["sha256"], p["nom"]
        lignes = [l for p in choix for l in p.get("nouveau", [])][:30]
        with open(cible + "/liste.cfg.neuf", "w", encoding="utf-8") as f:
            f.write("[maj]\n\nbase=%s\npaquets=[%s]\nessais=0\nnouveau={\n\"lignes\": PackedStringArray(%s),\n\"version\": %s\n}\n" % (
                texte(base), ", ".join('{\n"sha256": %s,\n"version": %s\n}' % (texte(p["sha256"]), texte(p["version"])) for p in choix),
                ", ".join(texte(l) for l in lignes), texte(choix[-1]["version"])))
        os.replace(cible + "/liste.cfg.neuf", cible + "/liste.cfg")
    dit("%s en place : elle s'ouvrira au prochain lancement du jeu" % choix[-1]["version"])


# --- Les versions des amis -----------------------------------------------------------------------------

def copie(a, b):
    if subprocess.run(["cp", "-c", a, b], capture_output=True).returncode:      # sans prendre de place, sur le disque du Mac
        shutil.copyfile(a, b)


def windows(t, ancien):
    d = "Rouille et Gomme (Windows)"
    os.makedirs(t + "/w/" + d)
    copie(t + "/unique.pck", t + "/w/" + d + "/Rouille et Gomme.pck")
    copie(t + "/windows.txt", t + "/w/" + d + "/LISEZMOI.txt")
    shutil.copyfile(ancien, t + "/Windows.zip")
    lance("nice", "-n", "10", "zip", "-X", "-q", t + "/Windows.zip", d + "/Rouille et Gomme.pck", d + "/LISEZMOI.txt", cwd=t + "/w")
    lance("unzip", "-tq", t + "/Windows.zip")
    dit("version Windows refaite, archive intacte")


def mac(t, ancien, version):
    d = t + "/m/Rouille et Gomme (Mac)"
    app = d + "/Rouille et Gomme.app"
    lance("ditto", "-x", "-k", ancien, t + "/m")
    os.remove(app + PAQUET)
    copie(t + "/unique.pck", app + PAQUET)
    copie(t + "/mac.txt", d + "/LISEZMOI.txt")
    for cle in ("CFBundleShortVersionString", "CFBundleVersion"):
        lance("plutil", "-replace", cle, "-string", version, app + "/Contents/Info.plist")
    lance("codesign", "--force", "--sign", "-", app)
    lance("codesign", "--verify", "--strict", app)
    os.makedirs(t + "/maison")
    chez = dict(os.environ, HOME=t + "/maison")
    essai = subprocess.run([app + "/Contents/MacOS/Rouille et Gomme", "--headless", "res://tests/mise_a_jour.tscn", "--", "ouvre", version, "0"],
                           capture_output=True, text=True, errors="replace", env=chez, timeout=120).stdout
    if "--- 0 échec(s) ---" not in essai:
        sys.exit("ARRÊT, la nouvelle version ne s'ouvre pas bien :\n" + essai[-1500:])
    dit("version Mac signée ; elle s'ouvre bien en " + version)
    lance("nice", "-n", "10", "ditto", "-c", "-k", "--norsrc", "--noextattr", "--keepParent", d, t + "/Mac.zip")
    lance("unzip", "-tq", t + "/Mac.zip")
    dit("version Mac refaite, archive intacte")


def amis(app, dossier):
    anciens = {}
    for quoi in ("Windows", "Mac"):
        z = [f for f in glob.glob(glob.escape(dossier) + "/Rouille-et-Gomme-*-%s.zip" % quoi)]
        if len(z) != 1:
            sys.exit("ARRÊT : il faut une seule version %s dans %s, il y en a %d." % (quoi, dossier, len(z)))
        anciens[quoi] = z[0]
    reserve = os.path.join(os.path.dirname(os.path.normpath(dossier)), "anciennes versions")
    with tempfile.TemporaryDirectory() as t:
        if shutil.disk_usage(t).free < 6 << 30:
            sys.exit("ARRÊT : moins de 6 Go libres sur le Mac.")
        choix = paquets(app, t)[1]
        if not choix:
            return dit("rien à ajouter")
        version = choix[-1]["version"]
        if all(os.path.basename(a) == "Rouille-et-Gomme-%s-%s.zip" % (version, q) for q, a in anciens.items()):
            return dit("les versions des amis sont déjà en " + version)
        prend("outils/dev/pack_unique.py", t + "/pack_unique.py")
        prend("outils/windows/LISEZMOI.txt", t + "/windows.txt")
        prend("outils/mac/LISEZMOI.txt", t + "/mac.txt")
        lance(sys.executable, "-I", t + "/pack_unique.py", "--version", version, app + PAQUET, app + PAQUET, t + "/unique.pck", *(t + "/" + p["nom"] for p in choix))
        dit("jeu et mises à jour réunis, empreinte " + empreinte(t + "/unique.pck")[:8])
        with concurrent.futures.ThreadPoolExecutor() as deux:
            for f in [deux.submit(windows, t, anciens["Windows"]), deux.submit(mac, t, anciens["Mac"], version)]:
                f.result()
        neufs = {}
        for quoi in anciens:
            neufs[quoi] = "%s/Rouille-et-Gomme-%s-%s.zip" % (dossier, version, quoi)
            shutil.copyfile("%s/%s.zip" % (t, quoi), neufs[quoi])
            if not filecmp.cmp("%s/%s.zip" % (t, quoi), neufs[quoi], shallow=False):
                sys.exit("ARRÊT, mauvaise copie : " + neufs[quoi])
        dit("copiées et relues : elles sont identiques")
        os.makedirs(reserve, exist_ok=True)
        for quoi, a in anciens.items():
            if a != neufs[quoi] and not os.path.exists(reserve + "/" + os.path.basename(a)):
                shutil.move(a, reserve + "/" + os.path.basename(a))
        dit("précédentes rangées dans « anciennes versions »")
    for f in sorted(glob.glob(glob.escape(dossier) + "/*.zip")):
        print("     ", os.path.basename(f), os.path.getsize(f), "octets")


if __name__ == "__main__":
    if len(sys.argv) != 4 or sys.argv[1] not in ("maj", "amis"):
        sys.exit(__doc__)
    (maj if sys.argv[1] == "maj" else amis)(sys.argv[2].rstrip("/"), sys.argv[3].rstrip("/"))
