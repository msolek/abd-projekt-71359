#!/usr/bin/env bash
# Symulacja pracy przychodni (zmiany po wykonaniu kopii zapasowej).
# Operacje wykonują prawdziwi użytkownicy - zmiany trafiają do audytu.
#   ruch.sh [liczba_wizyt] [tydzień]   domyślnie 20 wizyt od 20. tygodnia
source "$(dirname "$0")/lib.sh"
N=${1:-20}
W=${2:-20}

as() { $DC exec -T pg-primary psql -U "$1" -d przychodnia -q -v ON_ERROR_STOP=1 -v n="$N" -v w="$W"; }

# rejestracja: nowe wizyty (terminy od tygodnia W, poza danymi przykładowymi) i zmiana telefonu
as anna_rej <<'SQL'
WITH start AS (SELECT count(*) AS k FROM wizyty
               WHERE termin >= date_trunc('week', now()) + :w * interval '1 week'
                 AND termin <  date_trunc('week', now()) + (:w + 10) * interval '1 week')
INSERT INTO wizyty (pacjent_id, lekarz_id, termin, opis)
SELECT 1 + (random() * 1999)::int,
       1 + (k + i) % 20,
       date_trunc('week', now()) + :w * interval '1 week'
         + (((k + i) / 400 / 5) * 7 + ((k + i) / 400 % 5)) * interval '1 day'
         + interval '8 hours' + ((k + i) / 20 % 20) * interval '30 minutes',
       'Rejestracja telefoniczna'
FROM start, generate_series(0, :n - 1) i;
UPDATE pacjenci SET telefon = '+48 7' || lpad((random() * 99999999)::int::text, 8, '0')
WHERE id = 1 + (random() * 1999)::int;
SQL

# lekarz: zakończenie dwóch własnych wizyt i wystawienie recept
as dr_kowalski <<'SQL'
WITH w AS (
    UPDATE wizyty SET status = 'zakonczona', opis = 'Badanie kontrolne'
    WHERE id IN (SELECT id FROM wizyty WHERE status = 'zaplanowana' ORDER BY termin LIMIT 2)
    RETURNING id
)
INSERT INTO recepty (wizyta_id, lek, dawkowanie)
SELECT id, 'Ibuprofen 400 mg', '1 tabl. 2x dziennie' FROM w;
SQL

# kierownik: odwołanie jednej wizyty
as jan_kierownik <<'SQL'
UPDATE wizyty SET status = 'odwolana'
WHERE id = (SELECT id FROM wizyty WHERE status = 'zaplanowana' ORDER BY random() LIMIT 1);
SQL

psqlp -Atc "select format('ruch: wizyty=%s, recepty=%s, wpisy audytu=%s',
             (select count(*) from wizyty), (select count(*) from recepty), (select count(*) from audyt))"
