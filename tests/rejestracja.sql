-- Testy uprawnień: rejestracja (anna_rej)
-- Każdy test wypisuje PASS; błąd przerywa skrypt (ON_ERROR_STOP).
BEGIN;

DO $$ BEGIN
    PERFORM imie, nazwisko, telefon FROM pacjenci LIMIT 1;
    RAISE NOTICE 'PASS rejestracja: odczyt danych kontaktowych pacjentów';
END $$;

DO $$ BEGIN
    PERFORM pesel FROM pacjenci LIMIT 1;
    RAISE EXCEPTION 'FAIL rejestracja widzi PESEL';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS rejestracja: brak dostępu do kolumny pesel';
END $$;

DO $$
DECLARE p INT;
BEGIN
    INSERT INTO pacjenci (imie, nazwisko, pesel, telefon)
    VALUES ('Test', 'Rejestracja', '99010112345', '+48 500000000') RETURNING id INTO p;
    INSERT INTO wizyty (pacjent_id, lekarz_id, termin)
    VALUES (p, 1, date_trunc('week', now()) + interval '35 days 9 hours 15 minutes');
    RAISE NOTICE 'PASS rejestracja: dodanie pacjenta i umówienie wizyty';
END $$;

DO $$ BEGIN
    PERFORM 1 FROM recepty LIMIT 1;
    RAISE EXCEPTION 'FAIL rejestracja widzi recepty';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS rejestracja: brak dostępu do recept';
END $$;

DO $$ BEGIN
    PERFORM 1 FROM audyt LIMIT 1;
    RAISE EXCEPTION 'FAIL rejestracja widzi audyt';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS rejestracja: brak dostępu do dziennika audytu';
END $$;

DO $$ BEGIN
    DELETE FROM wizyty WHERE id = 1;
    RAISE EXCEPTION 'FAIL rejestracja usuwa wizyty';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS rejestracja: brak prawa usuwania wizyt';
END $$;

ROLLBACK;
