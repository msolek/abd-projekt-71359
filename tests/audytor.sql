-- Testy uprawnień: audytor (ewa_audytor)
BEGIN;

DO $$ BEGIN
    PERFORM 1 FROM audyt LIMIT 1;
    RAISE NOTICE 'PASS audytor: odczyt dziennika audytu';
END $$;

DO $$ BEGIN
    PERFORM 1 FROM pacjenci LIMIT 1;
    RAISE EXCEPTION 'FAIL audytor widzi pacjentów';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS audytor: brak dostępu do danych pacjentów';
END $$;

DO $$ BEGIN
    DELETE FROM audyt;
    RAISE EXCEPTION 'FAIL audytor usuwa wpisy audytu';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS audytor: brak prawa usuwania wpisów audytu';
END $$;

ROLLBACK;
