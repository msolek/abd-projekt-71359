-- Role, uprawnienia i zabezpieczenie na poziomie wierszy (RLS)
-- Hasła są przykładowe (środowisko laboratoryjne).

-- 1. Role grupowe (bez logowania)
CREATE ROLE rejestracja NOLOGIN;
CREATE ROLE lekarz      NOLOGIN;
CREATE ROLE kierownik   NOLOGIN;
CREATE ROLE audytor     NOLOGIN;

-- 2. Użytkownicy
CREATE ROLE anna_rej      LOGIN PASSWORD 'anna'   IN ROLE rejestracja;
CREATE ROLE praktykant    LOGIN PASSWORD 'prakt'  IN ROLE rejestracja VALID UNTIL '2027-01-31';
CREATE ROLE dr_kowalski   LOGIN PASSWORD 'kowal'  IN ROLE lekarz;
CREATE ROLE dr_nowak      LOGIN PASSWORD 'nowak'  IN ROLE lekarz;
CREATE ROLE jan_kierownik LOGIN PASSWORD 'jan'    IN ROLE kierownik;
CREATE ROLE ewa_audytor   LOGIN PASSWORD 'ewa'    IN ROLE audytor VALID UNTIL '2027-06-30';

-- kierownik może przyjmować nowe osoby do rejestracji,
-- ale sam nie korzysta z jej uprawnień (PostgreSQL 16+)
GRANT rejestracja TO jan_kierownik WITH ADMIN OPTION, INHERIT FALSE, SET FALSE;

-- 3. Konto techniczne do kopii zapasowych:
-- replikacja (pg_basebackup), odczyt wszystkich danych (pg_dump)
-- i pomijanie RLS (pg_dump nie wykona kopii tabel z RLS bez BYPASSRLS)
CREATE ROLE backup_user LOGIN REPLICATION BYPASSRLS PASSWORD 'backup';
GRANT pg_read_all_data TO backup_user;

-- 4. Dostęp do bazy i schematu
REVOKE ALL ON DATABASE przychodnia FROM PUBLIC;
GRANT CONNECT ON DATABASE przychodnia TO rejestracja, lekarz, kierownik, audytor, backup_user;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO rejestracja, lekarz, kierownik, audytor;

-- 5. Rejestracja: dane kontaktowe pacjentów (bez numeru PESEL) i umawianie wizyt
GRANT SELECT (id, imie, nazwisko, telefon, email)        ON pacjenci TO rejestracja;
GRANT INSERT (imie, nazwisko, pesel, telefon, email)     ON pacjenci TO rejestracja;
GRANT UPDATE (telefon, email)                            ON pacjenci TO rejestracja;
GRANT SELECT                                             ON lekarze  TO rejestracja;
GRANT SELECT, INSERT                                     ON wizyty   TO rejestracja;
GRANT UPDATE (termin, status, opis)                      ON wizyty   TO rejestracja;
GRANT USAGE ON SEQUENCE pacjenci_id_seq, wizyty_id_seq TO rejestracja;

-- 6. Lekarz: pełne dane pacjentów, własne wizyty i recepty
GRANT SELECT                  ON pacjenci, lekarze TO lekarz;
GRANT SELECT                  ON wizyty            TO lekarz;
GRANT UPDATE (status, opis)   ON wizyty            TO lekarz;
GRANT SELECT, INSERT          ON recepty           TO lekarz;
GRANT USAGE ON SEQUENCE recepty_id_seq TO lekarz;

-- 7. Kierownik: zarządzanie danymi, wgląd w recepty i audyt
GRANT SELECT, INSERT, UPDATE, DELETE ON pacjenci, lekarze, wizyty TO kierownik;
GRANT SELECT                         ON recepty, audyt           TO kierownik;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO kierownik;

-- 8. Audytor: tylko dziennik zmian
GRANT SELECT ON audyt TO audytor;

-- 9. RLS - lekarz widzi wyłącznie swoje wizyty i recepty
-- (funkcja bez SECURITY DEFINER - current_user musi oznaczać zalogowanego lekarza)
CREATE OR REPLACE FUNCTION moj_lekarz_id()
RETURNS INT
LANGUAGE sql STABLE
SET search_path = public
AS $$ SELECT id FROM lekarze WHERE login_db = current_user $$;

ALTER TABLE wizyty  ENABLE ROW LEVEL SECURITY;
ALTER TABLE recepty ENABLE ROW LEVEL SECURITY;

CREATE POLICY wizyty_personel ON wizyty FOR ALL TO rejestracja, kierownik
    USING (true) WITH CHECK (true);
CREATE POLICY wizyty_lekarz_odczyt ON wizyty FOR SELECT TO lekarz
    USING (lekarz_id = moj_lekarz_id());
CREATE POLICY wizyty_lekarz_zmiana ON wizyty FOR UPDATE TO lekarz
    USING (lekarz_id = moj_lekarz_id()) WITH CHECK (lekarz_id = moj_lekarz_id());

CREATE POLICY recepty_lekarz ON recepty FOR ALL TO lekarz
    USING (EXISTS (SELECT 1 FROM wizyty w
                   WHERE w.id = wizyta_id AND w.lekarz_id = moj_lekarz_id()))
    WITH CHECK (EXISTS (SELECT 1 FROM wizyty w
                   WHERE w.id = wizyta_id AND w.lekarz_id = moj_lekarz_id()));
CREATE POLICY recepty_kierownik ON recepty FOR SELECT TO kierownik
    USING (true);
