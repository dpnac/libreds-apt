# libreds-apt

Dépôt APT signé de [LibreDS](https://github.com/dpnac/libreds) (DPNAC), servi par GitHub Pages sur
**https://libreds.dpnac.fr** (page d'accueil) et **https://libreds.dpnac.fr/apt** (dépôt).

Ce dépôt est alimenté par le workflow `release` de `dpnac/libreds` à chaque tag `vX.Y.Z` :
reprepro ajoute les `.deb` dans `apt/`, signe les index, met à jour `key.asc` puis pousse ici.
**Ne modifiez pas `apt/` à la main** (sauf `apt/conf/`).

| Fichier | Rôle |
|---|---|
| `index.html` | Page d'accueil et instructions d'installation |
| `CNAME` | Domaine personnalisé GitHub Pages |
| `.nojekyll` | Sert les fichiers tels quels (pas de Jekyll) |
| `apt/conf/` | Configuration reprepro : `trixie`, composants `stable` et `test`, amd64 et arm64 |
| `key.asc` | Clé publique de signature (écrite par le workflow) |
| `tools/apt-keys.sh` | Création et prolongation des clés (sur votre poste) |

Tag sans `-` (`v1.2.0`) → composant `stable` ; tag avec `-` (`v1.2.0-rc1`) → composant `test`.

## Les clés en bref

- **Clé maîtresse GPG** : ne sert qu'à certifier la sous-clé. Elle reste **hors ligne**, dans le
  dossier de clés (voir plus bas), protégée par votre phrase de passe.
- **Sous-clé de signature GPG** (3 ans) : confiée à GitHub Actions, elle signe le dépôt.
  Sa phrase de passe est celle de la clé maîtresse.
- **Clé SSH de déploiement** : permet au workflow de pousser dans ce dépôt, et à rien d'autre.
  Elle n'est conservée que dans GitHub ; si elle est perdue, on en crée une nouvelle.

`tools/apt-keys.sh` range tout dans **un seul dossier** (par défaut `libreds-apt-keys`), avec son
propre trousseau GnuPG (`gnupg/`) : votre trousseau personnel n'est pas touché, et changer de
poste revient à copier ce dossier.

## Mise en place (une seule fois)

Poste : Linux, macOS ou Windows avec WSL. Prérequis :
`sudo apt install gnupg openssh-client git` (Debian/Ubuntu) ou `brew install gnupg` (macOS).

### Étape 1 — Créer les clés (sur votre poste)

```sh
git clone https://github.com/dpnac/libreds-apt.git
./libreds-apt/tools/apt-keys.sh init ~/libreds-apt-keys
```

GnuPG demande une phrase de passe (deux fois pour la confirmer, puis éventuellement une ou deux
fois pour la débloquer) : choisissez-la longue et enregistrez-la dans votre gestionnaire de mots
de passe. Le script affiche ensuite les empreintes et la liste des fichiers produits :

```
~/libreds-apt-keys/
├── gnupg/                         clé maîtresse + sous-clé (à garder hors ligne)
├── key.asc                        clé publique
└── github/                        à téléverser dans GitHub puis à supprimer
    ├── APT_SIGNING_KEY.asc
    ├── APT_REPO_DEPLOY_KEY
    └── libreds-apt-deploy.pub
```

Ne créez pas ce dossier dans un dépôt git.

### Étape 2 — Clé de déploiement

1. Affichez la clé publique : `cat ~/libreds-apt-keys/github/libreds-apt-deploy.pub`
2. **dpnac/libreds-apt** › Settings › Deploy keys › **Add deploy key** :
   titre `release workflow`, collez la ligne, cochez **Allow write access**, Add key.

### Étape 3 — Environnement `release` et secrets

**dpnac/libreds** › Settings › Environments › **New environment** › nom `release` :

1. **Required reviewers** : ajoutez-vous (chaque publication attendra votre approbation).
   Save protection rules.
2. **Deployment branches and tags** : Selected branches and tags › Add rule ›
   type **Tag**, motif `v*`.
3. **Environment secrets** › Add environment secret, trois fois :

| Nom | Valeur |
|---|---|
| `APT_SIGNING_KEY` | tout le contenu de `cat ~/libreds-apt-keys/github/APT_SIGNING_KEY.asc`, lignes `-----BEGIN…` et `-----END…` comprises |
| `APT_SIGNING_PASSPHRASE` | votre phrase de passe |
| `APT_REPO_DEPLOY_KEY` | tout le contenu de `cat ~/libreds-apt-keys/github/APT_REPO_DEPLOY_KEY`, lignes `-----BEGIN…` et `-----END…` comprises |

Puis supprimez les copies et sauvegardez le dossier (voir « Sauvegarde ») :

```sh
rm -r ~/libreds-apt-keys/github
```

### Étape 4 — DNS

Chez l'hébergeur DNS de `dpnac.fr`, ajoutez :

```
libreds   CNAME   dpnac.github.io.
```

Vérification (quelques minutes à quelques heures) : `dig +short libreds.dpnac.fr` doit afficher
`dpnac.github.io.` puis des adresses `185.199.x.x`.

### Étape 5 — GitHub Pages

Ce dépôt doit être **public** (Settings › General › Danger Zone › Change visibility) : GitHub Pages
l'exige sur l'offre gratuite.

**dpnac/libreds-apt** › Settings › Pages :

1. Source : **Deploy from a branch**, branche `main`, dossier `/ (root)`, Save.
2. Custom domain : `libreds.dpnac.fr` (déjà rempli grâce au fichier `CNAME`), attendre
   « DNS check successful ».
3. Cocher **Enforce HTTPS** dès que la case est disponible (le certificat peut prendre jusqu'à
   une heure).
4. Recommandé : **Organization settings** de dpnac › Pages › Add a domain › `dpnac.fr`, et
   ajoutez l'enregistrement TXT demandé : personne d'autre ne pourra alors servir ce domaine.

Vérification : https://libreds.dpnac.fr affiche la page d'installation.

### Étape 6 — Première publication (préversion)

Depuis un clone de `dpnac/libreds` :

```sh
git tag v0.1.0-rc1
git push origin v0.1.0-rc1
```

1. **dpnac/libreds** › Actions › workflow **release** : le job `build` construit les paquets et
   crée une pré-release GitHub.
2. Le job `publish-apt` attend : **Review deployments** › cochez `release` › **Approve and deploy**.
3. Quelques minutes plus tard, `https://libreds.dpnac.fr/apt/dists/trixie/InRelease` existe.
4. Sur un Debian 13 de test, suivez `index.html` en remplaçant `stable` par `test`, puis
   `apt policy libreds` doit afficher la version `0.1.0~rc1`.

Une version définitive se publie de la même façon avec un tag sans `-` (`v0.1.0`).

## Sauvegarde et changement de poste

Les publications n'ont besoin d'aucun poste : tout se passe dans GitHub Actions. Le dossier de clés
ne sert que pour **prolonger la sous-clé** (tous les 3 ans) ou **révoquer** la clé.

**Sauvegarde** — copiez le dossier `~/libreds-apt-keys` tel quel sur **deux** supports hors ligne
(par exemple deux clés USB chiffrées rangées à des endroits différents). Il contient la clé
maîtresse (protégée par la phrase de passe) et le certificat de révocation
(`gnupg/openpgp-revocs.d/`). La phrase de passe reste dans votre gestionnaire de mots de passe,
jamais avec le dossier. Vous pouvez ensuite supprimer le dossier de votre poste.

**Nouveau poste** — installez les prérequis, puis :

```sh
cp -r /media/<votre-clé-usb>/libreds-apt-keys ~/libreds-apt-keys   # sur le disque local
chmod -R go-rwx ~/libreds-apt-keys
git clone https://github.com/dpnac/libreds-apt.git
./libreds-apt/tools/apt-keys.sh info ~/libreds-apt-keys            # empreintes et dates
```

Travaillez sur une copie dans le disque local plutôt que directement sur la clé USB (GnuPG crée des
sockets que certains systèmes de fichiers USB refusent). Pour lancer `gpg` vous-même sur ce
trousseau : `eval "$(./libreds-apt/tools/apt-keys.sh shell ~/libreds-apt-keys)"`.

**Dossier perdu** — les publications continuent jusqu'à l'expiration de la sous-clé (date affichée
par `info`). Avant cette date : `apt-keys.sh init` dans un nouveau dossier, remplacez les secrets
(étape 3), committez la nouvelle `key.asc` ici et prévenez les utilisateurs de retélécharger la clé.

**Clé de déploiement perdue ou compromise** — supprimez-la dans Deploy keys, puis :
`ssh-keygen -t ed25519 -N "" -C "libreds-apt deploy" -f deploy` et refaites l'étape 2 et le secret
`APT_REPO_DEPLOY_KEY`.

## Prolonger la sous-clé (avant expiration)

```sh
./libreds-apt/tools/apt-keys.sh renew ~/libreds-apt-keys
```

Remplacez le secret `APT_SIGNING_KEY` par le nouveau `github/APT_SIGNING_KEY.asc`, committez
`key.asc` dans ce dépôt, supprimez `github/`, et prévenez les utilisateurs de retélécharger la clé
(commande `curl` de `index.html`) : sinon `apt update` refusera le dépôt à l'ancienne date
d'expiration.
