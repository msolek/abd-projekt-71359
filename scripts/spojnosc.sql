-- Sprawdzenie spójności bazy po odtworzeniu.
-- Każdy wiersz: nazwa testu, wynik, OK/BLAD.
WITH testy AS (
    SELECT 'wizyty bez pacjenta' AS test,
           (SELECT count(*) FROM wizyty w LEFT JOIN pacjenci p ON p.id = w.pacjent_id WHERE p.id IS NULL)::text AS wynik,
           '0' AS oczekiwane
    UNION ALL
    SELECT 'wizyty bez lekarza',
           (SELECT count(*) FROM wizyty w LEFT JOIN lekarze l ON l.id = w.lekarz_id WHERE l.id IS NULL)::text, '0'
    UNION ALL
    SELECT 'recepty bez wizyty',
           (SELECT count(*) FROM recepty r LEFT JOIN wizyty w ON w.id = r.wizyta_id WHERE w.id IS NULL)::text, '0'
    UNION ALL
    SELECT 'klucze obce (aktywne)',
           (SELECT count(*) FROM pg_constraint WHERE contype = 'f' AND convalidated
              AND connamespace = 'public'::regnamespace)::text, '3'
    UNION ALL
    SELECT 'kolidujące terminy lekarzy',
           (SELECT count(*) FROM (SELECT lekarz_id, termin FROM wizyty WHERE status <> 'odwolana'
                                  GROUP BY 1, 2 HAVING count(*) > 1) x)::text, '0'
    UNION ALL
    SELECT 'sekwencje >= max(id)',
           (SELECT count(*) FROM (VALUES
                ('pacjenci', (SELECT last_value FROM pacjenci_id_seq), (SELECT max(id) FROM pacjenci)),
                ('lekarze',  (SELECT last_value FROM lekarze_id_seq),  (SELECT max(id) FROM lekarze)),
                ('wizyty',   (SELECT last_value FROM wizyty_id_seq),   (SELECT max(id) FROM wizyty)),
                ('recepty',  (SELECT last_value FROM recepty_id_seq),  (SELECT max(id) FROM recepty)),
                ('audyt',    (SELECT last_value FROM audyt_id_seq),    (SELECT coalesce(max(id), 0) FROM audyt))
            ) s(t, ost, mx) WHERE ost < mx)::text, '0'
    UNION ALL
    SELECT 'RLS włączone (wizyty, recepty)',
           (SELECT count(*) FROM pg_class WHERE relname IN ('wizyty', 'recepty') AND relrowsecurity)::text, '2'
    UNION ALL
    SELECT 'sumy kontrolne stron (data_checksums)', current_setting('data_checksums'), 'on'
    UNION ALL
    SELECT 'błędy sum kontrolnych',
           (SELECT coalesce(sum(checksum_failures), 0) FROM pg_stat_database)::text, '0'
    UNION ALL
    SELECT 'indeksy B-drzewa (amcheck)',
           (SELECT count(*) FROM (
                SELECT bt_index_check(c.oid, true)
                FROM pg_index i JOIN pg_class c ON c.oid = i.indexrelid
                JOIN pg_am a ON a.oid = c.relam
                WHERE a.amname = 'btree' AND c.relnamespace = 'public'::regnamespace) x)::text || ' sprawdzonych',
           (SELECT count(*) FROM pg_index i JOIN pg_class c ON c.oid = i.indexrelid
              WHERE c.relnamespace = 'public'::regnamespace)::text || ' sprawdzonych'
    UNION ALL
    SELECT 'uszkodzone strony tabel (amcheck)',
           (SELECT count(*) FROM pg_class c, verify_heapam(c.oid)
             WHERE c.relkind = 'r' AND c.relnamespace = 'public'::regnamespace)::text, '0'
)
SELECT test, wynik, CASE WHEN wynik = oczekiwane THEN 'OK' ELSE 'BLAD' END AS status
FROM testy;
