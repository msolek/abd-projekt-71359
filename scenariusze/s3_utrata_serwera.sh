#!/usr/bin/env bash
# Scenariusz 3: całkowita utrata serwera bazy danych - usunięcie kontenera oraz wolumenów
# z danymi, archiwum WAL i lokalnymi kopiami. Zostaje tylko magazyn S3.
# SeaweedFS na tym samym hoście symuluje magazyn poza serwerem bazy.
# Odtworzenie obejmuje transakcje zapisane w WAL wysłanym do S3 przed awarią.
source "$(dirname "$0")/../scripts/lib.sh"
mkdir -p wyniki

step "1. Stan przed awarią: praca przychodni i ręczna synchronizacja z S3"
./scripts/ruch.sh 25
switch_and_archive
$DC exec -T offsite /scripts/offsite.sh push

step "2. Odcisk bazy przed awarią"
./scripts/verify.sh fingerprint pg-primary wyniki/s3_przed.txt

step "3. AWARIA: utrata serwera (kontenery i wolumeny pgdata, wal_archive, backups)"
$DC --profile restore rm -sf pg-restore >/dev/null 2>&1 || true
AWARIA_START=$SECONDS
$DC stop scheduler backup offsite pg-primary
$DC rm -f scheduler backup offsite pg-primary
docker volume rm przychodnia_pgdata przychodnia_wal_archive przychodnia_backups
docker volume ls --filter name=przychodnia
$DC ps -a --format 'table {{.Name}}\t{{.Status}}'

START=$SECONDS
step "4. Nowy serwer: puste wolumeny i pobranie kopii z S3"
$DC up -d --no-deps offsite backup
$DC exec -T offsite /scripts/offsite.sh pull
$DC exec -T backup /scripts/backup.sh list

step "5. Przygotowanie katalogu danych z kopii fizycznej (odtwarzanie do końca archiwum WAL)"
$DC exec -T backup /scripts/restore_base.sh /primary_data

step "6. Uruchomienie bazy i odtwarzanie WAL"
$DC up -d --no-deps pg-primary
wait_ready pg-primary
$DC logs pg-primary 2>&1 | grep -E 'starting archive recovery|restored log file|redo done|selected new timeline|archive recovery complete|ready to accept' | sed 's/^pg-primary *| //' | tail -8
psqlp -q -c "ALTER SYSTEM RESET restore_command;" -c "SELECT pg_reload_conf();" >/dev/null
GOTOWOSC=$SECONDS
ok "Czas procedury odtwarzania po usunięciu zasobów: $((GOTOWOSC - START)) s"
ok "RTO od początku awarii do gotowości bazy: $((GOTOWOSC - AWARIA_START)) s"

step "7. Weryfikacja: odcisk po odtworzeniu = odcisk sprzed awarii"
./scripts/verify.sh fingerprint pg-primary wyniki/s3_po.txt
./scripts/verify.sh compare wyniki/s3_przed.txt wyniki/s3_po.txt
./scripts/verify.sh check pg-primary

step "8. Weryfikacja: role, uprawnienia i logika (testy SQL)"
./scripts/test.sh
ok "Czas od początku awarii do zakończenia weryfikacji: $((SECONDS - AWARIA_START)) s"

step "9. Nowa oś czasu i pierwsza kopia fizyczna po odtworzeniu"
psqlp -c "SELECT timeline_id AS os_czasu, pg_walfile_name(pg_current_wal_lsn()) AS biezacy_wal FROM pg_control_checkpoint();"
$DC up -d scheduler
$DC exec -T backup /scripts/backup.sh base
switch_and_archive
psqlp -c "SELECT archived_count, last_archived_wal, failed_count FROM pg_stat_archiver;"
