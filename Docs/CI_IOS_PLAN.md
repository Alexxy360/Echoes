# Usunięcie potwierdzonego timeoutu CI iOS

28 listopada 2026, baza `7eeb18c`. To praca niezależna od trwającej próby sesji. Nie zmienia usług, danych ani aplikacji zainstalowanej na iPhonie.

## Problem i plan

Przebieg GitHub Actions [#133](https://github.com/Alexxy360/Echoes/actions/runs/46166103843) zakończył backend poprawnie. iOS przekroczył 35 minut: moduły Swift i preflight przeszły, a przerwany został krok `python3 scripts/ci-ios.py`, łączący Release i cały seryjny UI. Publiczne metadane nie wskazują, który test/kompilacja trwały najdłużej; pełne logi wymagają zalogowania. Nie przypisujemy winy pojedynczemu testowi bez dowodu.

1. Zachować domyślne lokalne uruchomienie skryptu (Release + pełny UI). Dodać osobny tryb Release i UI.
2. Rozdzielić CI na moduły/preflight, Release i cztery grupy UI. Każda klasa ma wystąpić dokładnie raz; brak lub duplikat zatrzymuje wykonanie. Nie usuwać testów ani nie dodawać retry.
3. Zachować końcowy check `ios`, który wymaga sukcesu wszystkich nowych zadań, także przy failure/cancel/skip. Anulować zdezaktualizowane przebiegi tego samego ref. Zachować read-only uprawnienia i standardowe runnery publicznego repozytorium, bez nowych artefaktów/cache/płatnych usług.
4. Sprawdzić reguły podziału i wywołania lokalnie, wykonać Release i reprezentatywną pełną grupę UI w zatwierdzonym symulatorze. Udokumentować wyniki i push, a potem odczytać rzeczywisty wynik nowego CI. Sam poprawny YAML lub lokalny test nie oznacza zaliczenia GitHub.

Źródła: [składnia workflow](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax), [matrix](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/run-job-variations), [standardowe runnery publicznych repozytoriów](https://docs.github.com/en/billing/concepts/product-billing/github-actions). Repozytorium publiczne potwierdzono odczytem GitHub API. Limit 35 minut nie zostaje podniesiony jako zamiennik podziału.

## Wdrożone lokalnie

Skrypt ma osobne tryby `--mode release` i `--mode ui --shard 0..3`; wywołanie bez parametrów zachowuje Release i pełny UI. Release nie odpytuje ani nie uruchamia symulatora. Cztery grupy zawierają 15 klas i 104 metody (26/24/26/28); każda klasa jest w jednej grupie. Walidacja zatrzymuje brak, duplikat lub nową nieprzypisaną klasę przed uruchomieniem testów. Całe klasy zachowują scenariusze restartu/Keychain; nie zmieniono źródeł testów ani nie dodano retry.

Workflow rozdziela moduły/preflight, Release i cztery zadania UI. Ich sukces jest obowiązkowy dla zachowanego checka `ios`, uruchamianego również po błędzie/pominięciu części. Sprawdzono 64 kombinacje success/failure/cancelled/skipped; tylko trzy sukcesy są akceptowane. Matrix nie przerywa pozostałych grup po pierwszej awarii. Zdezaktualizowane przebiegi tego samego ref są anulowane; pozostałe gałęzie nie współdzielą tej blokady. Jedna metoda UI ma limit 180 s, zadania Release/UI zachowują limit 35 min. Standardowe runnery, uprawnienie contents:read, bez uploadu artefaktów/cache lub sekretów.

Weryfikacja: 8/8 testów kontraktu skryptu; błędne połączenie Release+shard daje CLI exit2 bez IO. YAML poprawnie odczytany. Lokalny unsigned Release BUILD SUCCEEDED w69,5s. Grupa UI0: **26/26**, 0 błędów, tylko pięć przypisanych klas; 384,144 s testów / 420,7 s całego trybu, iPhone 17 Pro / iOS 26.1 Simulator. [Dowody](evidence/ci-ios-sharding.json). Nowa wersja nie została jeszcze zaliczona przez GitHub; poprzednie sukcesy backendu i modułów Swift nie zastępują tego wyniku.

## Wynik GitHub i korekta planu — 29 listopada

[Przebieg #136](https://github.com/Alexxy360/Echoes/actions/runs/46182129382), commit `167551a`: backend, Release, moduły Swift i grupa UI0 przeszły. UI1/UI3 ponownie przekroczyły 35 minut; UI2 zakończyła się błędem (nie timeoutem zadania), a końcowy check prawidłowo odmówił sukcesu. Nie uznajemy całej poprawki CI za odebraną. Publiczne adnotacje nie podają konkretnego testu, więc do rozpoznania UI2 potrzebny jest pełny log wymagający zwykłego logowania GitHub; bez tworzenia tokenu.

Następny krok: zachować już potwierdzoną UI0, rozdzielić pozostałe ciężkie klasy na sześć mniejszych grup. Łącznie siedem grup o liczbach metod 26/16/8/12/14/15/13, nadal wszystkie 104 metody i 15 klas dokładnie raz. Bez zwiększania limitu, usuwania testów, retry lub zmiany aplikacji na telefonie. Błąd UI2 pozostaje do rozpoznania z logu; samo rozdrobnienie nie jest jego naprawą. Lokalny przebieg obu wydzielonych klas daje jednak12/12 (328,4s) i14/14 (360,5s). Na tej nowej podstawie korygujemy wcześniejszą kolejność: można opublikować niezależny podział długich zadań, zachowując błąd jako otwarty i wymagany czerwony check przy każdej awarii. Następny przebieg ma sprawdzić nowe granice czasu i wskazać dokładniejszą klasę błędu; nie jest ponowieniem niezmienionego układu ani zaliczeniem pierwotnego failure. Nie zwiększono limitów bezpieczeństwa/timeoutów ani nie zmieniono fixture lub produkcyjnych terminów. [Dowody korekty](evidence/ci-ios-sharding-refinement.json).
