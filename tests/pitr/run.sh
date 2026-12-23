#!/usr/bin/env bash
# Testy asercji PITR w nowym, tymczasowym klastrze lokalnego PostgreSQL.
# Nie łączy się z istniejącą bazą ani ze środowiskiem Docker.
# Użycie: PGBIN=/ścieżka/do/postgresql17/bin bash tests/pitr/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
PGBIN=${PGBIN:-$(dirname "$(command -v postgres)")}
WORK=$(mktemp -d "${TMPDIR:-/tmp}/przychodnia-pitr.XXXXXX")

cleanup() {
    if [ -f "$WORK/data/postmaster.pid" ]; then
        "$PGBIN/pg_ctl" -D "$WORK/data" -m fast -w stop >/dev/null
    fi
    # Usuwamy wyłącznie katalog utworzony przez ten test.
    rm -rf "$WORK"
}
trap cleanup EXIT

# Port przydzielony przez system. Test nie korzysta ze stałego portu istniejącej bazy.
PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')
"$PGBIN/initdb" -D "$WORK/data" -U postgres -A trust --no-locale -E UTF8 >/dev/null
"$PGBIN/pg_ctl" -D "$WORK/data" -l "$WORK/server.log" \
    -o "-p $PORT -c listen_addresses='127.0.0.1' -c unix_socket_directories=''" -w start >/dev/null
export PGHOST=127.0.0.1 PGPORT="$PORT" PGUSER=postgres PGDATABASE=pitr_test
"$PGBIN/createdb" pitr_test
"$PGBIN/createdb" pitr_reference
"$PGBIN/psql" -X -q -v ON_ERROR_STOP=1 <<'SQL'
CREATE EXTENSION dblink;
CREATE TABLE wizyty (
    id int PRIMARY KEY, pacjent_id int, lekarz_id int, termin timestamptz,
    status varchar, opis text
);
CREATE TABLE audyt (tabela name, operacja varchar, kiedy timestamptz, stare jsonb);
SQL
"$PGBIN/psql" -X -q -v ON_ERROR_STOP=1 -d pitr_reference \
    -c 'CREATE TABLE wizyty (id int PRIMARY KEY, pacjent_id int, lekarz_id int, termin timestamptz, status varchar, opis text)'

NOWE='[{"id":3,"pacjent_id":3,"lekarz_id":1,"termin":"2027-01-02T10:00:00+01:00","status":"zaplanowana","opis":"nowa wizyta"}]'
CONN="host=127.0.0.1 port=$PORT dbname=pitr_reference user=postgres"
"$PGBIN/psql" -X -Atc 'SELECT version()'

fixture() {
    "$PGBIN/psql" -X -q -v ON_ERROR_STOP=1 <<'SQL'
TRUNCATE wizyty, audyt;
INSERT INTO wizyty VALUES
    (1, 1, 1, '2027-01-02 08:00:00+01', 'zaplanowana', 'pierwsza'),
    (2, 2, 1, '2027-01-02 09:00:00+01', 'zaplanowana', NULL),
    (3, 3, 1, '2027-01-02 10:00:00+01', 'zaplanowana', 'nowa wizyta');
INSERT INTO audyt SELECT 'wizyty', 'DELETE', '2026-12-15 06:52:00+01', to_jsonb(w)
FROM wizyty w WHERE id IN (1, 2);
SQL
    "$PGBIN/psql" -X -q -v ON_ERROR_STOP=1 -d pitr_reference <<'SQL'
TRUNCATE wizyty;
INSERT INTO wizyty VALUES
    (1, 1, 1, '2027-01-02 08:00:00+01', 'zaplanowana', 'pierwsza'),
    (2, 2, 1, '2027-01-02 09:00:00+01', 'zaplanowana', NULL);
SQL
}

case_test() { # nazwa, baza do zmiany, SQL zmiany, oczekiwany błąd, wzorzec nowych wizyt
    fixture
    if [ -n "$3" ]; then
        "$PGBIN/psql" -X -q -v ON_ERROR_STOP=1 -d "$2" -c "$3"
    fi
    if "$PGBIN/psql" -X -v ON_ERROR_STOP=1 -v t='2026-12-15 06:51:00+01' \
        -v nowe="$5" -v restore_conn="$CONN" -f scripts/verify_pitr.sql > "$WORK/result.log" 2>&1; then
        if [ -n "$4" ]; then
            cat "$WORK/result.log"; echo "FAIL: $1 nie wykrył niezgodności"; exit 1
        fi
    else
        if [ -z "$4" ] || ! grep -Fq "$4" "$WORK/result.log"; then
            cat "$WORK/result.log"; echo "FAIL: $1 zakończył się nieoczekiwanym błędem"; exit 1
        fi
    fi
    echo "PASS: $1"
}

case_test 'poprawne odtworzenie i zachowanie nowych wizyt' pitr_test '' '' "$NOWE"
case_test 'brak przywróconego wiersza' pitr_test 'DELETE FROM wizyty WHERE id = 2' 'brakujące lub zmienione przywrócone wizyty' "$NOWE"
case_test 'zmiana treści przywróconego wiersza (także NULL)' pitr_test "UPDATE wizyty SET opis = 'zmiana' WHERE id = 2" 'brakujące lub zmienione przywrócone wizyty' "$NOWE"
case_test 'utrata nowej wizyty' pitr_test 'DELETE FROM wizyty WHERE id = 3' 'nowe wizyty po błędzie zostały usunięte lub zmienione' "$NOWE"
case_test 'zmiana treści nowej wizyty' pitr_test "UPDATE wizyty SET opis = 'zmiana' WHERE id = 3" 'nowe wizyty po błędzie zostały usunięte lub zmienione' "$NOWE"
case_test 'niepełny wzorzec PITR' pitr_reference 'DELETE FROM wizyty WHERE id = 2' 'instancja PITR nie zawiera wszystkich usuniętych wizyt' "$NOWE"
case_test 'brak usuniętych wizyt' pitr_test 'TRUNCATE audyt' 'brak usuniętych wizyt do weryfikacji' "$NOWE"
case_test 'brak wzorca nowych wizyt' pitr_test '' 'brak wzorca nowych wizyt po błędzie' '[]'
echo 'Wynik: 8/8 testów asercji PITR OK'
