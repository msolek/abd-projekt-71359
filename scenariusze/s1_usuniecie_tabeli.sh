#!/usr/bin/env bash
# Scenariusz 1: błąd administratora - usunięcie tabeli recepty (DROP TABLE).
# Odtworzenie: selektywne z kopii logicznej (pg_restore -L) bez zatrzymywania bazy.
source "$(dirname "$0")/../scripts/lib.sh"
mkdir -p wyniki

step "1. Kopia logiczna z harmonogramu (pg_dump -Fc)"
$DC exec -T backup /scripts/backup.sh dump
DUMP=$($DC exec -T backup sh -c 'ls -1d /backups/dump/*/ | sort | tail -1')

step "2. Odcisk bazy przed awarią"
./scripts/verify.sh fingerprint pg-primary wyniki/s1_przed.txt

step "3. AWARIA: administrator usuwa tabelę recepty"
psqlp -c "DROP TABLE recepty;"
psqlp -c "\dt"
$DC exec -T pg-primary psql -U dr_kowalski -d przychodnia -c "SELECT count(*) FROM recepty;" || true

START=$SECONDS
step "4. Lista obiektów tabeli recepty w archiwum ($DUMP)"
$DC exec -T backup sh -c "pg_restore -l $DUMP/przychodnia.dump | grep -E ' recepty( |_)' | tee /tmp/recepty.list"

step "5. Odtworzenie tabeli z danymi, kluczami, indeksem, wyzwalaczami, RLS i uprawnieniami"
$DC exec -T backup sh -c "PGPASSWORD=\$ADMIN_PASSWORD pg_restore -U postgres -d przychodnia -L /tmp/recepty.list --exit-on-error $DUMP/przychodnia.dump"
ok "Czas odtwarzania (RTO): $((SECONDS - START)) s"

step "6. Weryfikacja: odcisk po odtworzeniu"
./scripts/verify.sh fingerprint pg-primary wyniki/s1_po.txt
./scripts/verify.sh compare wyniki/s1_przed.txt wyniki/s1_po.txt

step "7. Weryfikacja: testy spójności i uprawnień"
./scripts/verify.sh check pg-primary
./scripts/test.sh
