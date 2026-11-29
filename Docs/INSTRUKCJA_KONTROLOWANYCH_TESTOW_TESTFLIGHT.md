# Instrukcja kontrolowanych testów TestFlight

Pierwszy przegląd: 28 listopada 2026, baza `6bbab1f`; aktualizacja warunków A/B i stanu R-04d: 29 listopada. Dokument przygotowuje odbiór i przekazanie wersji testerom. **Nie potwierdza gotowości buildu i nie upoważnia do publikacji, promocji schematu lub przekazywania kluczy.**

## Stan wejściowy

Zwykły `EchoApp` i Release nadal wybierają Firebase. Pełne składanie zależności `GatewayDevelopmentRuntime` jest objęte DEBUG. Klienci serwerowi i aktywacja bramki są obecnie ograniczone do Development; zmiana samej nazwy środowiska w plist nie tworzy wersji dystrybucyjnej. `Echo/Echo.entitlements` nie zawiera CloudKit. Lokalny preflight tego szablonu z Production zwrócił needs-configuration/exit2; nie badano w tej kontroli podpisanego archiwum ani profilu dystrybucyjnego.

Apple podaje, że aplikacje CloudKit dystrybuowane przez TestFlight korzystają ze środowiska Production. Dlatego zatwierdzona próba Development na iPhonie oraz lokalny unsigned Release nie zastępują konfiguracji wydania. Zmiany Production i upload są osobnymi operacjami wymagającymi przygotowanego zakresu. [Apple: Testing Your CloudKit App](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html).

Bieżące dowody i otwarte bramki: [ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md](ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md). [Jeden cykl konta Development zakończony](WYNIK_CYKLU_KONTA_DEVELOPMENT.md): rzeczywiste odnowienie po25,74h, usunięcie/revoke oraz wyłączenie dostępu i cleanup zaliczone. Nie obejmuje niepustego konta społecznościowego, dwóch zwykłych kont lub docelowego buildu.

## Warunki przekazania buildu

| Warunek | Stan obecny / wymagany dowód |
| --- | --- |
| R-02/R-03 pełne funkcje serwera | Query i transport plików mają częściowe realne dowody. Dołączyć pełny odbiór stron/granic, publikacji zdjęcia i chronionego odczytu w Runtime. |
| R-04 logowanie i sesje | Logowanie/code exchange, restart, krótka rotacja oraz [rzeczywisty refresh po25,74h i serwerowy revoke przy usunięciu](evidence/lifecycle-real-24h-renewal-and-closure.json) zaliczone. Odbiór ponownego użycia odwołanych praw i docelowego buildu nadal wymagany. |
| R-05 dwa zwykłe konta | Brak. Potrzebne odrębne konta iCloud/SIWA A oraz B bez ról serwisowych. Właściciel-administrator nie zastępuje żadnego z nich. |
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

## Warunki wiarygodnego A/B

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
| T12 — usuwanie konta | Usunąć wyłącznie własne konto z uzgodnionego inwentarza. Przerwać proces/sieć i wznowić ten sam bilet. | Brak nowej publikacji; publiczne treści i prywatny scope/caches czyszczone przez właściwe adaptery. Status osobno potwierdza dane, private ACK, zachowane tokeny Apple i konto lokalne. manual-required nie zalicza serwerowego revoke. Nie usuwać starszych nieprzypisanych profili. |
| T13 — hosting/retencja | W ograniczonej próbie technicznej zmierzyć alarm bez klienta, odzyskiwanie własnych zapisów i odtworzenie starego SQLite. Zmierzyć CPU/SQL/Free przy uzgodnionym obciążeniu. | Alarm wykonuje pracę i nie wskrzesza danych/sesji po PITR. Fizyczne usunięcie treści/plików ma rzeczywisty dowód lub status niepotwierdzony. Wyczerpanie Free zamyka funkcję, bez płatnego upgrade. |
| T14 — dostępność/sprzęt | VoiceOver, największy tekst, klawiatura, zredukowany ruch, słabsze urządzenie i dłuższa sesja. | Główne akcje i potwierdzenia dostępne; brak utraty szkicu i wyświetlenia danych w tle. Raport CPU/pamięci/baterii z fizycznego urządzenia. Sprzętowe skipy pozostają niewykonane do takiego dowodu. |

## Raport i zgłaszanie błędów

Minimalny wpis: `Txx / build / commit / iOS / urządzenie / A lub B / czas UTC / kroki / oczekiwane / rzeczywiste / PASS–FAIL–NIEWYKONANY / dowód`. Zrzuty ograniczyć do testowych danych. Nie przesyłać hasła, 2FA, tokenów, prywatnych kluczy, identyfikatorów iCloud ani dokładnego GPS w publicznym zgłoszeniu lub repo.

Kontakt wsparcia i adres feedback: **do podania przez właściciela przed dystrybucją**. Nie uzupełniać fikcyjnym adresem. Apple wymaga informacji o teście i adresu do feedback; pierwsza wersja dla zewnętrznych testerów wymaga procesu TestFlight App Review. Zaproszenia i wysłanie buildu dopiero po osobnej zgodzie. [Apple: TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/).

Proces moderacji powinien pokrywać filtrowanie, zgłaszanie, blokowanie, reakcję obsługi i opublikowany kontakt; usuwanie konta ma być dostępne w aplikacji. Uzgodnić też ostateczny charakter produktu z sekcją1.2, w tym zasadami dotyczącymi losowego/anonimowego czatu. Ten dokument nie potwierdza akceptacji przez Apple. [Apple: App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).

## Zakończenie i wycofanie próby

Po odbiorze zapisać dowody, zamknąć uprawnienia prób i rozliczyć własny inwentarz. Awaria izolacji kont, nieuprawnione treści lub niepewne usuwanie zatrzymują dystrybucję kolejnego buildu. Wyłączyć właściwą trasę/funkcję zgodnie z przygotowaną procedurą i zachować możliwość dokończenia erasure. Poprawkę wydać jako nowy sprawdzony build. Cofnięcie kodu nie jest zgodą na odtworzenie dawnych danych/sesji z kopii lub reset checkpointu.

Końcowy protokół musi zawierać wyniki wszystkich wymaganych bramek, jawne ograniczenia oraz wskazanie tego samego archiwum i backendu. Na dziś przygotowana jest instrukcja; wykonanie całego odbioru i gotowość TestFlight pozostają otwarte.
