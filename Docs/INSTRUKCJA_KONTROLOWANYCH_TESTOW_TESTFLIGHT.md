# Instrukcja kontrolowanych testów TestFlight

Pierwszy przegląd: 28 listopada 2026, baza `6bbab1f`; aktualizacja bieżącego stanu: 6 grudnia. Dokument przygotowuje odbiór i przekazanie wersji testerom. **Nie potwierdza gotowości buildu i nie upoważnia do publikacji, promocji schematu lub przekazywania kluczy.**


Aktualizacja klienta, 6 grudnia: [Wspólny ekran konta i logowania](evidence/account-root-local-verification.json) jest dostępny w Debug i Release, z zachowanym wejściem diagnostycznym i zakresem prób Development. Oddzielono oznaczenie testu od używania nowego backendu, aby bariery i usuwanie działały także dla Production. Zwykła prezentacja nie pokazuje identyfikatora testowego ani narzędzi moderacji. Dwa nowe testy oraz trzy istniejące standardowe scenariusze przeszły 5/5, bez skip/retry; Release poprawny i zrzuty obejrzane. Zachowano wszystkie 106 oryginalnych ciał testów, łącznie są 108 metod. Zwykły domyślny start pozostaje Firebase; backend wydania, podpisy, rzeczywiste bramki i końcowy cutover nadal wymagane.

[Rozdzielono także backend i żądania aplikacji](SRODOWISKA_BRAMKI_I_KLIENTA.md): jawny tryb przyszłej aplikacji, osobny nazwany SQLite/checkpoint, trwałe powiązanie stanu oraz odrzucanie niezgodnego środowiska HTTP. Development zachowuje ograniczone okna i nazwy prób. Lokalnie 1057/1057 na Node 22 i Node 24, 891 raportowanych testów Swift / dwa sprzętowe pominięcia / zero błędów; Debug i Release bez podpisu oraz format poprawne. Nie wdrożono usług lub kluczy Production, nie przełączono zwykłego klienta i nie zaliczono A/B lub pełnego wydania. [Dowody](evidence/backend-environment-local-verification.json).

## Stan wejściowy

Zwykły `EchoApp` i Release nadal wybierają Firebase. Wspólny runtime i ekran konta kompilują się już w Debug i Release, a jawne środowiska serwera i klienta sprawdzono lokalnie. Bieżące usługi i klucze nadal dotyczą wyłącznie Development; sama zmiana plist nie tworzy wersji dystrybucyjnej. `Echo/Echo.entitlements` nie zawiera CloudKit. Lokalny preflight tego szablonu z Production zwrócił needs-configuration/exit2; nie badano w tej kontroli podpisanego archiwum ani profilu dystrybucyjnego.

Apple podaje, że aplikacje CloudKit dystrybuowane przez TestFlight korzystają ze środowiska Production. Dlatego zatwierdzona próba Development na iPhonie oraz lokalny unsigned Release nie zastępują konfiguracji wydania. Zmiany Production i upload są osobnymi operacjami wymagającymi przygotowanego zakresu. [Apple: Testing Your CloudKit App](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html).

Bieżące dowody i otwarte bramki: [ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md](ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md). [Jeden cykl konta Development zakończony](WYNIK_CYKLU_KONTA_DEVELOPMENT.md): rzeczywiste odnowienie po25,74h, usunięcie/revoke oraz wyłączenie dostępu i cleanup zaliczone. Nie obejmuje niepustego konta społecznościowego, dwóch zwykłych kont lub docelowego buildu. [Późniejsza próba społecznościowa](WYNIK_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md) nie doszła do logowania i publikacji; została zamknięta ze spóźnionym odłączeniem konfiguracji. Nie stanowi odbioru R-06/R-07. Obecnie backend Development jest wyłączony i nie ma aktywnych sekretów.

