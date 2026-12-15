-- Schemat bazy danych przychodni
-- Tabele: pacjenci, lekarze, wizyty, recepty, audyt

CREATE TABLE pacjenci (
    id          SERIAL PRIMARY KEY,
    imie        VARCHAR(50)  NOT NULL,
    nazwisko    VARCHAR(80)  NOT NULL,
    pesel       CHAR(11)     NOT NULL UNIQUE CHECK (pesel ~ '^[0-9]{11}$'),
    telefon     VARCHAR(15),
    email       VARCHAR(120),
    utworzono   TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE TABLE lekarze (
    id              SERIAL PRIMARY KEY,
    imie            VARCHAR(50) NOT NULL,
    nazwisko        VARCHAR(80) NOT NULL,
    specjalizacja   VARCHAR(80) NOT NULL,
    login_db        NAME UNIQUE          -- rola PostgreSQL lekarza (dla RLS)
);

CREATE TABLE wizyty (
    id          SERIAL PRIMARY KEY,
    pacjent_id  INT          NOT NULL REFERENCES pacjenci(id),
    lekarz_id   INT          NOT NULL REFERENCES lekarze(id),
    termin      TIMESTAMPTZ  NOT NULL,
    status      VARCHAR(12)  NOT NULL DEFAULT 'zaplanowana'
                CHECK (status IN ('zaplanowana', 'zakonczona', 'odwolana')),
    opis        TEXT
);

CREATE TABLE recepty (
    id                  SERIAL PRIMARY KEY,
    wizyta_id           INT          NOT NULL REFERENCES wizyty(id),
    lek                 VARCHAR(100) NOT NULL,
    dawkowanie          VARCHAR(100) NOT NULL,
    data_wystawienia    DATE         NOT NULL DEFAULT current_date
);

CREATE TABLE audyt (
    id          BIGSERIAL PRIMARY KEY,
    tabela      NAME         NOT NULL,
    operacja    VARCHAR(6)   NOT NULL,
    kto         NAME         NOT NULL DEFAULT current_user,
    kiedy       TIMESTAMPTZ  NOT NULL DEFAULT now(),
    stare       JSONB,
    nowe        JSONB
);

-- Indeksy
-- jeden lekarz nie może mieć dwóch aktywnych wizyt w tym samym terminie
CREATE UNIQUE INDEX wizyty_lekarz_termin_uq
    ON wizyty (lekarz_id, termin) WHERE status <> 'odwolana';
CREATE INDEX wizyty_pacjent_idx ON wizyty (pacjent_id);
CREATE INDEX recepty_wizyta_idx ON recepty (wizyta_id);
CREATE INDEX audyt_kiedy_idx    ON audyt (kiedy);
