-- Dane przykładowe: 20 lekarzy, 2000 pacjentów, 60 000 wizyt, ok. 30 000 recept.
-- Wyzwalacze są wyłączone na czas ładowania (session_replication_role = replica),
-- aby historyczne wizyty nie były odrzucane i nie trafiały do audytu.

SET session_replication_role = replica;
SELECT setseed(0.42) \g /dev/null

INSERT INTO lekarze (imie, nazwisko, specjalizacja, login_db) VALUES
    ('Adam',      'Kowalski',   'internista',   'dr_kowalski'),
    ('Barbara',   'Nowak',      'pediatra',     'dr_nowak');

INSERT INTO lekarze (imie, nazwisko, specjalizacja)
SELECT (ARRAY['Piotr','Ewa','Marek','Katarzyna','Tomasz','Agnieszka'])[1 + i % 6],
       'Lekarz' || i,
       (ARRAY['internista','kardiolog','dermatolog','okulista','pediatra','laryngolog'])[1 + i % 6]
FROM generate_series(3, 20) i;

INSERT INTO pacjenci (imie, nazwisko, pesel, telefon, email)
SELECT (ARRAY['Jan','Anna','Piotr','Maria','Paweł','Zofia','Michał','Ewa'])[1 + i % 8],
       'Pacjent' || i,
       lpad((80010100000 + i * 7919)::text, 11, '0'),
       '+48 5' || lpad((i * 37 % 100000000)::text, 8, '0'),
       'pacjent' || i || '@poczta.pl'
FROM generate_series(1, 2000) i;

-- Wizyty: 20 lekarzy, 20 terminów dziennie co 30 minut (8:00-17:30), dni robocze.
-- Numer n wyznacza lekarza (n % 20), dzień (k / 20) i godzinę (k % 20), gdzie k = n / 20,
-- więc żaden lekarz nie ma dwóch wizyt w tym samym terminie.

-- 55 000 wizyt historycznych (od poniedziałku 1.01.2024)
INSERT INTO wizyty (pacjent_id, lekarz_id, termin, status, opis)
SELECT 1 + (random() * 1999)::int,
       1 + n % 20,
       (date '2024-01-01' + (n / 400 / 5) * 7 + (n / 400 % 5))
           + time '08:00' + (n / 20 % 20) * interval '30 minutes',
       CASE WHEN random() < 0.08 THEN 'odwolana' ELSE 'zakonczona' END,
       'Wizyta nr ' || n
FROM generate_series(0, 54999) n;

-- 5 000 wizyt zaplanowanych (od najbliższego poniedziałku)
INSERT INTO wizyty (pacjent_id, lekarz_id, termin, status, opis)
SELECT 1 + (random() * 1999)::int,
       1 + n % 20,
       (date_trunc('week', current_date) + interval '7 days'
           + ((n / 400 / 5) * 7 + (n / 400 % 5)) * interval '1 day')
           + interval '8 hours' + (n / 20 % 20) * interval '30 minutes',
       'zaplanowana',
       'Wizyta planowana nr ' || n
FROM generate_series(0, 4999) n;

-- Recepty do około połowy zakończonych wizyt
INSERT INTO recepty (wizyta_id, lek, dawkowanie, data_wystawienia)
SELECT w.id,
       (ARRAY['Paracetamol 500 mg','Ibuprofen 400 mg','Amoksycylina 1 g','Metformina 850 mg',
              'Ramipril 5 mg','Atorwastatyna 20 mg','Witamina D 2000 j.m.'])[1 + w.id % 7],
       (ARRAY['1 tabl. 3x dziennie','1 tabl. 2x dziennie','1 tabl. rano','1 kaps. wieczorem'])[1 + w.id % 4],
       w.termin::date
FROM wizyty w
WHERE w.status = 'zakonczona' AND random() < 0.55;

RESET session_replication_role;
ANALYZE;
