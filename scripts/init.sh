#!/usr/bin/env bash
# Uruchomienie środowiska i utworzenie bazy przychodni (schemat, wyzwalacze, role, dane).
source "$(dirname "$0")/lib.sh"

step "Uruchomienie kontenerów"
$DC up -d pg-primary s3 offsite backup scheduler
wait_ready pg-primary

if [ "$(psqlp -Atc "select to_regclass('public.pacjenci') is not null")" = "t" ]; then
    ok "Baza jest już utworzona - pomijam migracje"
else
    for f in sql/*.sql; do
        step "Migracja $f"
        psqlp -q < "$f"
    done
fi

step "Stan bazy"
psqlp -c "select 'pacjenci' as tabela, count(*) from pacjenci
          union all select 'lekarze', count(*) from lekarze
          union all select 'wizyty', count(*) from wizyty
          union all select 'recepty', count(*) from recepty
          union all select 'audyt', count(*) from audyt"
