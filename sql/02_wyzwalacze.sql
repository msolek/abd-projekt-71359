-- Wyzwalacze: audyt zmian oraz kontrola poprawności wizyt

-- 1. Audyt - zapis każdej zmiany w tabelach biznesowych.
-- SECURITY DEFINER: użytkownicy nie mają prawa INSERT do tabeli audyt,
-- a mimo to ich zmiany są w niej zapisywane.
CREATE OR REPLACE FUNCTION zapisz_audyt()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO audyt (tabela, operacja, kto, stare, nowe)
    VALUES (
        TG_TABLE_NAME,
        TG_OP,
        session_user,
        CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN to_jsonb(OLD) END,
        CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN to_jsonb(NEW) END
    );
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_audyt_pacjenci AFTER INSERT OR UPDATE OR DELETE ON pacjenci
    FOR EACH ROW EXECUTE FUNCTION zapisz_audyt();
CREATE TRIGGER trg_audyt_lekarze  AFTER INSERT OR UPDATE OR DELETE ON lekarze
    FOR EACH ROW EXECUTE FUNCTION zapisz_audyt();
CREATE TRIGGER trg_audyt_wizyty   AFTER INSERT OR UPDATE OR DELETE ON wizyty
    FOR EACH ROW EXECUTE FUNCTION zapisz_audyt();
CREATE TRIGGER trg_audyt_recepty  AFTER INSERT OR UPDATE OR DELETE ON recepty
    FOR EACH ROW EXECUTE FUNCTION zapisz_audyt();

-- 2. Kontrola nowej wizyty: nie w przeszłości i w godzinach pracy (8:00-18:00)
CREATE OR REPLACE FUNCTION sprawdz_wizyte()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status = 'zaplanowana' THEN
        IF NEW.termin < now() THEN
            RAISE EXCEPTION 'Nie można zaplanować wizyty w przeszłości (%)', NEW.termin;
        END IF;
        IF extract(hour FROM NEW.termin) NOT BETWEEN 8 AND 17 THEN
            RAISE EXCEPTION 'Wizyta poza godzinami pracy przychodni (%)', NEW.termin;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_sprawdz_wizyte BEFORE INSERT OR UPDATE OF termin, status ON wizyty
    FOR EACH ROW EXECUTE FUNCTION sprawdz_wizyte();

-- 3. Recepta może być wystawiona tylko do wizyty, która nie została odwołana
CREATE OR REPLACE FUNCTION sprawdz_recepte()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF (SELECT status FROM wizyty WHERE id = NEW.wizyta_id) = 'odwolana' THEN
        RAISE EXCEPTION 'Nie można wystawić recepty do odwołanej wizyty %', NEW.wizyta_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_sprawdz_recepte BEFORE INSERT ON recepty
    FOR EACH ROW EXECUTE FUNCTION sprawdz_recepte();
