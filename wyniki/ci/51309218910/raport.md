# Wynik GitHub Actions, 23.12.2026

[Przebieg #2](https://github.com/msolek/abd-projekt-71359/actions/runs/51309218910) zakończył się statusem `success`.
Testowany commit: [`820b635271b2bb6e39030c823c51ee56077a4908`](https://github.com/msolek/abd-projekt-71359/commit/820b635271b2bb6e39030c823c51ee56077a4908).
Zadanie `odtwarzanie` wykonało się na GitHub-hosted Ubuntu 24.04, z PostgreSQL 17.12 w kontenerach.
Cały przebieg trwał 1 min 36 s, a zadanie 1 min 33 s.

## Wyniki

| Sprawdzenie | Wynik | Dowód |
|---|---|---|
| S1: odtworzenie usuniętej tabeli | Zgodne odciski 11 obiektów, 27 739 recept, 11/11 kontroli spójności i 24/24 testów SQL | `s1_usuniecie_tabeli.log`, `s1_przed.txt`, `s1_po.txt` |
| S2: PITR i naprawa głównej bazy | Przywrócono 5044/5044 wizyt bez zmian, zachowano 5 nowych wizyt, brak konfliktów | `s2_pitr.log` |
| S2: osobna odtworzona instancja | Zgodne odciski 11 obiektów, 11/11 kontroli spójności | `s2_przed.txt`, `s2_pitr.txt`, `s2_pitr.log` |
| S3: utrata danych, WAL i kopii lokalnych | Odtworzono z magazynu S3, zgodne odciski 11 obiektów, 60 080 wizyt, 11/11 kontroli spójności i 24/24 testów SQL | `s3_utrata_serwera.log`, `s3_przed.txt`, `s3_po.txt` |
| Testy regresyjne asercji PITR | 8/8, także przypadki brakujących lub zmienionych wierszy i utraty nowych wizyt | `testy_pitr.txt` |
| Cały zestaw scenariuszy | 3/3 OK | `podsumowanie.txt` |

Główna baza po naprawie S2 także przeszła 11/11 kontroli spójności.
S2 sprawdza wszystkie kolumny naprawionych i nowych wizyt przez asercje SQL, nie tylko liczbę wierszy i MD5.

## Czas odzyskiwania

| Pomiar | Czas |
|---|---|
| S1: odtworzenie tabeli, licznik całych sekund | 0 s |
| S2: odtworzenie osobnej instancji PITR | 2 s |
| S2: od błędnego DELETE do zweryfikowanej naprawy | 5 s |
| S3: procedura odtwarzania po usunięciu zasobów | 2 s |
| S3: od początku awarii do gotowości bazy | 13 s |
| S3: od początku awarii do zakończenia weryfikacji | 15 s |

Wynik 0 s w S1 oznacza rozdzielczość licznika, nie zerowy czas operacji.
S3 przed awarią wymusza archiwizację i wysłanie WAL. Zgodność wszystkich danych dotyczy tej kontrolowanej próby.
SeaweedFS działa na tym samym hoście co PostgreSQL. Próba nie potwierdza odporności na utratę całego hosta ani RPO=0 dla dowolnej chwili awarii.

## Dowody i zrzuty

`run.json` zawiera wynik i kroki zadania odczytane przez API GitHub.
`ci.txt` pochodzi z zadania CI i wskazuje testowany commit.
`artifacts.json` identyfikuje pobrany artefakt `wyniki-odtwarzania` o ID `17651662818`.
Jego digest to `sha256:eaa4765c44310aa4eaabe132a61504465c50ed3f719fad53359d0f8a2b3eed39`.
Pobrane pliki pozostały bez zmian. Wyniki z 15.12.2026 zachowano oddzielnie, w nadrzędnym katalogu `wyniki/`.

Zrzuty przedstawiają rzeczywiste strony GitHub Actions. `screenshots.json` zawiera ich źródła, czas wykonania i sumy SHA-256.
Widok bez logowania pokazuje status i kroki. Pełne wyniki testów znajdują się w dołączonych logach.

![Podsumowanie udanego przebiegu i artefakt](ci-podsumowanie.png)

![Zakończone kroki zadania odtwarzania](ci-kroki.png)
