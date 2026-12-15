#!/usr/bin/env bash
# Testy SQL uruchamiane jako właściwi użytkownicy (role, RLS, wyzwalacze, transakcje).
# Testy działają w transakcjach wycofywanych na końcu - nie zmieniają danych.
#   test.sh [usługa]   domyślnie pg-primary
source "$(dirname "$0")/lib.sh"
SVC=${1:-pg-primary}

run() {  # run <użytkownik> <plik>
    local out
    if out=$($DC exec -T "$SVC" psql -U "$1" -d przychodnia -q -v ON_ERROR_STOP=1 < "$2" 2>&1); then
        grep -o 'PASS.*' <<< "$out" | sed "s/^/  [$1] /"
    else
        grep -o 'PASS.*' <<< "$out" | sed "s/^/  [$1] /"
        err "  [$1] $(grep -E 'ERROR|FAIL' <<< "$out" | head -1)"
        return 1
    fi
}

step "Testy SQL ($SVC)"
fail=0
run anna_rej      tests/rejestracja.sql       || fail=1
run dr_kowalski   tests/lekarz.sql            || fail=1
run jan_kierownik tests/kierownik_audytor.sql || fail=1
run ewa_audytor   tests/audytor.sql           || fail=1
run postgres      tests/logika.sql            || fail=1

total=$(cat tests/*.sql | grep -c "RAISE NOTICE 'PASS")
if [ $fail -eq 0 ]; then ok "Wszystkie testy zakończone powodzeniem ($total)"; else err "Niektóre testy nie przeszły"; exit 1; fi
