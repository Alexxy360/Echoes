# Usunięcie potwierdzonego timeoutu CI iOS

**Bieżący stan, 6 grudnia 2026:** [CI163 dla `9f38101`](evidence/ci-163-terminal-result.json) zakończony: backend, moduły i unsigned Release success; UI0 52/53, UI1 54/55, łącznie 106/108 bez pominięć. Obie grupy pracowały równolegle. Nowy raport xcresult podał rzeczywiste liczniki i oba błędy: niepełną wartość szkicu po błędzie wysyłania oraz timeout w scenariuszu zamknięcia/odzyskania moderacji zdjęcia. Nie potwierdzono zdalnych przyczyn. [Lokalnie doprecyzowano warunek wejścia szkicu i diagnostykę wywołania](evidence/ci-163-input-precondition-local-verification.json): dwa standardowe przypadki czatu 2/2 oraz osobna niezmieniona ścieżka zamknięcia 1/1. To nie pełny zielony CI ani deklaracja naprawienia aplikacji. Wymagany kolejny pełny przebieg; wszystkie 108 metod i limity zachowane. Poniżej historia i kontrakt raportowania.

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

Powtórzenie na tym samym symulatorze z `CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-`:3/3pass,0 błędów,45,9s. Podpis ad hoc i application-identifier w `Echoes.app-Simulated.xcent` potwierdzone. Zwykłe `codesign -d --entitlements` symulatora pokazuje pusty app.xcent; nie jest dowodem braku simulated entitlements. Żadnych certyfikatów/profili/kont Apple, `-allowProvisioningUpdates`, zmian API Keychain lub fizycznego telefonu. [Proces entitlements Apple](https://developer.apple.com/library/archive/technotes/tn2415/_index.html).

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

## Potwierdzone wygasanie zdjęcia w #140 — 29 listopada

Adnotacje UI6 mają teraz rzeczywisty stan: przy `avatar.report.next` po 67 s i `avatar.report.confirm` po 83 s widoczne jest `avatar.report.expired`, przycisk Dalej jest disabled, a odświeżenie enabled. Przy dużym tekście po 103 s potwierdzenie już nie istnieje i dostępne jest odświeżenie. Host chroni obraz rzeczywistym terminem 30 s; nie jest to nieznana przyczyna lub dowód, że aplikacja powinna przyjąć przeterminowane zgłoszenie.

Następny spójny krok:

1. Udostępnić istniejące jawne odświeżenie także podczas ważności zdjęcia w formularzu. Pozwala to po napisaniu powodu ponownie obejrzeć aktualny podgląd przed decyzją. Zachować dotychczasową akcję hosta, autoryzację, wyczyszczenie starego materiału i wymóg wyświetlenia nowego; żadnego automatycznego pobierania ani wysłania.
2. W scenariuszach pisania powodu wykonać jeden jawny odczyt przed wejściem w potwierdzenie. Sprawdzić zachowanie wpisanego powodu i faktyczne potwierdzenie wyświetlenia zdjęcia; po anulowaniu powtórzyć jawny wybór przed drugim potwierdzeniem. Nie dodawać pętli ponowień wysyłki. Test wygaśnięcia nadal ma czekać na prawdziwy termin i wymagać disabled przed odświeżeniem.
3. Sprawdzić całą siedmiometodową klasę zgłoszeń na istniejącym symulatorze, zbudować Release, zapisać wynik i dopiero potem po zakończeniu #140 wykonać spójny push. Inne błędy UI1/UI4/UI5 rozpatrywać według ich własnych adnotacji.

Nie wydłużać produkcyjnych 30 s ani nie zamrażać zegarów, żeby scenariusz przeszedł. To poprawa jawnej ścieżki użytkownika po dłuższym pisaniu, wykorzystana także przez test.


## Osobny odczyt przed potwierdzeniem — 29 listopada

#140 (`cb1ff48`) zakończył wszystkie 11 zadań. Backend, unit, Release oraz UI0/UI2 przeszły; UI1 przekroczył limit zadania, UI3/UI4/UI5/UI6 i agregat nie przeszły. Wynik zachowano przed następnym push. Nie uznajemy wcześniejszych lokalnych przejść za zaliczenie zdalnego iOS 26.4.

Dla formularza zgłaszania zdjęcia pierwszy pełny przebieg po dodaniu jawnego odświeżenia dał 6 z 7 metod poprawnych. Pozostała metoda przy największym tekście wróciła z potwierdzenia, a test próbował odczytać pole powodu poza widokiem. Odczyt poprzedzono przewinięciem. Trzy dotknięte metody ponownie przeszły (156,6 s samej klasy, 168,8 s wywołania), unsigned Release także (12,2 s). Nie opisujemy tego jako jednego pełnego przebiegu 7 z 7.

W moderacji zgłoszeń ekran materiału i oddzielne potwierdzenie korzystały z jednego 90-sekundowego odczytu; zdalny długi materiał zakończył się po 101 s z jawnym stanem wygaśnięcia. W edytorze autora jeden 30-sekundowy podgląd obejmował oba ekrany. Nowy jawny wybór decyzji/publikacji ponownie odczytuje materiał z istniejącego API, porównuje jego niezmienność i tworzy nowy uchwyt potwierdzenia. Nie wydłuża starego receipt, nie ponawia wysyłki i nie podejmuje decyzji. Niezmienione pozostają produkcyjne 30/90 s oraz kontrole serwera.

Porównanie zdjęcia obejmuje wersję, generację/cel i manifest; w zgłoszeniu także powód oraz hash serwera. Porównanie wiadomości obejmuje identyfikator, powód, autora, nazwę, tekst i daty, także gdy odpowiedź błędnie zachowuje stary hash serwera. Przez await przechodzą wyłącznie skróty i metadane, bez kopii pikseli lub tekstu w stanie widoku. Zmieniony materiał pozostaje do ponownego przeczytania w głównym ekranie, bez automatycznego otwarcia decyzji. Nowy uchwyt wymaga własnego wyświetlenia; poprzednie potwierdzenie widoczności nie wystarcza. Kontrola zmiany konta/ekranu/tła i anulowania nadal odrzuca spóźnione odpowiedzi.

Scenariusz syntetycznego wygaśnięcia zgłoszenia otrzymuje krótki 12-sekundowy receipt przy drugim odczycie, przeznaczonym do potwierdzenia. Pierwszy odczyt ma zwykłe 90 s. Wcześniej 12 s zużywało się już podczas docierania do pierwszych przycisków, zamiast testować wygaśnięcie otwartego potwierdzenia. Nie zmieniamy zegara ani długości receipt w aplikacji produkcyjnej.


W trakcie przeglądu oceny nowych zdjęć znaleziono też potwierdzenie wyświetlenia uruchamiane już przy utworzeniu widoku obrazu. Zastąpiono je warunkiem widoczności obrazu w przewijanym ekranie (ten sam próg 0,9 jak w podglądzie autora), aktywną sceną i aktualnym uchwytem. W testach obrazy jako elementy nieinteraktywne wymagają dodatniej, w pełni widocznej ramki, bez pytania o punkt do stuknięcia. Przyciski zachowują kontrolę hittable, sprawdzaną po odsłonięciu całej ramki. Helper edytora uwzględnia także ekran ustawień poprzedzający formularz.

Pełny pakiet EchoesCloudKit po zmianach: 851 testów raportowanych, 2 jawne pominięcia ochrony plików wymagające fizycznego iOS, 0 błędów (42,5 s wywołania). Pierwsza regresja 94 testów ujawniła starszy test potwierdzający nowy tekst bez jego odczytu; dodano odczyt materiału przed nowym ACK, zachowując odrzucenie starego uchwytu i wygasanie. Osiem nowych testów obejmuje 24 warianty: własne ACK nowego materiału, brak wysyłki przed nim, zmianę treści także przy niezmienionym hashu serwera, zmianę konta/ekranu, tło, anulowanie i błędną odpowiedź podglądu autora. Początkowe błędy kompilacji nowych asercji i niespójnej tożsamości lokalnego fixture poprawiono przed tym odbiorem; nie zaliczamy odrzuconych uruchomień.


Końcowy lokalny odbiór tego etapu: 6 wybranych metod moderacji zgłoszeń poprawnych (w tym oba rzeczywiste wygaśnięcia i oba długie materiały AX XXXL); po korekcie helpera 2 metody edytora poprawne; po poprawieniu zbyt dużego gestu wszystkie 3 metody oceny zdjęć ponownie poprawne, unsigned Release poprawny. Pierwszego wywołania 8 metod nie zaliczamy w całości: 2 błędy helpera odtworzono i poprawiono, zamiast wydłużać deadline lub ponawiać wysyłkę. Drugie wywołanie: 4 z 5 metod poprawne, ostatnia przechodziła naprzemiennie zbyt dużym gestem nad przyciskiem. Po ograniczeniu gestu powtórzono cały trzytestowy wybór panelu oceny, bez zmiany zegarów. Zachowano wszystkie 15 klas i 104 metody; kontrakty skryptu 10 z 10. [Dowód, rzeczywiste czasy i obrazy](evidence/ci-fresh-confirmation-content.json).


Sprawdzono zgodność dodatkowego odczytu z istniejącym serwerem: `reserve` zastępuje poprzedni receipt tego operatora. Dwa istniejące testy zastępowania/wygaśnięcia i limitu inspekcji przeszły na Node 22 (0,4 s, 0 skipów). Limit nadal wynosi 10 inspekcji zgłoszeń/operatora/min. Pełne obrazy autora mają wspólny istniejący limit 4 odczytów/konto/min; normalna publikacja zużywa dwa podglądy przed potwierdzeniem. Anulowanie i ponowny wybór zużywają dalsze odczyty, więc mogą wymagać odczekania. Limitów nie podniesiono; ten koszt i faktyczny hosting nadal podlegają R-06/R-07.


## #141 — menu paska i rzeczywiste 90 s wygaśnięcia

UI3 zakończył się błędami dwóch metod: przy zmianie konta helper próbował przewijać menu `topBarLeading` do zakresu treści, a scenariusz wygaśnięcia nadal tracił sztuczny 12-sekundowy receipt przed stuknięciem Zatwierdź na zdalnym iOS 26.4. To dwa konkretne powody, nie dowód ogólnej awarii logowania/CloudKit. Pozostały przebieg #141 jest zachowany do zakończenia.

Menu ma teraz osobne wyszukanie rzeczywistego przycisku w navigationBar; zachowano kontrole istnienia, enabled i hittable. Zwykłe akcje nadal wymagają odsłonięcia w przewijanej treści. Fixture oceny zdjęć zwraca teraz zwykłe 90 s także dla scenariusza wygaśnięcia, a ten czeka do 95 s na rzeczywiste zniknięcie potwierdzenia. Niezmieniony host nadal egzekwuje 90 s, metoda ma ten sam limit 180 s, brak zmiany zegara, retry lub pominięcia scenariusza. To dopasowanie testu do normalnej ważności, a nie wydłużenie produkcyjnego prawa odczytu.

Obie konkretne metody przeszły lokalnie: prawdziwe wygaśnięcie otwartego potwierdzenia oraz spóźniony materiał po zmianie konta z dwoma użyciami menu. Całe wywołanie 150,3 s; strict format obu plików poprawny. Nie powtarzano niezmienionego backendu/Release; zmiana dotyczy wyłącznie fixture Debug i UI testów. Pełny zdalny odbiór pozostaje otwarty. [Czasy, SHA i adnotacje](evidence/ci-review-toolbar-and-real-expiry-correction.json).


## Końcowy wynik #141 — 29 listopada

Przebieg `46267569210` / `0fd11d0` zakończył wszystkie11zadań:7success,3failure (UI3/UI6/aggregate),1cancelled (UI1 po35min). Backend, pakiet Swift, Release i UI0/UI2/UI4/UI5 przeszły. [Pełne zadania i adnotacje](evidence/ci-141-terminal-result.json). Nie restartowano ani nie anulowano przebiegu z powodu limitu samej obserwacji.

UI3 ma lokalny odbiór korekty menu paska i rzeczywistego90s wygaśnięcia w `b587b91`; nie jest to jeszcze wynik zdalny. UI6: zniknięcie snapshotu powodu w potwierdzeniu AX XXXL. UI1: konkretne awarie zgody/statusu/podglądu oraz przekroczenie35min; same adnotacje nie wyjaśniają wspólnej przyczyny. Nie zwiększono timeoutów lub produkcyjnych lease i nie usunięto metod. Następne zmiany należy zweryfikować na dotkniętych scenariuszach i kolejnym pełnym CI.


## 30 listopada — potwierdzenie zgłoszenia zdjęcia

Lokalnie naprawiono utratę nowego podglądu przez anulowane zadanie SwiftUI. Nowy test odtworzył problem przed poprawką; po niej host 21/21, CloudKit 856 raportowanych z 2 sprzętowymi skipami, konsumenckie UI 7/7 i unsigned Release poprawne. Największy tekst sprawdzono wizualnie. [Dowody](evidence/consumer-photo-confirmation-and-cancelled-render.json). Testy UI nadal używają rzeczywistych komponentów i syntetycznego providera/tożsamości; lokalne iOS 26.1 nie zastępuje zdalnego 26.4. #142 jest zakończony i niepoprawny; UI1/UI4 wymagają osobnej diagnozy. Nie zwiększano czasu życia materiału ani nie usuwano metod.


### 30 listopada — potwierdzenie zdjęcia i przewijanie

[CI #143](evidence/ci-143-terminal-result.json) zakończył wszystkie 11 zadań: osiem success, UI1 cancelled, UI6 i aggregate failure. Wynik zachowano; nie restartowano przebiegu. Po push poprawki wymagany osobny odbiór nowego run po dokładnym SHA, wszystkich siedmiu grup UI i wyniku zbiorczego.

Lokalny końcowy zestaw **25/25** na niezmienionych źródłach: 17 edytora i 8 zgłoszeń zdjęcia, najdłuższa metoda 172,840 s. Dodatkowe wcześniejsze 14/14 moderacji wiadomości ma te same dwa pliki źródłowe. Poprawiono rzeczywiste wygaśnięcie zdjęcia podczas pisania, zachowanie szkicu/powrotu, nowy odczyt/ACK oraz stałe akcje. Testy przewijają widoczny obszar z nakładaniem 40%, uwzględniają wirtualizację i grupują odczyt kontrolek. Dwie odpowiedzialności najdłuższego scenariusza największego tekstu są osobnymi pełnymi przypadkami; zachowano wcześniejsze asercje i normalny pełny scenariusz.

Łącznie 106 metod / 7 grup, **180 s/metodę, 35 min/grupę, brak retry**. Dziesięć kontraktów sterownika zaliczonych. `-collect-test-diagnostics never` wyłącza odrębny systemowy simctl diagnose, w którym lokalny proces utknął po zakończeniu metod; XCTest, xcresult i własne załączniki pozostają. Format 11 plików, pakiet CloudKit 856 raportowanych / 2 sprzętowe skipy / 0 błędów oraz unsigned Release (także z kopią zastanego projektu użytkownika) zaliczone.

Zachowano wcześniejsze niezaliczone focus i przerwany zestaw 24: 7 pass, 3 fail, 1 rozpoczęta bez wyniku, 13 nierozpoczętych, exit 75. Końcowy lokalny wynik nie zastępuje zdalnego iOS 26.4, fizycznego urządzenia, dwóch zwykłych kont ani pełnego aktywnego backendu. [Dowody, źródła i zrzuty](evidence/accessible-photo-confirmation-verification.json).

### 30 listopada / 1 grudnia — przydział runnerów i geometria zdjęcia

[CI #144](evidence/ci-144-terminal-result.json), SHA `a549402`, zakończył się wynikiem **7 success / 3 cancelled / 1 failure**. UI1 i UI4 nie dostały runnera; metod nie wykonano. UI6 przekroczyła 35 minut, zgłaszając wcześniej błędy snapshot przy odczycie frame oraz terminate podczas cleanup. Wynik zbiorczy jest negatywny. Nie uznajemy całego niepowodzenia za sam problem kolejki.

Dodano `strategy.max-parallel: 2` dla siedmiu grup UI. [GitHub opisuje ten limit równoległych zadań macierzy](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/run-job-variations). Zmniejsza jednorazową liczbę zamawianych maszyn, bez gwarancji ich dostępności. Pozostają macos-latest, 106 metod / 7 grup, fail-fast=false, 180 s na metodę, 35 minut na grupę, brak retry i obowiązkowy wynik zbiorczy. Psych parsuje YAML; jedyna zmiana workflow to komentarz i to pole. Wszystkie klasy przypisano dokładnie raz; istniejące 10 kontraktów sterownika przeszło.

Helper zdjęcia używa jednej hierarchii snapshot() do ramek oraz kolejności wyłącznie przewijanej treści, a gesty obejmują 40% wysokości obszaru. Brak widoczności powoduje błąd testu; stałe akcje nie wskazują, że przewinięto za tekst. Po błędzie nie wykonujemy dodatkowej sekwencji cleanup przeciw niepewnemu procesowi, zachowując negatywny wynik. Udane metody nadal wymagają cleanup; [launch() zapewnia cold start](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication/launch()). Test największego tekstu obejmuje też usunięcie zdjęcia po terminie, komunikat wygaśnięcia, wyłączone wysyłanie oraz zachowany powód i powrót.

Lokalny iOS 26.4 / 23E244, Xcode 27.1: trzy przypadki starego kodu przeszły, bez odtworzenia zdalnej awarii. Pierwsza poprawiona grupa miała 13 pass / 1 timeout przez czekanie na komunikat poza widocznym obszarem; wynik zachowano. Po poprawce jawnego przewijania focus przeszedł 1/1, następnie **pełna grupa 14/14**, potwierdzona xcresult: 14 passed / 0 failed / 0 skipped. Czas 557,92 s; najdłuższa metoda 107,577 s. Wszystkie 217 źródeł pozostały niezmienione; strict format przeszedł, a zrzut po wygaśnięciu obejrzano. [Dowody](evidence/photo-report-snapshot-verification.json). Nie potwierdzono identyczności całego obrazu z CI; wymagany jest nowy pełny zdalny przebieg dla dokładnego SHA. Wynik lokalny nie zastępuje zwykłych kont A/B, rzeczywistego backendu, fizycznego urządzenia ani odbioru wydania.

### 1 grudnia — wynik #145 i dalszy priorytet

[CI #145](evidence/ci-145-terminal-result.json) dla `7ccf2e2`: 7 success / 2 cancelled / 2 failure. Wszystkie grupy dostały runnera; UI1/UI6 przekroczyły czas z rzeczywistymi błędami, UI4 i wynik zbiorczy negatywne. Lokalne stare 5/5 nie odtworzyło pełnej awarii. Po korekcie geometrii edytora i sprzątania poprawiony focus 5/5 potwierdzony xcresult, 217 źródeł niezmienionych; wcześniejszy odrzucony wariant zachowano. [Dowód](evidence/ci-145-followup-verification.json). Nowy notice w CI zapisuje wersję Xcode, macOS i architekturę, aby nie zakładać zgodności obrazu wyłącznie z wersji iOS. Właściciel nadał pierwszeństwo podstawowemu przepływowi migracji; dalsze ręczne rozszerzanie kontroli największego tekstu odłożono. Istniejące 106 metod / 7 grup nadal należą do regresji, a negatywne wyniki pozostają jawne.


## R-10-CI149-terminal-and-launch-focus — 2026-12-02

[CI #149](evidence/ci-149-terminal-result.json) ma potwierdzony wynik końcowy: **2 success / 8 cancelled / 1 failure**. Backend i Release przeszły, końcowy check iOS pozostał czerwony. Timeout UI0 wystąpił jeszcze podczas kompilacji, lecz UI2 i UI3 dotarły do testów i zgłosiły błędy uruchomienia/snapshotów. Nie opisujemy wszystkich niepowodzeń jako samego problemu kompilacji. Przyczyna timeoutu Core nadal nieustalona; pełny log nie był dostępny. UI4/UI5 przerwała istniejąca reguła concurrency po nowej rewizji, a UI6 nie otrzymało maszyny. Anulowane zadania nie są zaliczone.

Dokładnie cztery oryginalne metody zdjęć wskazane przez adnotacje UI2/UI3 przeszły na lokalnym ARM i iOS 26.4: **4 pass / 0 fail / 0 skip / 0 expected failure**, bez zmian źródeł i bez retry. Zgodność potwierdzono ponownie z logiem oraz `xcresult`; wszystkie 217 plików Swift pozostały niezmienione. Użyto standardowego tekstu, bez ręcznego sprawdzania największej czcionki. Własny symulator CI po próbie wyłączono, konta testowe i iPhone pozostały bez zmian. [Dowód](evidence/ci-149-avatar-startup-verification.json). Brak odtworzenia błędu nie dowodzi jego naprawy, dlatego nie zmieniono fixture na podstawie samej hipotezy.

[CI #150](https://github.com/Alexxy360/Echoes/actions/runs/46986880232) dotyczy dokładnego SHA `03f6c18382165f1ba90f324bc28b73f6633e0bfa` i nadal wymaga własnego końcowego wyniku. Nie przerywamy go pushem samych dokumentów. Rzeczywisty przepływ właściciela, A/B, retencja, końcowe przełączenie klienta i wydanie pozostają otwarte. Ten zapis nie aktywuje usług ani nie przedłuża wygasłych zgód.


## R-10-CI150-two-batches-and-frozen-gesture — 2026-12-03

[CI150 zakończony](evidence/ci-150-terminal-result.json): backend, unit i unsigned Release poprawne; UI anulowane po 120 minutach, końcowy iOS niepoprawny. Pełny log ujawnił cztery timeouty metod po 180 s oraz trzy konkretne błędy asercji. Własny test publikacji przekroczył limit podczas oczekiwania na zakończenie animacji; nie przypisujemy mu udowodnionej przyczyny. Nie wszystkie 106 metod zakończyły wykonanie. Adnotacje nie były kompletnym spisem timeoutów, dlatego zachowano także obserwacje z pełnego logu.

Testy zmieniono w dwóch miejscach: opis błędu pobiera jedną hierarchię UI dla wszystkich wskazanych elementów, a gest zgody używa dwóch zamrożonych współrzędnych z jednego snapshotu kontrolki. W CI zbieranie starego opisu zajmowało około 47 s; nowy kod nie wykonuje osobnych zapytań exists/frame/label dla każdej pozycji. Zachowano natywny gest, wymagane 0→1 i jawne wysłanie, timeout 5 s oraz wszystkie asercje. To ograniczenie narzutu i niepewności geometrii testu, nie udowodniona naprawa zdalnej przyczyny.

Lokalne trzy istniejące metody przy standardowym tekście poprawne: nowa zgoda, zapomnienie wygasłej próby z nowym wyborem oraz publikacja/wycofanie własnego zdjęcia. `xcresult`: 3 pass / 0 fail / 0 skip / 0 expected failure, bez retry; wszystkie 217 źródeł niezmienione podczas próby. Produkt i projekt właściciela bez zmian, własny symulator CI wyłączony. Nie prowadzono ręcznych prób największej czcionki. [Dowody](evidence/ci-150-two-batch-and-gesture-verification.json).

CI ma teraz dwie pełne grupy po 51 i 55 metod (15 klas łącznie). Każdy standardowy host ARM kompiluje raz; powstają dwa buildy zamiast jednego, nadal bez cache/artefaktów lub płatnych maszyn. Każda cała klasa pozostaje na swoim hoście. Jawny budżet to 2 × 120 minut, max-parallel=2, nadal 180 s/metodę; końcowy check wymaga obu grup. Nie wykluczono testów ani nie podniesiono limitu metody. Rzeczywista dostępność hostów i cały wynik pozostają do sprawdzenia. Domyślne lokalne `--mode ui` nadal wykonuje cały zestaw bez filtra, a siedem starych shardów pozostaje do diagnostyki. 14/14 kontraktów sterownika, dokładne porównanie całego AST YAML i format workflow poprawne. Nie ponawiano testów Release lub modułów, ponieważ produkt nie zmienił się względem już zweryfikowanego 6d8c562. R-05/R-06/R-07, końcowe R-09 i wydanie pozostają otwarte.


## CI153 — 4 grudnia, terminalne błędy i ograniczona korekta

Wszystkie6zadań zakończone. Zdalny Release wyświetlił BUILD SUCCEEDED i czas2073,6s, lecz całe zadanie przekroczyło35min wraz z przygotowaniem/końcówką; podniesiono tylko jego budżet do45min. Nie zmieniono wariantu kompilacji, podpisywania, kontroli Release ani limitu metody UI.

UI0: pojedynczy tap(356;662,7) w wiersz zgody o wysokości341,3 pozostawił0; osobno błąd zakończenia procesu przy starcie istniejącego przypadku. Pełne objaśnienie zgody przeniesiono nad krótki wiersz natywnego Toggle, zachowując pełną etykietę dostępności, binding do wyboru i0→1 przed wysyłką. UI1: pierwszą rozbieżnością utraconego zamknięcia był licznik0, dopiero później brak ACK. Stabilny VStack wiąże cykl życia widoku niezależnie od zamiany formularza na potwierdzenie; jest to kandydat korekty, nie udowodniona lokalnie przyczyna zdalna. Helper materiału używa teraz tego samego początku długiego komunikatu do kierunku i długości gestu; nie osłabiono wymagań jego widoczności ani powodu zgłoszenia.

Na identycznych217źródłach pięć wybranych istniejących przypadków przeszło, potem osobny wcześniej niewykonany przypadek błędu startu1/1; bez retry,0skip/fail. Release poprawny;14kontraktów, format3plików i porównanie całego AST YAML potwierdzają jedyną zmianę timeout35→45. Obejrzano wyłącznie standardowy zrzut z istniejącego testu zgody; brak ręcznej sesji największej czcionki. Nie powtarzano niezmienionego SDK/backendu. Wszystkie106metod zachowane. Kolejny zdalny CI nadal musi zweryfikować pełny zestaw, w tym nieodtworzone lokalnie przerwanie procesu. [Dowody](evidence/ci-153-corrections-local-verification.json).


## CI154 — brak hosta unit i oddzielenie pakietów od kolejki ARM

Wszystkie5zadań terminalne; backend i Release poprawne. Unit: pusty runner_name,0kroków, literalna adnotacja „The job was not acquired by Runner of type hosted even after multiple attempts”. Cała macierz UI została pominięta przez needs; nie wykonano jej metod i nie przyjęto zdalnie korekt UI z2653972. To błąd pozyskania infrastruktury, nie wynik nieudanych testów Swift.

Jedyna zmiana semantyczna workflow: ios-unit runs-on macos-26 → macos-26-intel, zgodnie z działającym już Release. Pakiety Swift na macOS nie wymagają symulatora; natywny ARM pozostaje dla dwóch pełnych grup UI. Nie zmieniono komend, ich limitów, asercji, zależności needs, zakresu106metod, retry lub planu usług. Nie restartowano CI154. Mac lokalny i jego Swift sąARM-only, a próba wykonania istniejącego /usr/bin/true w x86 kończy się Bad CPU type; nie instalowano Rosetty lub innego Xcode. Nie deklarujemy lokalnego wyniku Intel — następny CI ma go rzeczywiście sprawdzić. Poprzedni pełny867/2skip na ARM i6/6 UI nadal dotyczą identycznego kodu2653972.


## CI155 — rzeczywisty wynik obu grup

Pakiety na standardowym Intelu oraz backend i Release przeszły. Na natywnym ARM wykonano oba pełne zestawy: UI0 51 unikalnych metod, 45 zaliczonych, cztery asercje wartości zgody i dwa przypadki przekraczające 180 s podczas przewijania; UI1 55/55 bez błędów. Pełny log UI0 zawiera dwa restarty procesu XCTest po timeoutach, ale żadna metoda nie została uruchomiona ponownie. Brak ręcznego restartu workflow lub pomijania scenariuszy. Wstępne adnotacje pokazywały tylko cztery błędy; pełny log uzupełnił dwa timeouty, dlatego nie przyjęto czterech jako pełnego wyniku.

Ramka dostępności zgody obejmowała cały wiersz; tap we współrzędne wywnioskowane z jego prawego brzegu nie był stabilny. Propozycja wydziela opis i natywny Toggle z labelsHidden/fixedSize, zachowując jego pełną etykietę dostępności oraz binding do konkretnego wyboru. Test używa natywnego tapnięcia zidentyfikowanego przełącznika. Granica przewijania uwzględnia wszystkie widoczne navigation bars, bo drzewo może zachować także pasek mapy pod arkuszem. To kandydat do poprawki dwóch timeoutów, nie dowiedziona przyczyna zdalna. Lokalnie cała istniejąca klasa edytora 17/17 (w tym wszystkie sześć nieudanych metod CI155), 0 fail/skip/retry; unsigned Release poprawny. To wynik na lokalnym iOS 26.4 / Xcode 27, nie odbiór zdalnego Xcode 26.6 / iOS 26.4.1. Pełny nowy CI nadal wymagany. Pozostałe źródła, limity, asercje zgody oraz brak automatycznej publikacji są zachowane.

Zastosowanie labelsHidden zachowuje pełny tytuł używany przez dostępność, mimo oddzielnej widocznej etykiety; [opis Apple](https://developer.apple.com/documentation/swiftui/view/labelsHidden()). Nie zastępuje to kontroli rzeczywistej wartości przełącznika0→1 w istniejących testach.


## CI156 — oddzielenie zdarzenia zgody od prezentacji diagnostyki, 5 grudnia

[CI156 dla `c75946a`](evidence/ci-156-terminal-result.json) jest terminalny: backend, moduły na standardowym Intelu i Release poprawne. Na ARM uruchomiono wszystkie 106 metod UI: 101 zaliczonych i 5 niezaliczonych. Pierwsza grupa: 47/51, trzy asercje zgody i jeden timeout 180 s; druga: 54/55, jeden timeout pełnej ścieżki zgłoszenia zdjęcia. Pełny odbiór pozostaje negatywny. Natywny przełącznik ma już własną ramkę 61 × 28 pt, więc geometria całego wiersza nie wyjaśnia wszystkich błędów. Callback bindingu nie był w tym commicie rejestrowany; nie przypisujemy ustalonej przyczyny.

[Końcowa weryfikacja lokalna](evidence/ci-156-consent-and-journeys-local-verification.json): 17/17 istniejących metod edytora oraz 8/8 zgłoszeń zdjęcia w dwóch osobnych wywołaniach; unsigned Release poprawny. Diagnostyka syntetycznego podglądu nie jest obserwowalna i nie odświeża widoku podczas zmiany zgody; inspekcja następuje dopiero po zamrożeniu wyniku błędu albo na końcu ukończonego standardowego scenariusza. Pojedyncze naciśnięcie natywnego przełącznika nie jest ponawiane. Dwie pełne ścieżki ponownego wyboru oraz pełna ścieżka potwierdzenia/wygaśnięcia zgłoszenia przy AX XXXL mają teraz jawny limit 240 s; pozostałe metody nadal 180 s. Nie skrócono scenariuszy ani nie zmieniono limitów pojedynczych akcji. Następny zdalny wynik nadal wymagany. Zachowano wszystkie 106 metod / 15 klas, grupy 51/55, max-parallel=1, 120 min/grupę, Release 45 min i unit 20 min. Sterownik ustawia default=180 s i maximum=240 s; dokładnie trzy wskazane metody żądają 240 s w setUp. Nie jest to zachowanie dawnego globalnego maksimum 180 s. Workflow YAML jest bajtowo identyczny; zmienia się wywołanie XCTest w Pythonie.

Pełny log pokazał, że jedna długa ścieżka wciąż wykonywała poprawne kroki: ponowny wybór zdjęcia nastąpił w 166,79 s, a przewijanie do zgody zostało przerwane w 180 s. Dlatego zwiększono limit całego przypadku do 240 s dla dwóch takich pełnych ścieżek. W drugiej grupie analogiczny test zgłoszenia sprawdził pierwszy odczyt powodu w128,82s, wygaśnięcie i drugi odczyt w179,88s, po czym został przerwany przed powrotem do szkicu; on również ma teraz własne 240 s. Wszystkie trzy ścieżki zachowują swoje akcje i asercje. Nie zmieniono terminów produktu, retencji lub limitów oczekiwania 5–15 s na pojedyncze działanie. [Apple: executionTimeAllowance](https://developer.apple.com/documentation/xctest/xctestcase/executiontimeallowance) opisuje osobny limit metody i ograniczające go maximum CLI. Domyślne 180 s jest ustawione jawnie, aby maksimum 240 s nie rozszerzyło czasu wszystkich przypadków.

Wczesna diagnostyka zapisywała @State i dynamiczną etykietę dostępności, co mogło odświeżyć widok i zasłonić problem obserwacji. Została poprawiona przed commitem; wcześniejszych lokalnych 17+2 wyników nie traktujemy jako odbioru końcowego wariantu. Końcowy zwykły magazyn referencyjny zachowuje najwyżej trzy zdarzenia bez UUID lub danych użytkownika. Przy błędzie najpierw zachowujemy wynik oczekiwania, hierarchię i zrzut, dopiero potem otwieramy alert diagnostyczny. Odczyt nie może zamienić failure w pass i nie uruchamia kolejnego naciśnięcia. Pole e to licznik, r żądana wartość, a przyjęta wartość, c bieżąca sesja, b stan zajętości, s zgodność identyfikatora wyboru.

Rzeczywisty log modułów CI156 potwierdził Swift Testing Core30 i CloudKit867 raportowanych, w tym dwa jawne sprzętowe skipy ochrony plików. Linia XCTest „Executed 0 tests” nie jest podsumowaniem Swift Testing. [Dowód logu](evidence/ci-156-unit-runtime-verification.json). Brak nowej aktywacji usług, sekretów lub działań na telefonie.


## CI157 — idempotentne powiadomienia i wejście natywnego przełącznika

[CI157 dla `7f939c2`](evidence/ci-157-terminal-result.json) jest terminalny: backend, moduły i Release poprawne, UI 100/106. Pierwsza grupa 48/51, druga 52/55; sześć unikalnych metod niezaliczonych. Ślad zgody pokazał e0 (brak wywołania bindingu), osobna publikacja miała 24,17 s oczekiwania XCTest na bezczynność, a pełna ścieżka ponownego wyboru doszła do wysyłki w 228,58 s przed limitem 240 s. Błąd końcowego terminate jest wtórny do timeoutu. Poprzednio przerywany test zgłoszenia przeszedł w 207,809 s. W pierwszej grupie 52 linie startu dotyczą 51 unikalnych metod; zachowano powtórzony start XCTest po awarii, bez ręcznego restartu workflow.

[Nowa weryfikacja lokalna](evidence/display-ack-idempotency-local-verification.json): pięć regresji potwierdziło zbędne powiadomienia przed poprawką; po zmianie cały pakiet872 raportowane/2 sprzętowe pominięcia/0 błędów. Potwierdzenie wyświetlenia tego samego aktualnego uchwytu jest idempotentne, nadal po pełnych kontrolach konta/czasu/renderowania. Dziewięć istniejących scenariuszy UI przyjęto w rozłącznych zakresach 4 edytora + 5 niezmienionych innych hostów; unsigned Release poprawny. Pierwszy mieszany przebieg 8/9 ujawnił regresję helpera Form — przywrócono pełne przewinięcie i ponownie sprawdzono wszystkie cztery wybrane przypadki edytora. Nie jest to pojedynczy zielony przebieg 9 ani pełny odbiór 106 UI. Nowy zdalny wynik nadal wymagany; nie uznano jednej zmiany ACK za wyjaśnienie wszystkich błędów CI.

Kandydat do dalszego odbioru: pięć hostów ignoruje ponowne ACK dopiero po istniejących kontrolach bieżącego obrazu/materiału i jego ważności. Pierwsze ACK nadal zmienia obserwowalną rewizję; kolejne dla tego samego aktualnego uchwytu nie wymuszają przebudowy. Wszystkie terminy i wymóg nowego ACK po nowym uchwycie pozostają zachowane. To dowiedziona redundancja stanu, nie dowiedziona przyczyna24,17s oczekiwania XCTest.

Test zgody wykonuje jeden poziomy gest wewnątrz aktualnej ramki natywnego UISwitch, z asercjami0→1/label/enabled i5s. Brak wejścia w binding(e0) nie jest interpretowany jako odrzucenie przez model. Dwie klasy moderacji zapisują kontekst dopiero przy błędzie; AvatarReview kończy metodę na pierwszej nieudanej asercji. Brak retry/skip, zmiany TTL lub zwiększania limitów. Pierwszego8/9nie uznano za cały zaliczony przebieg.


## CI158 — geometria odczytywana raz na gest

[CI158 dla `0a01987`](evidence/ci-158-terminal-result.json) jest terminalny: backend, moduły i unsigned Release poprawne, UI 104/106. [Pierwsza grupa](evidence/ci-158-ui0-completed-result.json) przeszła 51/51 bez powtórzonych startów, [druga](evidence/ci-158-ui1-completed-result.json) 53/55. Łącznie 107 linii startu dotyczą 106 unikalnych metod; XCTest powtórzył start następnej metody po timeoutcie, bez ręcznego restartu workflow. Pięć z sześciu błędów CI157 przeszło, lecz pełny odbiór nadal nie jest zaliczony. Długi scenariusz zgłoszonego zdjęcia przekroczył 180 s; potwierdzenie było aktywne przy 173,54 s, poprawny wynik i licznik 1 osiągnięto około 200 s, a błąd terminate wystąpił później. Długi scenariusz wiadomości doszedł do aktywnego dismiss przy 91,03/97,44 s od startu; następnie szukał nieobecnego hide, a końcowy widok zawierał przycisk ponownego odczytu. Nie przypisujemy wszystkich tych skutków jednej przyczynie.

[Korekta lokalna funkcji testowych](evidence/review-scroll-observation-local-verification.json): 8/8 istniejących scenariuszy UI, 0 fail/skip/retry, w tym obie długie ścieżki, standardowe decyzje, wygaśnięcie i brak materiału. Dwie klasy pobierają ramkę celu i granice widoku raz na gest, ponownie po ACK i zmianie układu. Wszystkie 29 oryginalnych ciał testów/asercji oraz 106 metod/15 klas są zachowane. Odczyty Find w dwóch długich ścieżkach zmalały 365→228 i 458→278, liczba gestów pozostała 17/23; lokalne czasy 77,629→70,149 s oraz 103,135→93,798 s są pojedynczymi obserwacjami, nie obietnicą zdalnej wydajności. Tylko pełny scenariusz zgłoszonego zdjęcia otrzymał 240 s na podstawie rzeczywistej ścieżki około 200 s; łącznie 4 jawne przypadki 240 s i 102 domyślne 180 s. Maksimum 240 s, terminy 30/90 s, kontrole widoczności i uprawnień, limity gestów i brak retry pozostają zachowane. Nowy pełny zdalny wynik nadal wymagany.

Weryfikacja obejmuje pełny build targetu UI z aktualnymi 217 źródłami na dedykowanym iOS 26.4/iPhone 17 Pro. Źródła pozostały zamrożone do końca 333,617 s próby; własny symulator zamknięty. Format dwóch plików i 14 kontraktów sterownika poprawne. Nie ponawiano niezmienionego backendu/SDK/Release; [ich rzeczywiste wyniki CI158](evidence/ci-158-completed-build-jobs-verification.json) i [moduły](evidence/ci-158-unit-runtime-verification.json) zachowują własny zakres.

Lokalne Xcode 27.1/27A9275 różni się od zdalnego UI1: Xcode 26.6/17F113, macOS 26.7.2/arm64. Oba użyły iOS 26.4, lecz odbioru zdalnego nie zastępuje lokalne 8/8. Porównanie zapytań korzysta z dwóch zaliczonych, niezmienionych segmentów dawnego mieszanego 9 przebiegu; nie uznano całego tamtego przebiegu za poprawny.

## CI159 — jeden publiczny snapshot materiału na gest

[CI159](evidence/ci-159-terminal-result.json) zakończył wszystkie sześć zadań: backend, moduły i unsigned Release poprawne, UI 105/106. Pierwsza grupa przeszła 51/51, druga 54/55; 106 startów, 106 unikalnych metod. Brak zwykłej linii końcowego wyniku dla długiego testu wiadomości nie oznacza zaliczenia: log zawiera timeout całej metody i późniejszą asercję przy wygasłym materiale, bez potwierdzenia lub decyzji. Scenariusz zgłoszonego zdjęcia poprawiony w poprzednim etapie przeszedł w 109,374 s.

Pozostały test wykonał tylko trzy precyzyjne gesty przed wygaśnięciem odczytu; kolejne osobne odczyty AX trwały po kilka sekund, a jeden odstęp wyniósł 23,35 s. GatewayReportReviewUITests pobiera teraz jeden publiczny XCUIApplication.snapshot() przed gestem. Z jego niezmiennych children odczytuje geometrię nawigacji, dolnej granicy, markera, następnych akcji i środka ekranu. Po ACK/layout pobiera świeży snapshot. Błąd snapshotu lub brak viewportu kończy test z błędem. Zachowane natywne gesty i sprawdzenia tappability, wszystkie oryginalne kroki/asercje 14 metod, 20 prób przewijania, terminy danych 30/90 s oraz budżety testów i konfiguracja CI. Kod produktu, pakiety i zależności bez zmian.

[Lokalna weryfikacja](evidence/report-material-snapshot-local-verification.json): 4/4 istniejących scenariuszy — długi materiał/potwierdzenie, zwykłe ukrycie, rzeczywiste wygaśnięcie i brak wiadomości. Zero błędów, skipów i retry; 186,348 s wraz z uruchomieniem xcodebuild. Długa ścieżka 90,326 s; porównywalny poprzedni lokalny przebieg 93,798 s. Find 278→206, exists 80→17, nadal 23 gesty. To pojedyncze lokalne obserwacje, bez deklaracji wyniku na hostowanym runnerze. 217 źródeł zamrożonych w czasie próby, strict format poprawny, chroniony projekt użytkownika zachowany, własny symulator zamknięty. Brak ponowienia niezmienionego backendu/SDK/Release; ich zadania CI159 zakończyły się poprawnie. Nadal wymagane pełne zdalne UI i rzeczywiste bramki migracji.


## Raportowanie wyników i równoległe grupy — 6 grudnia

Każde UI ma unikalny jawny `-resultBundlePath`; kolektor nie używa glob ani fallbacku do poprzedniego pakietu. W bloku finally po xcodebuild uruchamia tylko `xcresulttool get test-results summary --path <bieżący pakiet> --compact`, z limitem 30 s. Publikuje wyłącznie liczniki, stan oraz maksymalnie20 nazw/komunikatów błędów. W adnotacji notice mieszczą się liczniki i pierwsze 3 krótkie błędy; pełniejsze 20 jest w stdout/podsumowaniu. Nazwy i tekst są limitowane/escapowane, deviceId i arbitralne pola xcresult pomijane. Zapis do podsumowania nie może nadpisać pierwotnego wyjątku xcodebuild. Brak pakietu lub nieobsługiwany format oznacza unavailable; zero testów, skip lub błąd nie daje allReportedTestsPassed.

Twarde przerwanie hosta/zadania może uniemożliwić wykonanie finally, więc nie obiecujemy raportu z każdego timeoutu. Nie dodano uploadu artefaktów, nowego cache, retry ani maskowania failure. [Testy lokalne](evidence/ci-result-reporting-local-verification.json) użyły również dwóch istniejących własnych xcresult; ich odczyt nie jest nowym odbiorem aplikacji.

`ios-ui` czeka na terminalne `ios-unit` i `ios-release`, po czym dwie całe grupy 53/55 mają max-parallel=2. Warunek `!cancelled() && needs.ios-unit.result == 'success'` zachowuje UI również po niezaliczonym Release; oba UI nadal mają fail-fast=false. Najwyżej2 hosty macOS naraz, te same standardowe etykiety Intel/ARM i 120 min na UI. Zbiorczy check wymaga success wszystkich zadań. Nie ograniczono108 metod / 15 klas ani budżetów180/240 s. To usuwa wymuszoną serializację, lecz faktyczna dostępność hostów i przyspieszenie wymagają obserwacji kolejnego przebiegu.

Potwierdzono ponownie w dokumentacji GitHub6 grudnia: [standardowe runnery publicznych repozytoriów](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) są bezpłatne; [needs i warunki zadań](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idneeds) oraz [status checks](https://docs.github.com/en/actions/reference/workflows-and-actions/expressions#status-check-functions) określają oczekiwanie po błędzie/anulowaniu. Nie jest to dowód rzeczywistego sukcesu nowego workflow.
