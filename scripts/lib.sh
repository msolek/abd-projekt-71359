# Wspólne funkcje skryptów uruchamianych na komputerze administratora.
# Użycie: source "$(dirname "$0")/lib.sh"

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

DC="docker compose"

# psql na instancji produkcyjnej / testowej (jako superużytkownik przez gniazdo lokalne)
psqlp() { $DC exec -T pg-primary psql -U postgres -d przychodnia -v ON_ERROR_STOP=1 "$@"; }
psqlr() { $DC exec -T pg-restore psql -U postgres -d przychodnia -v ON_ERROR_STOP=1 "$@"; }

# krok scenariusza z godziną - czytelny przebieg w terminalu
step() { printf '\n\033[1;34m[%s] ==> %s\033[0m\n' "$(date +%H:%M:%S)" "$*"; }
ok()   { printf '\033[1;32m%s\033[0m\n' "$*"; }
err()  { printf '\033[1;31m%s\033[0m\n' "$*"; }

wait_ready() {  # wait_ready <usługa>
    for _ in $(seq 1 60); do
        if $DC exec -T "$1" pg_isready -U postgres -d przychodnia -q 2>/dev/null; then
            # pg_isready odpowiada także w trakcie odtwarzania - czekamy na koniec recovery
            if [ "$($DC exec -T "$1" psql -U postgres -d przychodnia -Atc 'select pg_is_in_recovery()' 2>/dev/null)" = "f" ]; then
                return 0
            fi
        fi
        sleep 2
    done
    err "Usługa $1 nie jest gotowa"; return 1
}

# wymuszenie zamknięcia bieżącego pliku WAL i oczekiwanie na jego archiwizację
switch_and_archive() {
    local wal
    # mały rekord w WAL gwarantuje, że przełączenie pliku nastąpi także bez innych zmian
    psqlp -Atc "select pg_logical_emit_message(false, 'archiwizacja', now()::text)" >/dev/null
    wal=$(psqlp -Atc "select pg_walfile_name(pg_switch_wal())")
    for _ in $(seq 1 30); do
        if [ "$(psqlp -Atc "select coalesce(last_archived_wal >= '$wal', false) from pg_stat_archiver")" = "t" ]; then
            echo "$wal"; return 0
        fi
        sleep 1
    done
    err "Plik WAL $wal nie został zarchiwizowany"; return 1
}
