# Przychodnia – archiwizacja i odtwarzanie bazy PostgreSQL

Projekt z przedmiotu *Administracja systemami baz danych* (Maciej Sołek, 71359).

Baza danych przychodni (PostgreSQL 17) z rolami, RLS, wyzwalaczami audytu oraz
strategią kopii zapasowych i odtwarzania po awarii:

- kopia fizyczna `pg_basebackup` + ciągła archiwizacja WAL (PITR),
- kopia logiczna `pg_dump -Fc` + role (`pg_dumpall --roles-only`),
- kopia poza serwerem w S3 (SeaweedFS, `rclone`), harmonogram `ofelia`,
- weryfikacja odtworzenia: odcisk MD5 tabel, testy spójności (`amcheck`, FK, sekwencje), testy uprawnień.

## Uruchomienie

```bash
./scripts/init.sh            # kontenery + schemat + role + dane
./scripts/status.sh          # konfiguracja, archiwizacja WAL, kopie, S3
./scripts/test.sh            # testy SQL (role, RLS, wyzwalacze, transakcje)
docker compose exec backup /scripts/backup.sh base   # kopia fizyczna
docker compose exec backup /scripts/backup.sh dump   # kopia logiczna
docker compose exec offsite /scripts/offsite.sh push # wysłanie do S3
```

## Scenariusze awarii

| Skrypt | Awaria | Odtworzenie |
|---|---|---|
| `scenariusze/s1_usuniecie_tabeli.sh` | `DROP TABLE recepty` | `pg_restore -L` z kopii logicznej |
| `scenariusze/s2_pitr.sh` | `DELETE` z błędnym warunkiem | PITR na instancji `pg-restore` + przeniesienie wierszy (`dblink`) |
| `scenariusze/s3_utrata_serwera.sh` | utrata kontenera i wszystkich wolumenów | kopia fizyczna + WAL z S3 |

`./scripts/run_all.sh` wykonuje wszystko od zera (używany w GitHub Actions).

## Struktura

```
config/       postgresql.conf, restore.conf, pg_hba.conf, s3.json
sql/          01_schemat 02_wyzwalacze 03_role 04_dane 05_rozszerzenia
tests/        testy uprawnień i logiki (uruchamiane jako właściwi użytkownicy)
scripts/      init, backup, offsite, restore_base, verify, test, ruch, status, run_all
scenariusze/  s1, s2, s3
docs/         dokumentacja inżynierska (LaTeX)
```

Hasła w repozytorium są przykładowe (środowisko laboratoryjne); w produkcji należy
przekazać je przez plik `.env` / menedżer sekretów.
