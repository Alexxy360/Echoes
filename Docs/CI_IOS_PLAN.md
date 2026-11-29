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

## Adnotacje błędów — przygotowanie podczas trwającego #137

Pełny log poprzedniego failure nadal wymaga zalogowania. Niezależnie przygotowano wbudowany GitHub problem matcher: rozpoznaje linie `plik.swift:wiersz:kolumna: error:` oraz nazwę metody z klasycznej linii XCTest `Test Case … failed`. Rejestracja przed modułami/Release/UI, bez dodatkowej akcji, tokenu, uprawnień lub przechowywania artefaktów. Może wskazać pierwszy konkretny błąd w publicznej adnotacji następnego przebiegu. Nie zmienia testów, retry, timeoutów ani statusów; nie odtwarza historycznych logów.

Rzeczywisty celowy błąd typecheck jednego izolowanego pliku Swift (poza produktem) potwierdził grupy plik/wiersz/kolumna/komunikat. ECMAScript RegExp sprawdzono także na syntetycznych liniach XCTest i negatywnych liniach passed/warning/ogólnego exit1. To walidacja formatu, nie odczyt pierwotnego błędu UI2. Limity GitHub ograniczają liczbę adnotacji na krok — nie jest to pełne archiwum wszystkich awarii. [Dowody przygotowania](evidence/ci-xcode-error-annotations.json), [oficjalna specyfikacja](https://github.com/actions/toolkit/blob/main/docs/problem-matchers.md).

Nie publikować tej dodatkowej zmiany w czasie bieżącego #137, żeby concurrency nie przerwało odbioru siedmiu grup. Najpierw odebrać jego wynik i zachować diagnozę; późniejszy spójny checkpoint może włączyć adnotacje wraz z potrzebną poprawką.

Uzupełniono również przygotowaną diagnostykę o model i runtime **rzeczywiście wybranego** symulatora w GITHUB_STEP_SUMMARY; wybór nie zmienia się, identyfikator urządzenia nie jest publikowany.9/9 kontraktów skryptu, w tym zapis metadanych. Jednostkowe wywołania nie zapisują syntetycznych metadanych w podsumowaniu prawdziwego joba. Niedostępność pliku summary nie blokuje testów. Źródło: [job summary](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands#adding-a-job-summary). Kontrola istniejącego helpera osxkeychain dla właściciela GitHub zakończyła się błędem -50; żadnego poświadczenia nie wydrukowano/przekazano, nowego tokenu nie utworzono. Pełny log nadal wymaga zwykłego logowania użytkownika.

## Wynik siedmiu grup i następny krok — 29 listopada

[Przebieg #137](https://github.com/Alexxy360/Echoes/actions/runs/46208855445), commit `d7efe9a`, jest terminalny i **niezaliczony**. Backend, moduły Swift, Release, UI0 i UI2 success. UI3/4/5/6 failure/exit1 bez publicznej asercji. UI1 cancelled z literalną adnotacją przekroczenia35m; końcowy ios failure. Powiadomienie dostawcy o kolejce macOS arm64 nie dowodzi przyczyny błędów testów. Nie znamy jeszcze metody/assertion ani rzeczywiście użytego runtime. [Rzeczywiste metadane i adnotacje](evidence/ci-ios-refined-remote-result.json).

Po zakończeniu wszystkich11zadań można opublikować przygotowane adnotacje i wybrany model/runtime w summary. To konkretny następny kanał diagnozy, nie stwierdzenie naprawy. Nie zmieniamy teraz fixture, lease90s, produkcyjnych terminów, testów lub timeoutów na podstawie hipotezy. Pierwszy konkretny komunikat z nowego przebiegu lub pełny log po zwykłym logowaniu GitHub wyznaczy poprawkę. Nie zwiększono kosztów/uprawnień; fizyczna próba konta i jej deadline zachowane.

## Podpis symulatora i potwierdzony błąd Keychain — 29 listopada

Przebieg#138/94cac01 jest terminalny: backend/moduły/Release/UI0/UI2/UI3/UI4 success, UI5/UI6failure, UI1timeout35min, wymagany iosfailure. Wbudowany matcher zadziałał: wskazał dokładne asercje Keychain zgłoszeń zdjęć oraz pozostałe metody edytora/moderacji. Podsumowanie środowiska nie było dostępne w publicznym API lub widoku niezalogowanym; pełny log nadal wymaga logowania, bez nowego tokenu.

Te same3metody Keychain uruchomiono na nowym, czystym iPhone17Pro/iOS26.1Simulator. Przy `CODE_SIGNING_ALLOWED=NO`:3testy/8błędów, identyczne fazy prepare/recover/cleanup. Filtrowany securityd podał−34018 i brak application-identifier/keychain-access-groups. Nie przypisujemy tego wszystkim pozostałym błędom UI.

Powtórzenie na tym samym symulatorze z `CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-`:3/3pass,0błędów,45,9s. Podpis ad hoc i application-identifier w `Echoes.app-Simulated.xcent` potwierdzone. Zwykłe `codesign -d --entitlements` symulatora pokazuje pusty app.xcent; nie jest dowodem braku simulated entitlements. Żadnych certyfikatów/profili/kont Apple, `-allowProvisioningUpdates`, zmian API Keychain lub fizycznego telefonu. [Proces entitlements Apple](https://developer.apple.com/library/archive/technotes/tn2415/_index.html).

Skrypt CI ma teraz unsigned Release i podpis ad hoc wyłącznie UI Simulator. Dodano publiczną adnotację rzeczywiście wybranego modelu/runtime z CLI, z poprawnym escape; importowane kontrakty nie publikują fikcyjnego środowiska.10/10 kontraktów. Nie zmieniono104metod/7grup/timeoutów/retry/lease lub produkcyjnych zegarów. Dwie pozostałe niezaliczone klasy są sprawdzane lokalnie, bez deklaracji ich naprawy. Po osobnym commicie optymalizacji SQL można wypchnąć ten spójny etap i sprawdzić rzeczywisty nowy CI. Nie przerywamy#138: wszystkie11zadań już się zakończyły. [Dowody](evidence/ci-keychain-signing-correction.json).

## Widoczność treści — dwie odtworzone przyczyny, 29 listopada

Na tym samym świeżym symulatorze, po podpisaniu ad hoc, pełne dwie klasy dały 29 z 31 metod poprawnych. Nie zaliczamy całej serii: edytor ma jeden błąd XCTest przy pytaniu o punkt aktywacji nieinteraktywnego tekstu, a odrzucenie zgłoszenia zdjęcia sześć następczych asercji w jednej metodzie. To nie siedem niezależnych usterek. Długie materiały przy największym tekście przeszły w 73,1 s; bez dowodu nie wydłużamy terminu ważności 90 s.

Plan naprawy i odbioru:

1. W `status` edytora zastąpić wymaganie punktu do stuknięcia kontrolą całej ramki tekstu wewnątrz widocznego formularza. Zachować sprawdzenie treści komunikatu i przewinięcie.
2. W potwierdzeniu zdjęcia opisać istniejący stały panel przycisków jako grupę dostępności. Test ma wyznaczać granicę treści z górnej krawędzi całego panelu, wraz z paddingiem, zamiast ze stopki fixture lub samego przycisku. Przy dużym tekście przyciski nadal należą do przewijanej treści. Zachować wymaganie obejrzenia zdjęcia i końca opisu, oddzielne potwierdzenie oraz produkcyjną blokadę decyzji.
3. Powtórzyć obie nieudane metody oraz kontrolne ukrycie i długi materiał AX XXXL. Dopiero rzeczywiste wyniki po zmianie pozwalają przyjąć poprawki. Zdalny odbiór pozostaje osobny.

Odtworzona geometria błędu zdjęcia: dolna krawędź przewijanej treści 649 pt, koniec opisu 658–672,3 pt, pierwszy przycisk od 673 pt, stopka fixture od 809,7 pt. Stary test uznał zasłonięty koniec za widoczny. Aplikacja prawidłowo pozostawiła przycisk nieaktywny; nie zmieniamy tej reguły.

Równolegle trwa #139 / `43b2f32`. Adnotacja rzeczywiście potwierdziła iPhone 17 Pro / iOS 26.4 na GitHub, więc lokalne 26.1 nie zastępuje odbioru tego środowiska. Nowy błąd `GatewayReportReviewUITests:241` dotyczy oczekiwania stanu po decyzji, przed testowanym przejściem w tło; przyczyna nadal nieustalona. Nie przypisujemy go podpisywaniu ani samemu przejściu w tło. Nie zmieniono telefonu, aktywnego hostingu, terminów lub dostępu do danych.

Wynik lokalnego odbioru: wszystkie cztery wybrane metody przeszły, bez błędów (73,327 / 22,954 / 27,069 / 73,694 s; 212,3 s całego wywołania). Pełnych klas po zmianie nie powtarzano. Kontrakty skryptu 10 z 10, nadal wszystkie 104 metody. [Dowód obu przyczyn i wyniku po zmianie](evidence/ci-ui-visible-content-correction.json). Bieżący #139 nie zawiera tych poprawek. UI6 zakończył się odrębnymi błędami `avatar.report.next`; nie wnioskujemy z samego braku adnotacji Keychain, że wszystkie jego testy przeszły.


## Trzy błędy zdalne nieodtworzone lokalnie — 29 listopada

Bieżące #139 zawiodło w dwóch metodach zgłaszania zdjęcia (`avatar.report.next`, linie 43–44) i oczekiwaniu stanu zgłoszenia wiadomości (linia 241). Dokładnie te trzy metody na tym samym świeżym lokalnym symulatorze przeszły bez zmiany kroków: 38,548 / 38,719 / 41,265 s; całe wywołanie 130,9 s. To dowód różnicy wyników, bez ustalonej przyczyny. Nie uznajemy błędów zdalnych za rozwiązane.

Następny krok to ograniczony komunikat **wyłącznie przy błędzie**: czas od uruchomienia, istnienie, aktywność, ramka i do 160 znaków etykiety powiązanych elementów syntetycznego ekranu. Nowe linie są escapowane, żeby dane pozostały w jednej publicznej adnotacji. Nie zmieniać kroków, ważności materiału, progów, retry lub scenariuszy na podstawie hipotezy. Przed commit sprawdzić kompilację i te trzy metody; potem zachować końcowy wynik #139 i wykonać zwykły push przygotowanych commitów. [Dowód](evidence/ci-specific-ui-failure-context.json).


Po odebraniu adnotacji grup UI1 i UI5 w #139 rozszerzono ten sam komunikat wyłącznie na konkretne błędy edytora (brak zatwierdzonego obrazu) i panelu zdjęć (brak materiału/nawigacji). Wspólny helper jest tylko w target UI testów; nie zmienia projektu ani produktu. Zniknięcie ekranu powoduje jawny XCTFail z kontekstem przed pobraniem nieistniejącej ramki; obecny obraz nadal musi spełnić oryginalne asercje widoczności. Nie uznajemy tej diagnostyki za naprawę błędów zdalnych.

Weryfikacja: trzy pierwsze metody po pierwotnej zmianie komunikatów ponownie 3 z 3 poprawne (133,8 s). Po rozszerzeniu i wspólnym helperze cztery pozostałe metody z adnotacji 4 z 4 poprawne (271,2 s), unsigned Release BUILD SUCCEEDED (31,2 s), strict swift-format nowego pliku poprawny. Wszystkie 15 klas / 104 metody zachowane, bez retry, zmian TTL lub progów. Lokalny iOS 26.1 nadal nie zastępuje zdalnego 26.4. Ostatnia grupa #139 jeszcze trwa; commit/push następują zgodnie z kolejnością zachowania jego wyniku.
