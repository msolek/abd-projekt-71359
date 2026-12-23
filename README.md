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

W `wyniki/` pozostają wcześniejsze dowody z 15.12.2026. [Przebieg GitHub Actions z 23.12.2026](https://github.com/msolek/abd-projekt-71359/actions/runs/51309218910) zakończył się sukcesem: 3/3 scenariusze i 8/8 testów asercji PITR. Raport, logi i zrzuty są w [`wyniki/ci/51309218910/`](wyniki/ci/51309218910/raport.md).
