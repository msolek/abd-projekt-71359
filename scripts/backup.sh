#!/usr/bin/env bash
# Kopie zapasowe - uruchamiany w kontenerze "backup" (ręcznie lub przez harmonogram).
#   backup.sh dump   - kopia logiczna (pg_dump -Fc + role), przechowywane 14 ostatnich
#   backup.sh base   - kopia fizyczna (pg_basebackup), przechowywane 7 ostatnich
#   backup.sh list   - lista kopii
set -euo pipefail

B=/backups
TS=$(date +%Y%m%d_%H%M%S)
KEEP_DUMP=14
KEEP_BASE=7

log() { echo "$(date '+%F %T') $*" | tee -a "$B/backup.log"; }

retention() {  # retention <katalog> <ile_zostawić>
    ls -1d "$1"/*/ 2>/dev/null | sort | head -n -"$2" | while read -r old; do
        rm -rf "$old"; log "RETENCJA usunięto $old"
    done
}

dump() {
    local d=$B/dump/$TS start=$SECONDS
    mkdir -p "$d"
    pg_dump -d przychodnia -Fc -Z 6 -f "$d/przychodnia.dump"
    # role serwera (bez haseł - konto kopii nie jest superużytkownikiem)
    pg_dumpall --roles-only --no-role-passwords -f "$d/role.sql"
    # odczyt spisu treści potwierdza, że archiwum jest kompletne
    pg_restore -l "$d/przychodnia.dump" > "$d/spis.txt"
    (cd "$d" && sha256sum przychodnia.dump role.sql > SHA256SUMS)
    log "DUMP OK $d rozmiar=$(du -sh "$d" | cut -f1) czas=$((SECONDS - start))s"
    retention "$B/dump" $KEEP_DUMP
}

base() {
    local d=$B/base/$TS start=$SECONDS
    mkdir -p "$d"
    pg_basebackup -D "$d/data" -Fp -Xs -c fast -l "base_$TS"
    # sprawdzenie kopii z manifestem (sumy kontrolne plików + ciągłość WAL)
    pg_verifybackup -q "$d/data"
    grep 'START WAL LOCATION' "$d/data/backup_label" | sed 's/.*file \(.*\))/\1/' > "$d/START_WAL"
    tar -czf "$d/base.tar.gz" -C "$d/data" .
    rm -rf "$d/data"
    (cd "$d" && sha256sum base.tar.gz > SHA256SUMS)
    log "BASE OK $d rozmiar=$(du -sh "$d" | cut -f1) czas=$((SECONDS - start))s start_wal=$(cat "$d/START_WAL")"
    retention "$B/base" $KEEP_BASE
    # pliki WAL starsze niż najstarsza zachowana kopia fizyczna nie są już potrzebne
    local oldest
    oldest=$(ls -1d "$B"/base/*/ | sort | head -1)
    pg_archivecleanup /wal_archive "$(cat "$oldest/START_WAL")"
}

list() {
    echo "== Kopie fizyczne (pg_basebackup)"; ls -lh "$B"/base/*/base.tar.gz 2>/dev/null || true
    echo "== Kopie logiczne (pg_dump)";        ls -lh "$B"/dump/*/przychodnia.dump 2>/dev/null || true
    echo "== Archiwum WAL: $(ls /wal_archive | wc -l) plików, $(du -sh /wal_archive | cut -f1)"
}

case "${1:-}" in
    dump) dump ;;
    base) base ;;
    list) list ;;
    *) echo "użycie: $0 dump|base|list"; exit 1 ;;
esac
