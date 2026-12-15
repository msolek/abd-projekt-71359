#!/usr/bin/env bash
# Scenariusz 2: błąd logiczny - kierownik usuwa zaplanowane wizyty zamiast odwołanych.
# Odtworzenie: kopia fizyczna + archiwum WAL do chwili sprzed błędu (PITR) na osobnej
# instancji, a następnie przeniesienie usuniętych wierszy do bazy produkcyjnej.
source "$(dirname "$0")/../scripts/lib.sh"
mkdir -p wyniki

step "1. Kopia fizyczna (pg_basebackup) i dalsza praca przychodni"
$DC exec -T backup /scripts/backup.sh base
./scripts/ruch.sh 30

step "2. Odcisk bazy i czas tuż przed błędem"
./scripts/verify.sh fingerprint pg-primary wyniki/s2_przed.txt
T=$(psqlp -Atc "select now()")
M=$(psqlp -Atc "select max(id) from wizyty")
echo "Czas docelowy odtwarzania: $T (ostatnia wizyta przed błędem: id=$M)"
sleep 2

step "3. AWARIA: DELETE z błędnym warunkiem (zamiast status = 'odwolana')"
$DC exec -T pg-primary psql -U jan_kierownik -d przychodnia -v ON_ERROR_STOP=1 \
    -c "DELETE FROM wizyty WHERE status = 'zaplanowana';"
psqlp -c "SELECT status, count(*) FROM wizyty GROUP BY status ORDER BY status;"

step "4. Przychodnia pracuje dalej - nowe wizyty po błędzie muszą zostać zachowane"
./scripts/ruch.sh 5 40

START=$SECONDS
step "5. Zamknięcie bieżącego pliku WAL i archiwizacja"
switch_and_archive

step "6. Przygotowanie instancji pg-restore z kopii fizycznej (PITR do $T)"
$DC --profile restore rm -sf pg-restore >/dev/null 2>&1 || true
$DC exec -T backup /scripts/restore_base.sh /restore "$T"

step "7. Uruchomienie pg-restore i odtwarzanie WAL"
$DC --profile restore up -d pg-restore
wait_ready pg-restore
$DC --profile restore logs pg-restore 2>&1 | grep -E 'starting point-in-time|restored log file|recovery stopping|archive recovery complete|ready to accept' | sed 's/^pg-restore *| //' | tail -8
ok "Czas odtworzenia instancji PITR: $((SECONDS - START)) s"

step "8. Weryfikacja: odcisk instancji odtworzonej = odcisk sprzed błędu"
./scripts/verify.sh fingerprint pg-restore wyniki/s2_pitr.txt
./scripts/verify.sh compare wyniki/s2_przed.txt wyniki/s2_pitr.txt
./scripts/verify.sh check pg-restore

step "9. Naprawa produkcji: przywrócenie usuniętych wizyt z pg-restore (dblink)"
# usunięte wiersze wskazuje dziennik audytu (operacja DELETE po czasie T),
# a ich dokładną zawartość - instancja odtworzona do chwili sprzed błędu
psqlp -v t="$T" <<'SQL'
INSERT INTO wizyty (id, pacjent_id, lekarz_id, termin, status, opis)
SELECT k.*
FROM dblink('host=pg-restore dbname=przychodnia user=postgres password=postgres',
            'SELECT id, pacjent_id, lekarz_id, termin, status, opis FROM wizyty')
     AS k(id int, pacjent_id int, lekarz_id int, termin timestamptz, status varchar, opis text)
WHERE k.id IN (SELECT (stare->>'id')::int FROM audyt
               WHERE tabela = 'wizyty' AND operacja = 'DELETE' AND kiedy > :'t')
  AND NOT EXISTS (SELECT 1 FROM wizyty w WHERE w.id = k.id)
ON CONFLICT DO NOTHING;   -- termin zajęty po błędzie -> do ręcznego wyjaśnienia (lista niżej)
SQL
ok "Czas do pełnej naprawy (RTO): $((SECONDS - START)) s"

step "10. Weryfikacja naprawy: przywrócone wiersze identyczne z instancją PITR"
psqlp -v t="$T" -v m="$M" <<'SQL'
CREATE TEMP TABLE usuniete AS
SELECT (stare->>'id')::int AS id FROM audyt
WHERE tabela = 'wizyty' AND operacja = 'DELETE' AND kiedy > :'t';

SELECT (SELECT count(*) FROM usuniete) AS usuniete,
       (SELECT count(*) FROM wizyty WHERE id IN (SELECT id FROM usuniete)) AS przywrocone,
       (SELECT md5(string_agg(t::text, '|' ORDER BY id))
          FROM (SELECT id, pacjent_id, lekarz_id, termin, status, opis FROM wizyty
                WHERE id IN (SELECT id FROM usuniete)) t)
       = (SELECT md5 FROM dblink('host=pg-restore dbname=przychodnia user=postgres password=postgres',
            format('SELECT md5(string_agg(t::text, %L ORDER BY id)) FROM
                      (SELECT id, pacjent_id, lekarz_id, termin, status, opis FROM wizyty
                       WHERE id = ANY (%L)) t', '|', (SELECT array_agg(id) FROM usuniete)))
            AS k(md5 text)) AS md5_zgodne,
       (SELECT count(*) FROM wizyty WHERE id > :m) AS nowe_po_bledzie_zachowane;

-- konflikty: usunięte wizyty, których termin został w międzyczasie zajęty (oczekiwane 0)
SELECT id AS konflikt_id FROM usuniete WHERE id NOT IN (SELECT id FROM wizyty);
SQL
psqlp -c "SELECT status, count(*) FROM wizyty GROUP BY status ORDER BY status;"
./scripts/verify.sh check pg-primary

step "11. Usunięcie instancji testowej pg-restore"
$DC --profile restore rm -sf pg-restore
