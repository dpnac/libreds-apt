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

Tag sans `-` (`v1.2.0`) → composant `stable` ; tag avec `-` (`v1.2.0-rc1`) → composant `test`.

## Mise en place (une seule fois)

### 1. Clés de signature (sur un poste de confiance, pas dans le cloud)

La clé maîtresse ne sert qu'à certifier et reste hors ligne ; seule une sous-clé de signature
est confiée à GitHub Actions.

```sh
gpg --quick-gen-key "LibreDS APT (DPNAC) <release@dpnac.fr>" ed25519 cert never
FPR=$(gpg --list-keys --with-colons "LibreDS APT" | awk -F: '/^fpr/{print $10; exit}')
gpg --quick-add-key "$FPR" ed25519 sign 3y
SUB=$(gpg --list-keys --with-colons "$FPR" | awk -F: '/^sub/{s=1} s&&/^fpr/{print $10; exit}')

gpg --armor --export "$FPR"                      > key.asc            # public, à committer ici
gpg --armor --export-secret-subkeys "${SUB}!"    > apt-signing.asc    # secret APT_SIGNING_KEY
gpg --armor --export-secret-keys "$FPR"          > master-secret.asc  # sauvegarde hors ligne
```

- `master-secret.asc` et le certificat de révocation (`~/.gnupg/openpgp-revocs.d/<FPR>.rev`)
  vont sur un support hors ligne (clé USB chiffrée, coffre de mots de passe).
- La phrase de passe exportée avec la sous-clé est celle choisie à la création : c'est
  `APT_SIGNING_PASSPHRASE`.
- Après sauvegarde, supprimez `apt-signing.asc` et `master-secret.asc` du disque.

### 2. Clé de déploiement SSH

```sh
ssh-keygen -t ed25519 -N "" -C "libreds-apt deploy" -f libreds-apt-deploy
```

- `libreds-apt-deploy.pub` → **dpnac/libreds-apt** › Settings › Deploy keys › Add deploy key,
  cocher **Allow write access**.
- `libreds-apt-deploy` (privée) → secret `APT_REPO_DEPLOY_KEY`, puis supprimez le fichier.

### 3. Environnement `release` dans dpnac/libreds

**dpnac/libreds** › Settings › Environments › New environment `release` :

- Required reviewers : vous-même (chaque publication attend une approbation) ;
- Deployment branches and tags : tags `v*` uniquement ;
- Environment secrets : `APT_SIGNING_KEY` (contenu de `apt-signing.asc`),
  `APT_SIGNING_PASSPHRASE`, `APT_REPO_DEPLOY_KEY`.

### 4. GitHub Pages et DNS

- DNS de `dpnac.fr` : `libreds  CNAME  dpnac.github.io.`
- **dpnac/libreds-apt** › Settings › Pages : Deploy from a branch, `main`, `/ (root)` ;
  Custom domain `libreds.dpnac.fr`, puis **Enforce HTTPS** une fois le certificat émis.
- Recommandé : vérifier le domaine `dpnac.fr` au niveau de l'organisation
  (Organization settings › Pages › Add a domain) pour empêcher sa reprise par un tiers.

### 5. Premier essai

Poussez un tag de préversion sur `dpnac/libreds` (`git tag v0.1.0-rc1 && git push origin v0.1.0-rc1`),
approuvez le job `publish-apt`, puis suivez `index.html` avec le composant `test`.

## Prolonger la sous-clé (avant expiration)

Sur le poste de confiance, avec la clé maîtresse importée :

```sh
gpg --quick-set-expire "$FPR" 3y "$SUB"
gpg --armor --export "$FPR" > key.asc
gpg --armor --export-secret-subkeys "${SUB}!" > apt-signing.asc   # nouveau APT_SIGNING_KEY
```

Mettez à jour le secret, committez `key.asc`, et prévenez les utilisateurs de retélécharger la clé
(`/etc/apt/keyrings/libreds.asc`, voir `index.html`) : sans cela, `apt update` refusera le dépôt
à la date d'expiration de l'ancienne sous-clé.
