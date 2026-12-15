#!/usr/bin/env bash
# Stan środowiska: kontenery, konfiguracja archiwizacji, archiwum WAL, kopie, S3.
source "$(dirname "$0")/lib.sh"

step "Kontenery"
$DC ps --format 'table {{.Name}}\t{{.Image}}\t{{.Status}}'

step "Konfiguracja instancji produkcyjnej"
psqlp -c "SELECT name, setting FROM pg_settings
          WHERE name IN ('server_version', 'wal_level', 'archive_mode', 'archive_command',
                         'archive_timeout', 'data_checksums', 'password_encryption',
                         'shared_preload_libraries', 'log_lock_waits')
          ORDER BY name"

step "Archiwizacja WAL"
psqlp -c "SELECT archived_count AS zarchiwizowane, last_archived_wal AS ostatni_plik,
                 to_char(last_archived_time, 'YYYY-MM-DD HH24:MI:SS') AS kiedy,
                 failed_count AS bledy
          FROM pg_stat_archiver"

step "Kopie zapasowe (wolumen backups)"
$DC exec -T backup /scripts/backup.sh list

step "Kopia poza serwerem (S3)"
$DC exec -T offsite /scripts/offsite.sh list || true
