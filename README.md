# Przychodnia (PostgreSQL 17)

[Repozytorium GitHub](https://github.com/msolek/abd-projekt-71359)

Projekt z przedmiotu Administracja systemami baz danych: kopie zapasowe, odtwarzanie po awarii oraz testy spójności i uprawnień.

## Uruchomienie

Wymagany Docker z Compose.

```bash
./scripts/init.sh
./scripts/test.sh
./scripts/status.sh
```

Pełny przebieg testów i trzech scenariuszy awarii: `./scripts/run_all.sh`.
Uwaga: usuwa wolumeny projektu i dotychczasowy katalog `wyniki/`. Uruchamiaj wyłącznie w środowisku laboratoryjnym.

Hasła są przykładowe. Magazyn S3 działa na tym samym hoście i symuluje kopię poza serwerem bazy.

W `wyniki/` są logi i odciski z 15.12.2026 oraz późniejszy wynik 8 testów asercji PITR. Logi scenariuszy nie potwierdzają ponownego przebiegu po ostatnich poprawkach.
