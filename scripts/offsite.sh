#!/bin/sh
# Magazyn S3 - uruchamiany w kontenerze "offsite" (rclone + S3).
# SeaweedFS na tym samym hoście to symulacja off-site, nie pełna reguła 3-2-1.
#   offsite.sh push  - wysłanie kopii i archiwum WAL do S3 (co minutę z harmonogramu)
#   offsite.sh pull  - pobranie wszystkiego z S3 na nowy serwer (po awarii)
#   offsite.sh list  - zawartość zasobnika
set -eu
DST=offsite:przychodnia
export RCLONE_CONFIG=/tmp/rclone.conf; touch "$RCLONE_CONFIG"

case "${1:-}" in
    push)
        rclone mkdir "$DST"
        # kopie: lustro (usunięte przez retencję znikają też w S3)
        rclone sync /backups "$DST/backups" --checksum
        # WAL: tylko dopisywanie
        rclone copy /wal_archive "$DST/wal" --checksum
        echo "$(date '+%F %T') OFFSITE push OK wal=$(rclone lsf "$DST/wal" | wc -l) plików"
        ;;
    pull)
        rclone copy "$DST/backups" /backups --checksum
        rclone copy "$DST/wal" /wal_archive --checksum
        chown -R 999:999 /wal_archive
        echo "$(date '+%F %T') OFFSITE pull OK"
        ;;
    list)
        rclone size "$DST/backups"
        rclone size "$DST/wal"
        rclone lsl "$DST/backups" | grep -E 'base.tar.gz|przychodnia.dump' | sort -k4
        ;;
    *) echo "użycie: $0 push|pull|list"; exit 1 ;;
esac
