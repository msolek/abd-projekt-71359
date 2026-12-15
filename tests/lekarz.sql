-- Testy uprawnień i RLS: lekarz (dr_kowalski, lekarz o id = 1)
BEGIN;

DO $$
DECLARE moje INT; cudze INT;
BEGIN
    SELECT count(*) FILTER (WHERE lekarz_id = 1), count(*) FILTER (WHERE lekarz_id <> 1)
    INTO moje, cudze FROM wizyty;
    IF moje = 0 OR cudze <> 0 THEN
        RAISE EXCEPTION 'FAIL RLS: widoczne wizyty własne=%, cudze=%', moje, cudze;
    END IF;
    RAISE NOTICE 'PASS lekarz: RLS - widzi tylko swoje wizyty (% wizyt)', moje;
END $$;

DO $$ BEGIN
    PERFORM pesel FROM pacjenci LIMIT 1;
    RAISE NOTICE 'PASS lekarz: odczyt pełnych danych pacjenta (PESEL)';
END $$;

DO $$
DECLARE w INT;
BEGIN
    SELECT id INTO w FROM wizyty WHERE status = 'zakonczona' LIMIT 1;
    INSERT INTO recepty (wizyta_id, lek, dawkowanie) VALUES (w, 'Test 10 mg', '1x dziennie');
    RAISE NOTICE 'PASS lekarz: wystawienie recepty do własnej wizyty';
END $$;

DO $$ BEGIN
    -- wizyta nr 2 należy do lekarza o id = 2
    INSERT INTO recepty (wizyta_id, lek, dawkowanie) VALUES (2, 'Test 10 mg', '1x dziennie');
    RAISE EXCEPTION 'FAIL lekarz wystawił receptę do cudzej wizyty';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS lekarz: RLS blokuje receptę do cudzej wizyty';
END $$;

DO $$ BEGIN
    DELETE FROM wizyty WHERE lekarz_id = 1;
    RAISE EXCEPTION 'FAIL lekarz usuwa wizyty';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS lekarz: brak prawa usuwania wizyt';
END $$;

ROLLBACK;
