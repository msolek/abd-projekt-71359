-- Testy uprawnień: kierownik (jan_kierownik), uruchamiane jako jan_kierownik
BEGIN;

DO $$
DECLARE n INT;
BEGIN
    SELECT count(*) INTO n FROM wizyty;
    IF n < 60000 THEN RAISE EXCEPTION 'FAIL kierownik widzi tylko % wizyt', n; END IF;
    RAISE NOTICE 'PASS kierownik: widzi wszystkie wizyty (%)', n;
END $$;

DO $$ BEGIN
    PERFORM 1 FROM audyt LIMIT 1;
    PERFORM 1 FROM recepty LIMIT 1;
    RAISE NOTICE 'PASS kierownik: odczyt recept i dziennika audytu';
END $$;

DO $$ BEGIN
    UPDATE recepty SET lek = 'zmiana' WHERE id = 1;
    RAISE EXCEPTION 'FAIL kierownik modyfikuje recepty';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS kierownik: brak prawa modyfikacji recept';
END $$;

DO $$ BEGIN
    SET LOCAL ROLE rejestracja;
    RAISE EXCEPTION 'FAIL kierownik przejął rolę rejestracja';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS kierownik: ADMIN OPTION bez prawa SET ROLE rejestracja';
END $$;

ROLLBACK;