Aktualizacja6 grudnia: [dokończenie prywatnego etapu istniejącego konta](WYNIK_DOKONCZENIA_PRYWATNEGO_USUWANIA.md) zaliczone na iPhonie: private ACK 1, removed, completed_at i brak konta/sesji/credentials. Usługa wyłączona, pięć sekretów odłączonych, tymczasowy token unieważniony. Minimalne zatwierdzone bariery pozostają. To ograniczony odbiór tego konta, bez zwykłychA/B, retencji treści lub docelowego buildu. [CI160 dla `e7d34aa`](evidence/ci-160-terminal-result.json) zakończony niepowodzeniem: backend, moduły i kompilacja Release bez podpisu poprawne; obie grupy UI oraz wymagany check końcowy niezaliczone. Adnotacje wskazują błąd kończenia aplikacji w dwóch nazwanych metodach. Pełne logi i rzeczywiste liczby wyników nadal wymagają odczytu; nie uznajemy objawu terminate za ustaloną przyczynę ani za jedyne błędy. Lokalne 4/4 po korekcie snapshotu nie zastępuje pełnego zdalnego odbioru. Wszystkie 106 metod, grupy 51/55, terminy danych i workflow zachowane. Nie ponawiano testów; ten commit dokumentacyjny używa [skip ci]. Nie oznacza to gotowości archiwum lub TestFlight.

## Warunki przekazania buildu

| Warunek | Stan obecny / wymagany dowód |
| --- | --- |
| R-02/R-03 pełne funkcje serwera | Query i transport plików mają częściowe realne dowody. Dołączyć pełny odbiór stron/granic, publikacji zdjęcia i chronionego odczytu w Runtime. |
| R-04 logowanie i sesje | Logowanie/code exchange, restart, krótka rotacja oraz [rzeczywisty refresh po25,74h i serwerowy revoke przy usunięciu](evidence/lifecycle-real-24h-renewal-and-closure.json) zaliczone. Odbiór ponownego użycia odwołanych praw i docelowego buildu nadal wymagany. |
| R-05 dwa zwykłe konta | [6 grudnia konto A zalogowano natywnie na nowym iOS 27.1](evidence/account-a-ios27-identity-verification.json). SDK potwierdził dostępne iCloud i tożsamość odrębną od operatora, bez odczytu lub zapisu rekordów aplikacji. To zamyka samą diagnostykę logowania/tożsamości A; pozytywna kontrola prywatnego rekordu, odmowa ACL znanego rekordu publicznego i pełne A/B pozostają wymagane. Konto B nadal nie jest przygotowane; nie ustalono liczbowego limitu kont na numer telefonu. Wcześniejsza przyczyna błędów iOS 26.1/26.4 pozostaje nieznana. [Historia diagnostyki](DIAGNOSTYKA_LOGOWANIA_KONTA_A.md). |
| R-06/R-07 retencja i urządzenia | Uzupełnić hosted alarm, treści/assety, wznowienie awarii/odtwarzanie oraz sprzętowe GPS/Muzyka/pamięć/baterię. |
| R-08 kontakt i moderacja | Kontakt pozostaje „później”. Przed dystrybucją podać rzeczywisty kontakt wsparcia i feedback, przypisać obsługę zgłoszeń oraz opisać realną retencję. |
| R-09 klient wydania | Przełączyć zwykły AppServices na odebrany backend, udostępnić natywny przepływ w Release i usunąć SDK/importy/konfigurację Firebase z klienta. Stare dane Firebase zachować. |
| R-10 konfiguracja docelowa | Osobno przygotować spójne środowisko backend/CloudKit/entitlements/profil i zaufany origin wydania. Obecne klucze i endpointy Development nie są konfiguracją TestFlight. |
| Artefakt i regresja | Zbudować i obejrzeć rzeczywiste archiwum z dokładnego commitu, zgodne Debug/Release i manifest prywatności. Testować ten sam build, który miałby trafić do testerów. |

Każdy wiersz wymaga konkretnego wyniku i linku do dowodu. Przygotowana instrukcja lub zielona kompilacja nie zamyka pozostałych wierszy.

## Przygotowanie techniczne archiwum

Po odbiorze Development i implementacji R-09 sprawdzić lokalnie zwykły start aplikacji, logowanie, prywatny profil, społeczność i usuwanie w obu konfiguracjach. Konfiguracja bramki ma pochodzić z zatwierdzonego buildu; launch env, link ani odpowiedź HTTP nie mogą wybierać odbiorcy tokenów. Do aplikacji nie dołączać kluczy SIWA/CloudKit lub sekretów serwera.

