#!/usr/bin/env bash
# Veritabanı testlerini boş bir PostgreSQL veritabanında çalıştırır.
# Kullanım: PGHOST=... PGUSER=... PGPASSWORD=... supabase/test/calistir.sh
# PGHOST verilmezse geçici bir PostgreSQL sunucusu başlatılır (initdb gerekir).
set -euo pipefail
klasor="$(cd "$(dirname "$0")" && pwd)"
kok="$(dirname "$klasor")"
python3 "$klasor/where_denetimi.py"

if [ -z "${PGHOST:-}" ]; then
  bin="$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -1)"
  export PATH="$bin:$PATH"
  gecici="$(mktemp -d)"
  initdb -D "$gecici/veri" -U postgres -A trust >/dev/null
  pg_ctl -D "$gecici/veri" -o "-k $gecici -p 54329 -c listen_addresses=''" -l "$gecici/log" -w start >/dev/null
  trap 'pg_ctl -D "$gecici/veri" -m immediate stop >/dev/null; rm -r "$gecici"' EXIT
  export PGHOST="$gecici" PGPORT=54329 PGUSER=postgres
fi

psql -q -v ON_ERROR_STOP=1 -d postgres -c 'drop database if exists ticari_test' -c 'create database ticari_test'
calis() { psql -q -X -v ON_ERROR_STOP=1 -d ticari_test "$@"; }
calis -f "$klasor/00_supabase_taklidi.sql"
for f in 01_sema 02_islemler 03_okuma; do calis -f "$kok/$f.sql" >/dev/null; done
sed "s/KULLANICI_ADINIZ@ticari.app/mehmet@ticari.app/" "$kok/04_guvenlik.sql" | calis >/dev/null
calis -f "$kok/05_yedek.sql" >/dev/null
calis -f "$kok/06_yonetim.sql" >/dev/null
calis -f "$kok/07_firma.sql" >/dev/null
calis -f "$kok/08_cek.sql" >/dev/null
calis -o /dev/null -v ornek="$(cat "$(dirname "$kok")/logo_aktarim/test/ornek_cikti.json")" -f "$klasor/veritabani_testi.sql" 2>&1 | sed 's/^psql:[^ ]* NOTICE:  //'
