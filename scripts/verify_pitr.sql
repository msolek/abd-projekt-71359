-- Asercje końcowej naprawy produkcji po PITR.
-- Parametry psql: t (czas sprzed błędu), nowe (JSON wizyt po błędzie), restore_conn.
-- ON_ERROR_STOP=1 powoduje niezerowy kod wyjścia przy każdej niezgodności.
BEGIN;

CREATE TEMP TABLE usuniete ON COMMIT DROP AS
SELECT DISTINCT (stare->>'id')::int AS id FROM audyt
WHERE tabela = 'wizyty' AND operacja = 'DELETE' AND kiedy > :'t'::timestamptz;

CREATE TEMP TABLE oczekiwane ON COMMIT DROP AS
SELECT k.* FROM dblink(:'restore_conn',
    'SELECT id, pacjent_id, lekarz_id, termin, status, opis FROM public.wizyty')
    AS k(id int, pacjent_id int, lekarz_id int, termin timestamptz, status varchar, opis text)
WHERE k.id IN (SELECT id FROM usuniete);

CREATE TEMP TABLE nowe_oczekiwane ON COMMIT DROP AS
SELECT * FROM jsonb_populate_recordset(NULL::public.wizyty, :'nowe'::jsonb);

SELECT (SELECT count(*) FROM usuniete) AS usuniete,
       (SELECT count(*) FROM wizyty WHERE id IN (SELECT id FROM usuniete)) AS przywrocone,
       (SELECT md5(coalesce(string_agg(w::text, '|' ORDER BY id), ''))
          FROM wizyty w WHERE id IN (SELECT id FROM usuniete))
       = (SELECT md5(coalesce(string_agg(w::text, '|' ORDER BY id), ''))
            FROM oczekiwane w) AS md5_zgodne,
       (SELECT count(*) FROM nowe_oczekiwane n JOIN wizyty w ON w.id = n.id
          WHERE to_jsonb(w) = to_jsonb(n)) AS nowe_po_bledzie_zachowane;

SELECT id AS konflikt_id FROM usuniete WHERE id NOT IN (SELECT id FROM wizyty);

DO $$
DECLARE
    liczba_usunietych bigint;
BEGIN
    SELECT count(*) INTO liczba_usunietych FROM usuniete;
    IF liczba_usunietych = 0 THEN
        RAISE EXCEPTION 'FAIL PITR: brak usuniętych wizyt do weryfikacji';
    END IF;
    IF (SELECT count(*) FROM oczekiwane) <> liczba_usunietych THEN
        RAISE EXCEPTION 'FAIL PITR: instancja PITR nie zawiera wszystkich usuniętych wizyt';
    END IF;
    -- Porównanie w obu kierunkach obejmuje wszystkie kolumny, także NULL.
    IF EXISTS (
        (SELECT w.* FROM wizyty w WHERE id IN (SELECT id FROM usuniete)
         EXCEPT SELECT * FROM oczekiwane)
        UNION ALL
        (SELECT * FROM oczekiwane
         EXCEPT SELECT w.* FROM wizyty w WHERE id IN (SELECT id FROM usuniete))
    ) THEN
        RAISE EXCEPTION 'FAIL PITR: brakujące lub zmienione przywrócone wizyty';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM nowe_oczekiwane) THEN
        RAISE EXCEPTION 'FAIL PITR: brak wzorca nowych wizyt po błędzie';
    END IF;
    IF EXISTS (
        SELECT 1 FROM nowe_oczekiwane n LEFT JOIN wizyty w ON w.id = n.id
        WHERE w.id IS NULL OR to_jsonb(w) IS DISTINCT FROM to_jsonb(n)
    ) THEN
        RAISE EXCEPTION 'FAIL PITR: nowe wizyty po błędzie zostały usunięte lub zmienione';
    END IF;
    RAISE NOTICE 'PASS PITR: wszystkie usunięte wizyty odtworzone bez zmian';
    RAISE NOTICE 'PASS PITR: nowe wizyty po błędzie zachowane bez zmian';
END $$;

COMMIT;