Dla przyszłego podpisanego archiwum sprawdzić Bundle ID `mpvEcho.Echo`, zespół `22YC9RAP4P`, kontener `iCloud.mpvEcho.Echo`, Sign in with Apple, środowisko CloudKit, zgodność profilu i ważność certyfikatu. Do kontroli użyć rzeczywistych entitlements wyeksportowanych z podpisanej aplikacji oraz jej osadzonego profilu. Narzędzie repozytorium: `python3 scripts/cloudkit-preflight.py --help`; tryb `--strict`, `--container iCloud.mpvEcho.Echo`, `--environment Production`, `--entitlements` i `--profile` z faktycznymi lokalnymi plikami. Wynik entitlements-match sprawdza tylko zgodność uprawnień, nie dostęp lub izolację kont.

Zapisać numer wersji/build, commit, SHA archiwum i modułu backendu, konfigurację środowiska, fingerprinty kluczy publicznych oraz wyniki regresji. Dzienniki i profile mogą zawierać prywatne identyfikatory — zachować je lokalnie poza Git; w raporcie używać aliasów A/B i bezpiecznych metadanych. Sprawdzić, że Release nie zawiera fixture, flag trial, lokalnych adresów i automatycznej ścieżki Firebase.

Skonfrontować `Echo/PrivacyInfo.xcprivacy`, politykę prywatności, komunikaty aplikacji i deklaracje App Store Connect z faktycznym zbieraniem danych przez klienta, backend i dostawców. Brak analityki nie oznacza braku danych funkcjonalnych. [Apple: App privacy details](https://developer.apple.com/app-store/app-privacy-details/).

## Uczestnicy i dane

A i B to dwa odrębne zwykłe konta. Operator O korzysta z zaakceptowanego [modelu Individual](MODEL_UPRAWNIEN_INDIVIDUAL.md): właściciel ma administracyjny dostęp także poza3km i nie służy do dowodzenia ograniczeń zwykłego użytkownika. Nie nadawać testerom roli EchoesCommunityService.

Przed próbą uzgodnić konkretne urządzenia, środowisko, okno i usuwanie wyłącznie własnych danych testowych. Używać pseudonimów TEST-A/TEST-B, neutralnych wiadomości i syntetycznych zdjęć bez osób. GPS i Muzyka wymagają świadomej obsługi systemowych zgód przez testera. Nie przenosić prywatnego Apple ID operatora ani kluczy backendu na urządzenia testerów.

## Przygotowanie zwykłych kont

Potrzebne są dwa odrębne zwykłe konta Apple/iCloud A i B. Mogą to być własne konta testowe albo istniejące konta dwóch uczestników, którzy logują się samodzielnie. Tworzenie kolejnych kont nie jest wymogiem Apple dla każdego projektu; w Echoes ważne jest sprawdzenie dwóch użytkowników bez praw administratora. Apple zaleca testowanie CloudKit z różnymi kontami iCloud: [Testing Your CloudKit App](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html).

Konta „Sandbox Tester” tworzone w App Store Connect są przeznaczone m.in. do testów zakupów i Apple Pay; nie zastępują pełnego konta iCloud w tej próbie. [Dokumentacja Sandbox](https://developer.apple.com/help/app-store-connect/test-in-app-purchases/create-a-sandbox-apple-account/) i [potwierdzenie Apple DTS dla testów CloudKit sharing](https://developer.apple.com/forums/thread/815455). Dla prywatnej bazy aplikacji obowiązują zwykłe [konta iCloud opisane przez CloudKit](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app).

Aby przygotować własne konta, na [stronie konta Apple](https://account.apple.com/) wybrać „Utwórz Konto Apple”, użyć odrębnych adresów e-mail i wykonać weryfikację wymaganą przez Apple. Są to bezpłatne konta użytkowników, bez dodatkowych członkostw Apple Developer. [Instrukcja Apple](https://support.apple.com/pl-pl/108647).

Jeżeli Apple tymczasowo odmawia utworzenia konta lub SMS, nie ponawiać masowo próśb ani nie zakładać, że istnieje potwierdzony limit dwóch kont na numer. Przygotowane A wystarcza do pierwszej kontroli zwykłego użytkownika; B może później zapewnić odrębny uczestnik na własnym urządzeniu. Pełna izolacja dwóch zwykłych kont nadal pozostaje niezaliczona. [Apple: nie można utworzyć konta](https://support.apple.com/pl-pl/120636).

W obecnym Xcode 27 ekran symulatora otwiera Device Hub: Xcode → Open Developer Tool → Device Hub. Na tym Macu sprawdzono `/Applications/Xcode.app/Contents/Applications/DeviceHub.app`; dawna ścieżka `Contents/Developer/Applications/Simulator.app` nie istnieje. Nie wymaga to instalacji lub pobierania innego Xcode. [Instrukcja Apple](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub).

Główne konta na Macu i iPhonie pozostają zalogowane. Własne konta testowe można przygotować w osobnych symulatorach. Osoby używające swoich istniejących kont mogą testować na własnych, uzgodnionych urządzeniach. Każdy uczestnik sam wprowadza hasło i kody w oknie Apple; nie przesyła ich w czacie. Kontom A/B nie nadawać roli EchoesCommunityService. Samo utworzenie kont nie upoważnia do zapisów testowych lub nowej aktywacji serwera. Najpierw przygotować zakres i sprawdzić warunki pozytywnej kontroli poniżej.

## Warunki wiarygodnego A/B

Udane logowanie w przeglądarce nie dowodzi jeszcze działania natywnego iCloud/CloudKit. Apple rozróżnia dostęp web-only i pełną konfigurację iCloud na urządzeniu. Nie jest to ustalenie przyczyny obecnego błędu konta A; pozytywna kontrola SDK nadal jest konieczna. Nie przełączać głównego konta Maca/iPhone’a na potrzeby samej diagnozy. [Apple: dostęp web-only](https://support.apple.com/en-gb/102447).

Przed próbami odmowy każde konto musi mieć potwierdzoną tożsamość i działające połączenie: dostępne konto iCloud, poprawny `userRecordID` właściwego kontenera/środowiska oraz dozwolony zapis i odczyt własnego prywatnego profilu w uzgodnionym zakresie. Można wykorzystać odbiór profilu z tego samego przebiegu; nie jest potrzebny nowy publiczny typ kontrolny lub rola serwisowa. Identyfikatory zachować prywatnie i porównać z kontem operatora.

Dla negatywnej próby SDK serwer musi potwierdzić istnienie dokładnego własnego rekordu testowego przed i po sprawdzeniu. Brak rekordu, brak sieci, nieważny podpis, nieaktywne iCloud lub niedostępność całego kontenera to wynik **nierozstrzygający**, a nie dowód działania ACL. Odnotować rzeczywisty kod błędu oraz uprawnienia konta. Zaliczenie aplikacji na atrapach lub odmowa dla dowolnego błędu nie spełniają tego warunku.

Apple opisuje oddzielne konto iCloud od konta Apple Developer i logowanie w każdym symulatorze ([Enabling CloudKit](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app)). Jednocześnie ogólny [opis środowisk](https://developer.apple.com/icloud/cloudkit/designing/) wiąże sandbox z zespołem deweloperskim. Same dokumenty nie potwierdzają jeszcze dostępu tych konkretnych zwykłych kont do naszego Development. Pierwszy odbiór kont ma to sprawdzić; przy odmowie całego kontenera diagnozujemy konfigurację, zamiast dopisywać kontom rolę administratora, zmieniać członkostwo lub promować Production.

TestFlight wymaga odrębnego odbioru Production na docelowym buildzie. Simulator i próby Development nie zamykają tej bramki ([Apple: środowisko kontenera](https://developer.apple.com/documentation/cloudkit/ckcontainer), [testowanie aplikacji](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html)). Ta instrukcja nie rozszerza dotychczasowej zgody na operacje testowe.

## Scenariusze odbioru

Przy każdym scenariuszu zapisać PASS, FAIL lub NIEWYKONANY, build, urządzenie, iOS, alias konta, czas i dowód. Poniższa tabela jest instrukcją, nie listą zaliczonych testów. Testy techniczne awarii i SDK wykonać wcześniej w osobno ograniczonym Development; po przygotowaniu środowiska wydania powtórzyć odpowiadające im dozwolone przypadki użytkowe na docelowym buildzie.

| ID | Działania | Oczekiwany wynik |
| --- | --- | --- |
| T01 — tożsamość | Zalogować A przez Apple; przerwać jeden arkusz; sprawdzić urządzenie bez aktywnego iCloud. | Anulowanie nie tworzy gotowej sesji. Brak iCloud ma czytelny stan, nie anonimowy fallback. Po udanym logowaniu accountID jest zgodny z natywnym wiązaniem. |
| T02 — profil prywatny | Nadać TEST-A, zamknąć proces i uruchomić ponownie. Zmienić nazwę na drugim własnym urządzeniu tego samego konta; sprawdzić konflikt i offline. | Nazwa wraca z właściwego scope iCloud, nie ze starych preferencji Firebase. Konflikt zachowuje szkic, wymaga odczytu i świadomego zapisu. Nieznany wynik nie powoduje automatycznej nowej operacji. |
| T03 — lokalizacja i zasięg | Sprawdzić odmowę zgody, lokalizację przybliżoną i udzielenie zgody. Umieścić A/B blisko (np.1km), potem wyraźnie daleko (np.5km). Technicznie sprawdzić granice3km i strony wyników. | Odmowa jest obsłużona. Przybliżenie zapisów odpowiada polityce. Bramka sprawdza każdy odczyt i stronę; zakres nie zależy wyłącznie od filtra mapy. Uwzględnić siatkę około500m, bez obietnicy idealnego pomiaru odległości. |
| T04 — obecność | Wejść bez włączania widoczności, potem świadomie ją włączyć i wyłączyć. Przejść w tło, odłączyć sieć, odczekać rzeczywisty TTL. | Profil domyślnie ukryty. Wyłączenie/stop ma trwałą generację. Utrata sieci sygnalizuje niepotwierdzone ukrycie; wygaśnięcie obecności nie zależy od widoku klienta. |
| T05 — Muzyka | Włączyć i odmówić zgody, następnie sprawdzić obsługiwany utwór, zatrzymanie odtwarzania i wyłączenie udostępniania. | Udostępnianie jest osobnym wyborem. Po wyłączeniu/odebraniu zgody nie wraca spóźniony tytuł ani zapis z poprzedniego konta. Brak obsługi Spotify pozostaje jasno opisany. |
| T06 — czat | A wysyła do okolicy, B odczytuje. Sprawdzić pusty/za długi tekst, utratę odpowiedzi, ponowne otwarcie szkicu, strony/równe daty i wygaśnięcie. | Jedna intencja nie tworzy duplikatów; szkic i oryginalny ack są zgodne. Brak odczytu spoza uprawnień na kolejnej stronie. TTL jest egzekwowany przez serwer; zniknięcie z kanału nie jest dowodem fizycznego erasure. |
| T07 — blokady i SDK | A blokuje B, potem odblokowuje. W osobnym technicznym teście zwykłe A/B próbują odczytać znany własny rekord chronionego typu poza bramką. | Blokada działa w obie strony na treściach i zdjęciach, także przy dawnych uchwytach/cache. SDK nie zwraca chronionej treści; potwierdzić, że kontrolny rekord rzeczywiście istniał. Odczyt operatora nie zalicza tego testu. |
| T08 — zdjęcia | Wybrać syntetyczny obraz, przygotować, wysłać, ocenić i świadomie opublikować. Sprawdzić podgląd właściciela, wycofanie i odrzucenie starych praw B. | Publikacja dopiero po wymaganych etapach. Rozmiary, metadane i manifest zgodne z polityką; odbiorca dostaje zweryfikowane bajty przez bramkę. Niedostępna sieć lub zmienione prawa nie udostępniają starego zdjęcia offline. Sam test transportu ASSET nie wystarcza. |
| T09 — zgłoszenia | B zgłasza własną testową wiadomość/zdjęcie A, operator odczytuje właściwe zgłoszenie i podejmuje decyzję. Sprawdzić odwołanie/nieznany wynik i ponowny start. | Właściwy cel/powód/revision, trwałe odzyskiwanie bez podwójnej decyzji, aktualny materiał przed potwierdzeniem. Po ukryciu treść traci dostęp. Działający rzeczywisty kontakt i przypisana obsługa. |
| T10 — konto/cache/cykl życia | Zimny start, tło, brak sieci i bezpieczna zmiana testowego konta na urządzeniu przeznaczonym do tego testu. | Poprzedni pseudonim, wiadomości, zdjęcia i szkice nie są renderowane dla nowego konta. Spóźnione operacje nie przywracają starej prezentacji ani lokalnych uprawnień. |
| T11 — sesje | Wylogować urządzenie, wylogować wszystkie, sprawdzić odnowienie krótkiej sesji i po24h; osobno odwołać zgodę Apple. | Stare tokeny/dowody nie reaktywują sesji. Prawdziwy refresh ma osobny dowód od krótkiej rotacji. Ręczne cofnięcie zgody i serwerowy revoke są raportowane oddzielnie. |
| T12 — usuwanie konta | Potwierdzić usunięcie wyłącznie własnego uzgodnionego konta i pozostawić ekran otwarty. Sprawdzić automatyczne kroki; osobno przerwać proces/sieć i jawnie wznowić ten sam zachowany bilet, bez nowego konta lub żądania. | Brak nowej publikacji. Usuwanie wymaga zgodnych własnych checkpointów prywatnych/lokalnych, własnego ACK i ukończonego zadania serwera. Limit lub błąd pozostawia stan niezakończony. Historyczne potwierdzenie ani ACK innego urządzenia nie wystarczają. manual-required nie zalicza serwerowego revoke; nie usuwać starszych nieprzypisanych profili. |
| T13 — hosting/retencja | W ograniczonej próbie technicznej zmierzyć alarm bez klienta, odzyskiwanie własnych zapisów i odtworzenie starego SQLite. Zmierzyć CPU/SQL/Free przy uzgodnionym obciążeniu. | Alarm wykonuje pracę i nie wskrzesza danych/sesji po PITR. Fizyczne usunięcie treści/plików ma rzeczywisty dowód lub status niepotwierdzony. Wyczerpanie Free zamyka funkcję, bez płatnego upgrade. |
| T14 — dostępność/sprzęt | VoiceOver, największy tekst, klawiatura, zredukowany ruch, słabsze urządzenie i dłuższa sesja. | Główne akcje i potwierdzenia dostępne; brak utraty szkicu i wyświetlenia danych w tle. Raport CPU/pamięci/baterii z fizycznego urządzenia. Sprzętowe skipy pozostają niewykonane do takiego dowodu. |

### Szczegóły T12 — postęp, przerwanie i rzeczywiste ukończenie

Po poprawnym przyjęciu nowego żądania lub odzyskaniu biletu natywny host sam przechodzi przez najwyżej8 kroków prywatnego cleanera. Kursor i potwierdzone checkpointy zapisuje po każdym kroku. Po prywatnej zawartości i lokalnym cache wysyła własny ACK, a następnie sprawdza status najwyżej12 razy co10s. To limit planowania, nie obietnica ukończenia w dwie minuty — operacje sieciowe również trwają.

Samo ponowne otwarcie widoku tylko odczytuje dziennik. Po przerwaniu tester wybiera raz „Kontynuuj usuwanie” przy bieżącym niezakończonym zadaniu; ważny bilet nie wymaga kolejnego arkusza Apple. Błąd nie uruchamia automatycznej nowej mutacji lub nowego żądania. Celowy ponowny skan jest osobną akcją i także uruchamia ograniczony przebieg. W przygotowanym, jeszcze nieuruchomionym zakresie z 4 grudnia przewidziano wyłącznie dotychczasowy bilet — jego brak lub niezgodność oznacza zatrzymanie, bez samodzielnego rozszerzenia zakresu na odzyskiwanie.

Sprawdzić, że tło, zamknięcie widoku, anulowanie, zmiana konta i wyłączenie konfiguracji odcinają następny krok. Spóźniona odpowiedź nie może nadpisać wznowionego hosta ani wyczyścić innego konta. Osiągnięcie limitu stron/odczytów pozostawia możliwość późniejszego jawnego wznowienia; nie jest sukcesem usuwania.

Ukończenie na tym urządzeniu wymaga równocześnie własnego wyczyszczenia prywatnej zawartości i danych lokalnych, własnego ACK oraz końcowego statusu serwera. Niezakończone żądania są nad historią. Nie wybierać starego potwierdzenia jako dowodu nowego żądania i nie usuwać lokalnego biletu w celu ukrycia błędu. Operator porównuje wynik UI z uzgodnionym stanem serwera; tester nie przekazuje tokenu lub danych logowania. Minimalne bariery zapobiegające wskrzeszeniu treści oraz checkpoint mogą pozostać zgodnie z osobno opisaną polityką; ich istnienie należy jawnie odnotować.

Bieżąca instrukcja nie zleca nowej ręcznej sesji największej czcionki. Istniejące przypadki automatyczne pozostają w regresji; T14 jest przyszłym scenariuszem odbioru urządzenia, a nie deklaracją wykonania tych testów teraz.

## Raport i zgłaszanie błędów

Minimalny wpis: `Txx / build / commit / iOS / urządzenie / A lub B / czas UTC / kroki / oczekiwane / rzeczywiste / PASS–FAIL–NIEWYKONANY / dowód`. Zrzuty ograniczyć do testowych danych. Nie przesyłać hasła, 2FA, tokenów, prywatnych kluczy, identyfikatorów iCloud ani dokładnego GPS w publicznym zgłoszeniu lub repo.

Kontakt wsparcia i adres feedback: **do podania przez właściciela przed dystrybucją**. Nie uzupełniać fikcyjnym adresem. Apple wymaga informacji o teście i adresu do feedback; pierwsza wersja dla zewnętrznych testerów wymaga procesu TestFlight App Review. Zaproszenia i wysłanie buildu dopiero po osobnej zgodzie. [Apple: TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/).

Proces moderacji powinien pokrywać filtrowanie, zgłaszanie, blokowanie, reakcję obsługi i opublikowany kontakt; usuwanie konta ma być dostępne w aplikacji. Uzgodnić też ostateczny charakter produktu z sekcją1.2, w tym zasadami dotyczącymi losowego/anonimowego czatu. Ten dokument nie potwierdza akceptacji przez Apple. [Apple: App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).

## Zakończenie i wycofanie próby

Po odbiorze zapisać dowody, zamknąć uprawnienia prób i rozliczyć własny inwentarz. Awaria izolacji kont, nieuprawnione treści lub niepewne usuwanie zatrzymują dystrybucję kolejnego buildu. Wyłączyć właściwą trasę/funkcję zgodnie z przygotowaną procedurą i zachować możliwość dokończenia erasure. Poprawkę wydać jako nowy sprawdzony build. Cofnięcie kodu nie jest zgodą na odtworzenie dawnych danych/sesji z kopii lub reset checkpointu.

Końcowy protokół musi zawierać wyniki wszystkich wymaganych bramek, jawne ograniczenia oraz wskazanie tego samego archiwum i backendu. Na dziś przygotowana jest instrukcja; wykonanie całego odbioru i gotowość TestFlight pozostają otwarte.

### Przygotowana diagnostyka zwykłego konta w Debug

Kontrolna kopia aplikacji ma używać podpisanej flagi `EchoesCloudKitIdentityCheck=true` i lokalnego wzorcowego `EchoesCloudKitServiceIdentitySHA256`. Nie dodawać ich do zwykłego pakietu lub Release. Tryb pozostaje tylko do odczytu po starcie z ikony; ma pierwszeństwo przed wcześniejszymi flagami prób, inicjalizuje nieaktywne usługi i nie uruchamia starego bootstrapu Firebase. Rzeczywisty hash pochodzi z lokalnego, uprzednio potwierdzonego konta operatora; nie jest kluczem ani podstawą autoryzacji. Sprzeczna konfiguracja ma zakończyć się błędem przed SDK.

Lokalnie sprawdzono dwa zimne starty oraz odmowę sprzecznych syntetycznych hashy na osobnym symulatorze CI. [Dowód](evidence/persistent-identity-debug-verification.json). Nie uruchomiono tej próby na zwykłym A lub B. Najpierw użytkownik kończy ręczne logowanie iCloud; następnie odczyt tożsamości, pozytywna kontrola prywatnej bazy i dopiero właściwe odmowy chronionych danych. Sama plansza diagnostyczna, błąd Apple lub brak dostępu do całego kontenera nie zaliczają ACL. Nie zmieniać konta głównego Maca/iPhone’a.
