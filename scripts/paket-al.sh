#!/usr/bin/env bash
# Kartları ve test sunucusunu kendi sunucumuzdan indirir. Repoda durmazlar; anahtar olmadan verilmezler.
set -euo pipefail
P="${RUNNER_TEMP:-/tmp}/paket.tar.gz"
printf 'authorization: Bearer %s' "$SORU_ANAHTARI" | curl -fsS --retry 4 --retry-delay 5 --max-time 120 -H @- -o "$P" https://85.235.75.151/api/derleme-paketi
tar xzf "$P"
rm "$P"
