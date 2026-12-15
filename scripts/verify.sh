#!/usr/bin/env bash
# Weryfikacja odtworzenia.
#   verify.sh fingerprint <usługa> <plik>   - zapis odcisku bazy do pliku
#   verify.sh compare <plik_przed> <plik_po> - porównanie dwóch odcisków
#   verify.sh check <usługa>                 - testy spójności (FK, sekwencje, amcheck, checksums)
source "$(dirname "$0")/lib.sh"

fingerprint() {
    mkdir -p wyniki
    $DC exec -T "$1" psql -U postgres -d przychodnia -v ON_ERROR_STOP=1 -AtF '|' < scripts/fingerprint.sql > "$2"
    ok "Zapisano odcisk bazy ($1) -> $2"
}

compare() {
    local zle=0
    printf '%-14s %-8s %-8s %s\n' OBIEKT PRZED PO WYNIK
    while IFS='|' read -r obj n1 m1; do
        IFS='|' read -r _ n2 m2 < <(grep "^$obj|" "$2")
        if [ "$n1" = "$n2" ] && [ "$m1" = "$m2" ]; then
            printf '%-14s %-8s %-8s \033[32mOK (md5 %s...)\033[0m\n' "$obj" "$n1" "$n2" "${m1:0:8}"
        else
            printf '%-14s %-8s %-8s \033[31mRÓŻNICA\033[0m\n' "$obj" "$n1" "${n2:--}"
            zle=$((zle + 1))
        fi
    done < "$1"
    [ $zle -eq 0 ] && ok "Odciski identyczne - dane odtworzone w 100%" || err "Liczba różnic: $zle"
    return $zle
}

check() {
    local out
    out=$($DC exec -T "$1" psql -U postgres -d przychodnia -v ON_ERROR_STOP=1 -P pager=off < scripts/spojnosc.sql)
    echo "$out"
    if grep -q 'BLAD' <<< "$out"; then err "Testy spójności: są błędy"; return 1; fi
    ok "Testy spójności: wszystkie OK"
}

case "${1:-}" in
    fingerprint) fingerprint "$2" "$3" ;;
    compare)     compare "$2" "$3" ;;
    check)       check "$2" ;;
    *) echo "użycie: $0 fingerprint|compare|check ..."; exit 1 ;;
esac
