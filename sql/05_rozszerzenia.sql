-- Rozszerzenia administracyjne
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;  -- statystyki zapytań
CREATE EXTENSION IF NOT EXISTS amcheck;             -- weryfikacja spójności indeksów i tabel
CREATE EXTENSION IF NOT EXISTS dblink;              -- kopiowanie danych z instancji odtworzonej (PITR)
