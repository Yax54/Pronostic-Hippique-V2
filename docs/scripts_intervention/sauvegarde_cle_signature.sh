#!/bin/bash
# Sauvegarde CHIFFRÉE de la clé de signature Android, à la clé PUBLIQUE de
# l'utilisateur. Aucun mot de passe n'est créé, affiché ni transmis : seul le
# détenteur de la clé PRIVÉE correspondante peut ouvrir l'archive.
#   usage : sauvegarde_cle_signature.sh <cle_publique> <dossier_sortie> [fichier_supplementaire...]
#   <cle_publique> : clé publique OpenPGP (-----BEGIN PGP PUBLIC KEY BLOCK-----)
#                    ou clé publique RSA au format PEM (-----BEGIN PUBLIC KEY-----)
set -euo pipefail
umask 077
PUB="$1"; OUT="$2"; shift 2
A=/home/user/flutter_app/android
[ -f "$A/release-key.jks" ] && [ -f "$A/key.properties" ] || { echo "clé de signature introuvable"; exit 2; }
mkdir -p "$OUT"
W=$(mktemp -d /home/user/.prive_sauvegarde_cle_XXXXXX); trap 'rm -rf "$W"' EXIT
mkdir "$W/cle_signature_android"
cp -p "$A/release-key.jks" "$A/key.properties" "$W/cle_signature_android/"
for f in "$@"; do cp -p "$f" "$W/cle_signature_android/"; done
ALIAS=$(grep '^keyAlias=' "$A/key.properties" | cut -d= -f2-)
EMPREINTE=$(KS_S=$(grep '^storePassword=' "$A/key.properties" | cut -d= -f2-) keytool -list -v -keystore "$A/release-key.jks" -storepass:env KS_S -alias "$ALIAS" 2>/dev/null | grep 'SHA256:' | sed 's/.*SHA256: //')
{ echo "SAUVEGARDE DE LA CLÉ DE SIGNATURE ANDROID — com.racepredictor.predict"
  echo "Créée le $(date -u '+%F %T UTC')"
  echo "Alias : $ALIAS"
  echo "Empreinte SHA-256 du certificat : $EMPREINTE"
  echo "Restauration : copier release-key.jks et key.properties dans <projet>/android/"
  echo "(android/app/build.gradle.kts, suivi par Git, lit android/key.properties)."
  echo "Vérification : keytool -list -v -keystore release-key.jks -alias $ALIAS"
  echo "  doit afficher la même empreinte SHA-256."
  echo "SHA-256 des fichiers :"; (cd "$W/cle_signature_android" && sha256sum release-key.jks key.properties "${@##*/}" 2>/dev/null)
} > "$W/cle_signature_android/LISEZ-MOI.txt"
tar -C "$W" -cf "$W/clair.tar" cle_signature_android
S="$OUT/cle_signature_android_CHIFFREE_$(date -u +%Y%m%d)"
if grep -q "BEGIN PGP PUBLIC KEY BLOCK" "$PUB"; then
  export GNUPGHOME="$W/gnupg"; mkdir "$GNUPGHOME"
  gpg --batch --quiet --yes --trust-model always --recipient-file "$PUB" --output "$S.tar.gpg" --encrypt "$W/clair.tar"
  echo "$S.tar.gpg"
elif grep -q "BEGIN PUBLIC KEY" "$PUB"; then
  openssl rand -out "$W/k.bin" 32
  HK=$(od -An -v -tx1 "$W/k.bin" | tr -d ' \n'); [ ${#HK} -eq 64 ] || { echo "clé de session illisible : arrêt"; exit 4; }
  openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -in "$W/clair.tar" -out "$W/archive.enc" -pass "file:$W/k.bin"
  openssl dgst -sha256 -hmac "$(od -An -v -tx1 "$W/k.bin" | tr -d ' \n')" -r "$W/archive.enc" | cut -d' ' -f1 > "$W/archive.enc.hmac"
  openssl pkeyutl -encrypt -pubin -inkey "$PUB" -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 -in "$W/k.bin" -out "$W/cle_de_session.enc"
  cat > "$W/POUR_OUVRIR.txt" <<'TXT'
Ouvrir cette sauvegarde (avec VOTRE clé privée RSA, jamais transmise) :
  openssl pkeyutl -decrypt -inkey cle_privee.pem -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 -in cle_de_session.enc -out k.bin
  openssl dgst -sha256 -hmac "$(od -An -v -tx1 k.bin | tr -d ' \n')" -r archive.enc    # doit égaler archive.enc.hmac
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -in archive.enc -out clair.tar -pass file:k.bin
  tar -xf clair.tar && rm -f k.bin clair.tar
TXT
  tar -C "$W" -cf "$S.tar" archive.enc archive.enc.hmac cle_de_session.enc POUR_OUVRIR.txt
  echo "$S.tar"
else echo "clé publique non reconnue (attendu : OpenPGP ou RSA PEM)"; exit 3; fi
