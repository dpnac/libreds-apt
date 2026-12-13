#!/usr/bin/env bash
# LibreDS — DPNAC
# Manage the APT signing keys and the deploy key in one self-contained folder.
#
#   tools/apt-keys.sh init  [DIR]   create the keys (once)
#   tools/apt-keys.sh renew [DIR]   extend the signing subkey by 3 years
#   tools/apt-keys.sh info  [DIR]   show fingerprints and expiry dates
#   tools/apt-keys.sh shell [DIR]   print the export line to use gpg on DIR
#
# DIR defaults to ./libreds-apt-keys. Everything lives there, including the
# GnuPG home (DIR/gnupg) with the offline master key: copy the whole folder
# to move to another computer. Run on a trusted computer, never in CI.
set -euo pipefail

UID_STR="LibreDS APT (DPNAC) <release@dpnac.fr>"
SUBKEY_VALIDITY=3y # 3 years

cmd=${1:-}
dir=${2:-libreds-apt-keys}

die() { echo "Erreur : $*" >&2; exit 1; }
need() { command -v "$1" > /dev/null || die "$1 est introuvable (installez-le d'abord)."; }

need gpg
case "$dir" in /*) ;; *) dir="$PWD/$dir" ;; esac
export GNUPGHOME="$dir/gnupg"

# Fingerprint of the master key.
master_fpr() {
	gpg --list-keys --with-colons "$UID_STR" 2> /dev/null | awk -F: '/^fpr/ {print $10; exit}'
}

# Fingerprint of the newest signing subkey that is neither expired nor revoked.
signing_fpr() {
	gpg --list-keys --with-colons "$1" | awk -F: '
		/^sub/ { cand = ($2 != "e" && $2 != "r" && $12 ~ /s/) ; next }
		/^fpr/ && cand { last = $10; cand = 0 }
		END { print last }'
}

# Expiry date (YYYY-MM-DD) of a key or subkey, or "jamais".
expiry() {
	gpg --list-keys --with-colons "$1" | awk -F: -v want="$2" '
		/^(pub|sub)/ { e = $7; next }
		/^fpr/ && $10 == want { print e; exit }' | {
		read -r ts || true
		if [ -z "${ts:-}" ]; then echo "jamais"; else date -u -d "@$ts" +%F 2> /dev/null || date -u -r "$ts" +%F; fi
	}
}

export_files() {
	local fpr=$1 sub=$2
	mkdir -p "$dir/github"
	chmod 700 "$dir/github"
	gpg --armor --export "$fpr" > "$dir/key.asc"
	(umask 077 && gpg --armor --export-secret-subkeys "${sub}!" > "$dir/github/APT_SIGNING_KEY.asc")
}

info() {
	local fpr sub
	fpr=$(master_fpr)
	[ -n "$fpr" ] || die "aucune clé LibreDS APT dans $GNUPGHOME."
	sub=$(signing_fpr "$fpr")
	echo
	echo "Dossier             : $dir"
	echo "Clé maîtresse       : $fpr (expire : $(expiry "$fpr" "$fpr"))"
	if [ -n "$sub" ]; then
		echo "Sous-clé signature  : $sub (expire : $(expiry "$fpr" "$sub"))"
	else
		echo "Sous-clé signature  : AUCUNE valide (lancez : $0 renew)"
	fi
}

next_steps() {
	cat << EOF

Fichiers à utiliser (voir README.md de libreds-apt) :
  $dir/github/APT_SIGNING_KEY.asc        -> secret APT_SIGNING_KEY (environnement release de dpnac/libreds)
  votre phrase de passe                  -> secret APT_SIGNING_PASSPHRASE
EOF
	if [ -f "$dir/github/APT_REPO_DEPLOY_KEY" ]; then
		cat << EOF
  $dir/github/APT_REPO_DEPLOY_KEY        -> secret APT_REPO_DEPLOY_KEY
  $dir/github/libreds-apt-deploy.pub     -> Deploy key (écriture) de dpnac/libreds-apt
EOF
	fi
	cat << EOF
  $dir/key.asc                           -> clé publique (publiée par la release)

Une fois les secrets enregistrés dans GitHub, supprimez le dossier github/ :
  rm -r "$dir/github"
Gardez le reste du dossier (gnupg/ = clé maîtresse) sur un support hors ligne.
EOF
}

case "$cmd" in
init)
	need ssh-keygen
	[ ! -e "$dir" ] || die "$dir existe déjà ; choisissez un autre dossier ou utilisez « renew »."
	mkdir -p "$GNUPGHOME"
	chmod 700 "$dir" "$GNUPGHOME"
	echo "Création de la clé maîtresse (certification seule, sans expiration)."
	echo "GnuPG va demander une phrase de passe : choisissez-la longue et notez-la dans votre coffre."
	gpg --quick-gen-key "$UID_STR" ed25519 cert never
	fpr=$(master_fpr)
	echo "Création de la sous-clé de signature (validité 3 ans)."
	gpg --quick-add-key "$fpr" ed25519 sign "$SUBKEY_VALIDITY"
	sub=$(signing_fpr "$fpr")
	export_files "$fpr" "$sub"
	ssh-keygen -q -t ed25519 -N "" -C "libreds-apt deploy" -f "$dir/github/APT_REPO_DEPLOY_KEY"
	mv "$dir/github/APT_REPO_DEPLOY_KEY.pub" "$dir/github/libreds-apt-deploy.pub"
	info
	next_steps
	;;
renew)
	fpr=$(master_fpr)
	[ -n "$fpr" ] || die "aucune clé LibreDS APT dans $GNUPGHOME."
	sub=$(gpg --list-keys --with-colons "$fpr" | awk -F: '/^sub/ { s = ($2 != "r" && $12 ~ /s/); next } /^fpr/ && s { last = $10; s = 0 } END { print last }')
	[ -n "$sub" ] || die "aucune sous-clé de signature à prolonger."
	gpg --quick-set-expire "$fpr" "$SUBKEY_VALIDITY" "$sub"
	export_files "$fpr" "$sub"
	info
	next_steps
	echo
	echo "Pensez à committer $dir/key.asc dans libreds-apt et à prévenir les utilisateurs"
	echo "de retélécharger la clé (voir index.html)."
	;;
info)
	info
	;;
shell)
	echo "export GNUPGHOME=\"$GNUPGHOME\""
	;;
*)
	sed -n '5,12p' "$0" | sed 's/^# \{0,1\}//'
	exit 2
	;;
esac
