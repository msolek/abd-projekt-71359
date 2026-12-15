-- Testy logiki bazy: wyzwalacze, unikalne terminy, audyt, transakcja z punktem zapisu
-- Uruchamiane jako anna_rej i dr_kowalski w jednej sesji (SET ROLE nie jest potrzebny -
-- testy dotyczą reguł, które obowiązują każdego użytkownika). Uruchamiane jako postgres.
BEGIN;

DO $$ BEGIN
    INSERT INTO wizyty (pacjent_id, lekarz_id, termin) VALUES (1, 1, now() - interval '1 day');
    RAISE EXCEPTION 'FAIL przyjęto wizytę w przeszłości';
EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS wyzwalacz: odrzucona wizyta w przeszłości';
END $$;

DO $$ BEGIN
    INSERT INTO wizyty (pacjent_id, lekarz_id, termin)
    VALUES (1, 1, date_trunc('week', now()) + interval '35 days 20 hours');
    RAISE EXCEPTION 'FAIL przyjęto wizytę o 20:00';
EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS wyzwalacz: odrzucona wizyta poza godzinami pracy';
END $$;

DO $$
DECLARE t TIMESTAMPTZ;
BEGIN
    SELECT termin INTO t FROM wizyty WHERE status = 'zaplanowana' AND lekarz_id = 3 LIMIT 1;
    INSERT INTO wizyty (pacjent_id, lekarz_id, termin) VALUES (5, 3, t);
    RAISE EXCEPTION 'FAIL lekarz ma dwie wizyty w tym samym terminie';
EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'PASS indeks unikalny: odrzucony podwójny termin lekarza';
END $$;

DO $$
DECLARE w INT;
BEGIN
    SELECT id INTO w FROM wizyty WHERE status = 'odwolana' LIMIT 1;
    INSERT INTO recepty (wizyta_id, lek, dawkowanie) VALUES (w, 'Test', '1x');
    RAISE EXCEPTION 'FAIL recepta do odwołanej wizyty';
EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS wyzwalacz: odrzucona recepta do odwołanej wizyty';
END $$;

DO $$
DECLARE n INT;
BEGIN
    UPDATE pacjenci SET telefon = '+48 600700800' WHERE id = 10;
    SELECT count(*) INTO n FROM audyt
    WHERE tabela = 'pacjenci' AND operacja = 'UPDATE'
      AND nowe->>'telefon' = '+48 600700800' AND stare->>'id' = '10';
    IF n <> 1 THEN RAISE EXCEPTION 'FAIL brak wpisu w audycie'; END IF;
    RAISE NOTICE 'PASS audyt: zmiana zapisana ze starą i nową wartością';
END $$;

-- transakcja: umówienie wizyty i wystawienie recepty, błędna recepta cofnięta do punktu zapisu
SAVEPOINT przed_testem;
INSERT INTO wizyty (id, pacjent_id, lekarz_id, termin, status)
VALUES (900001, 7, 2, date_trunc('week', now()) + interval '36 days 10 hours', 'zaplanowana');
UPDATE wizyty SET status = 'zakonczona' WHERE id = 900001;
INSERT INTO recepty (wizyta_id, lek, dawkowanie) VALUES (900001, 'Amoksycylina 1 g', '1 tabl. 2x dziennie');
SAVEPOINT przed_pomylka;
INSERT INTO recepty (wizyta_id, lek, dawkowanie) VALUES (900001, 'Amoksycylina 1 g', '10 tabl. 2x dziennie');
ROLLBACK TO SAVEPOINT przed_pomylka;
DO $$
DECLARE n INT;
BEGIN
    SELECT count(*) INTO n FROM recepty WHERE wizyta_id = 900001;
    IF n <> 1 THEN RAISE EXCEPTION 'FAIL po ROLLBACK TO SAVEPOINT recept: %', n; END IF;
    RAISE NOTICE 'PASS transakcja: błędna recepta cofnięta, poprawna zachowana';
END $$;

ROLLBACK;
