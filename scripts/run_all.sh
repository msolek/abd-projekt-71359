#!/usr/bin/env bash
# Pełny przebieg: czyste środowisko -> baza -> kopie -> testy -> 3 scenariusze awarii.
# Używany lokalnie i w GitHub Actions. Wyniki i logi trafiają do katalogu wyniki/.
source "$(dirname "$0")/lib.sh"

step "Czyste środowisko"
$DC --profile restore down -v --remove-orphans >/dev/null 2>&1 || true
rm -rf wyniki && mkdir -p wyniki

./scripts/init.sh
step "Pierwsza kopia fizyczna i praca przychodni"
$DC exec -T backup /scripts/backup.sh base
./scripts/ruch.sh 20
./scripts/test.sh

wynik=0
for s in s1_usuniecie_tabeli s2_pitr s3_utrata_serwera; do
    step "Scenariusz $s"
    if ./scenariusze/$s.sh 2>&1 | tee "wyniki/$s.log"; then
        ok "$s: OK"; echo "$s OK" >> wyniki/podsumowanie.txt
    else
        err "$s: BŁĄD"; echo "$s BLAD" >> wyniki/podsumowanie.txt; wynik=1
    fi
done

step "Podsumowanie"
cat wyniki/podsumowanie.txt
exit $wynik
