#!/usr/bin/env bash
# Przygotowanie katalogu danych z kopii fizycznej - uruchamiany w kontenerze "backup".
#   restore_base.sh <katalog_docelowy> [czas_docelowy]
#     katalog_docelowy: /restore (instancja pg-restore) lub /primary_data (pg-primary)
#     czas_docelowy:    odtwarzanie do punktu w czasie (PITR); bez niego - do końca archiwum WAL
set -euo pipefail
TARGET=$1
TIME=${2:-}
BASE=$(ls -1d /backups/base/*/ | sort | tail -1)

echo "Kopia fizyczna: $BASE"
echo "1. Sprawdzenie sumy kontrolnej archiwum"
(cd "$BASE" && sha256sum -c SHA256SUMS)

echo "2. Rozpakowanie do $TARGET"
find "$TARGET" -mindepth 1 -delete
tar -xzf "$BASE/base.tar.gz" -C "$TARGET"

echo "3. Weryfikacja plików z manifestem kopii (pg_verifybackup)"
pg_verifybackup "$TARGET"

echo "4. Konfiguracja odtwarzania z archiwum WAL"
{
    echo "restore_command = 'cp /wal_archive/%f %p'"
    if [ -n "$TIME" ]; then
        echo "recovery_target_time = '$TIME'"
        echo "recovery_target_action = 'promote'"
    fi
} >> "$TARGET/postgresql.auto.conf"
touch "$TARGET/recovery.signal"
chown -R 999:999 "$TARGET"
chmod 700 "$TARGET"
grep -E 'restore_command|recovery_target' "$TARGET/postgresql.auto.conf"
echo "Pliki WAL w archiwum: $(ls /wal_archive | wc -l)"
