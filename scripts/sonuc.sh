#!/usr/bin/env bash
# Derleme günlükleri ve ekran görüntüleri herkese açık repoda yalnızca şifreli durur.
#   sifrele  sonuc/ -> sonuc.sifreli      ac  tersi      yaz  şifreleyip sonuc-<etiket> dalına gönderir
set -euo pipefail
S=(openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -md sha256 -pass env:SORU_ANAHTARI)
sifrele() { tar czf - sonuc | "${S[@]}" -salt > sonuc.sifreli; }
case "$1" in
  sifrele) sifrele ;;
  ac) "${S[@]}" -d < sonuc.sifreli | tar xzf - ;;
  yaz)
    sifrele
    D=$(mktemp -d)
    cp sonuc.sifreli "$D/"
    cp sonuc/durum.txt "$D/"
    cd "$D"
    git init -q -b "sonuc-$GITHUB_REF_NAME"
    git add -A
    git -c user.name=derleme -c user.email=derleme@users.noreply.github.com commit -qm "$GITHUB_REF_NAME"
    git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" "sonuc-$GITHUB_REF_NAME" ;;
esac
