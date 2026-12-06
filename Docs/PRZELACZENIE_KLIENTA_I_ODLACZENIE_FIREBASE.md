# Końcowe przełączenie klienta i odłączenie Firebase

Audyt źródeł z 2 grudnia 2026, baza `d8793ea`. [Inwentarz i SHA źródeł](evidence/client-cutover-source-inventory.json). Wykonano odczyt kodu, ustawień projektu i plików uprawnień. Nie przełączono aplikacji, nie usunięto SDK, nie zmieniono usług ani danych. Ten dokument konkretyzuje pozostały R-09/CK-06 i wymagania Release; nie zalicza ich odbioru.

## Przygotowana jawna kompozycja — 3 grudnia

Po audycie usunięto domyślnego klienta i wewnętrzną fabrykę Firebase z `AppServices`. Zwykły `EchoApp` przekazuje teraz `FirebaseCommunityAPI()` jawnie. Brak argumentu nie wybierze starego backendu automatycznie — będzie błędem kompilacji. Konstruktor natywnej sesji i demo zachowały swoich klientów. Poniższa tabela opisuje bazę pierwotnego audytu; ten mały etap nie odłącza jeszcze SDK ani nie przełącza zwykłego klienta.

[Weryfikacja](evidence/explicit-community-client-verification.json): poprawne unsigned Release, kompilacja Debug i dwie oryginalne metody UI na iOS 26.4 przy standardowym tekście (2/2, bez skip/retry), ścisły format dwóch zmienionych plików, zachowany projekt właściciela. Nie wykonywano rzeczywistych żądań Firebase/CloudKit. Pełny CI tej zmiany jest oddzielnym następnym odbiorem.

## Przygotowane środowiska klienta — 6 grudnia

[Przygotowano jawne środowiska klienta](evidence/client-environment-local-verification.json): mapa/zdjęcia/zgłoszenia i ich zakresy sprawdzają zgodność deklaracji bramki z CloudKit; edytor także origin podglądu. Sesje Production mają osobny zakres Keychain, zachowano adres Development. Konfiguracja przyszłej aplikacji pochodzi wyłącznie z paczki i odrzuca mieszanie trybów. 880 raportowanych testów / dwa sprzętowe pominięcia / zero błędów, Debug i Release bez podpisu poprawne. Zwykły Root, runtime DEBUG, serwer i podpisy pozostają do przełączenia; Production i usługi nie zostały uruchomione. Nowy pełny zdalny CI nadal wymagany.

`GatewayConfiguration` zawiera teraz jawne środowisko. Domyślne Development zachowuje zgodność istniejących wywołań; Production musi zostać wybrane jawnie. Osiem konstruktorów społeczności/zdjęć/zgłoszeń oraz `GatewayCommunityScope` odrzuca różne środowiska i obcy kontener. Edytor wymaga zgodności kontrolera i podglądu, także ich origin. Prywatne scope i dyskowe skróty już zawierały środowisko; rzeczywisty zapis do lokalnego cache potwierdził izolację tej samej tożsamości i origin między Development/Production oraz odcięcie poprzedniej dzierżawy.

`KeychainGatewaySessionStorage` wybiera osobną usługę Production. Adres Development, hash origin, rozmiar i ochrona wpisów pozostają zgodne. Test adresów nie stanowi próby sprzętowego Keychain lub szyfrowania. `GatewayApplicationConfiguration` odczytuje wyłącznie klucz `EchoesGatewayApplication` z paczki: enabled/origin/container/environment, z wymaganym Production i właściwym Bundle ID. Odrzuca brak/nieprawidłowe pola, inne środowisko/kontener/origin oraz konfigurację Development lub aktywne flagi trial. Nie używa launch env, linków lub odpowiedzi HTTP. Ten typ nie jest jeszcze wybierany przez EchoApp i nie weryfikuje prawdziwego podpisu lub środowiska serwera.

Pierwsza kompilacja nowych testów wskazała dwa brakujące `try` w fixture; poprawiono je przed pełnym zaliczonym przebiegiem. Nie zmieniono istniejącego aktywatora prób, ich dat, backendu, workflow, 106 metod UI ani projektu właściciela. Nie ponawiano testów UI lub niezmienionego backendu. Następny etap: wspólny runtime/start aplikacji, z zachowaniem ograniczeń Development oraz osobną konfiguracją backendu wydania; dopiero po wymaganym odbiorze końcowy R-09.

## Wspólny runtime — 6 grudnia

[Wspólny runtime natywny](evidence/shared-native-runtime-local-verification.json) kompiluje się w Debug i Release. Osobne typowane wejścia zachowują ograniczoną próbę Development i przyjmują konfigurację przyszłej aplikacji. Pierwotna definicja aktywacji Development jest bajtowo zachowana; wspólne adaptery nadal odrzucają wywołania i spóźnione odpowiedzi po terminie. 886 raportowanych testów / dwa sprzętowe pominięcia / zero błędów; sześć nowych testów, obie kompilacje i format poprawne. Zwykły Root nadal korzysta z Firebase, ekran logowania pozostaje DEBUG, serwer Development; tryb kompilacji odrzuca mieszanie środowisk przed utworzeniem źródeł natywnych; przełączenie klienta i odbiór wydania pozostają otwarte. CI161 sprawdza poprzedni `d8b7e38`, więc nie jest odbiorem nowego runtime.

`GatewayApplicationRuntime` obejmuje dotychczasową kompozycję sesji, profilu prywatnego, społeczności, zdjęć, zgłoszeń i usuwania. Debug zachowuje alias `GatewayDevelopmentRuntime` oraz dotychczasowy konstruktor czytający wyłącznie konfigurację Development z paczki. Konstruktor aplikacji przyjmuje już zweryfikowany `GatewayApplicationConfiguration`. Oba delegują do jednej kompozycji; po zweryfikowaniu wejścia ciało konstruowania usług jest zgodne z poprzednim po odjęciu formatowania. Nie wykonano zamiany środowiska przez tekst z żądania, link lub launch env.

`GatewayRuntimeActivation` rozdziela czas życia obu trybów. Wydanie nie dziedziczy tygodniowego limitu próby; nadal obowiązują sesje, uprawnienia dostawców i kontrola konta. Trzy adaptery aktywacji przyjmują tę politykę, z zachowaniem dawnych przeciążeń Development. Sześć nowych testów sprawdza 13 operacji przed/po terminie, oba tryby, origin i spóźnioną odpowiedź społeczności. Nie jest to rzeczywista próba nowego kodu na usługach.

Następny etap: zwykły ekran/root logowania, konfiguracja backendu wydania i właściwe podpisy, następnie wymagany rzeczywisty odbiór przed końcowym odłączeniem Firebase. Nie publikowano Production lub TestFlight. Wyniki CI161 dotyczą wyłącznie poprzedniej wersji; nowego etapu nie przypisujemy do jej zdalnego statusu.

## Wspólny ekran konta — 6 grudnia

[Wspólny ekran konta i logowania](evidence/account-root-local-verification.json) jest dostępny w Debug i Release, z zachowanym wejściem diagnostycznym i zakresem prób Development. Oddzielono oznaczenie testu od używania nowego backendu, aby bariery i usuwanie działały także dla Production. Zwykła prezentacja nie pokazuje identyfikatora testowego ani narzędzi moderacji. Dwa nowe testy oraz trzy istniejące standardowe scenariusze przeszły 5/5, bez skip/retry; Release poprawny i zrzuty obejrzane. Zachowano wszystkie 106 oryginalnych ciał testów, łącznie są 108 metod. Zwykły domyślny start pozostaje Firebase; backend wydania, podpisy, rzeczywiste bramki i końcowy cutover nadal wymagane.

`GatewayAccountRootView` jest wspólną nawigacją konta. Debug zachowuje `GatewayAuthCheckView` jako cienkie wejście diagnostyczne. Przygotowany zwykły root ma nazwę Echoes i czytelny brak konfiguracji, bez przejścia do starego klienta. Fabryka jest wybierana przez kompilację: Debug zachowuje ograniczoną konfigurację Development, Release czyta `GatewayApplicationConfiguration`. Flagi zakresu próby nadal ograniczają funkcje także przy zwykłym wyglądzie. Okno prezentacji Apple i widok usuwania są wspólne; syntetyczny tryb usuwania pozostaje tylko DEBUG. Linki moderatora są widoczne w interfejsie Development, a serwer nadal sam sprawdza uprawnienia. To nie odbiór produkcyjnej obsługi moderacji.

`AppServices.nativeEnvironment` rozdziela używanie nowego backendu od bannera Development. `usesGateway` steruje unieważnianiem i drogą usuwania w obu środowiskach; `isGatewayDevelopment` pozostaje wyłącznie oznaczeniem testu. Runtime przekazuje własne zweryfikowane środowisko. Onboarding nie nazywa natywnego konta anonimowym Firebase, a ustawienia ujawniają dokładną pozycję u pośrednika przy odczycie okolicy także z ukrytym profilem. Wejście „Konto i usuwanie danych” jest nawigacją, bez roli destrukcyjnej; potwierdzenie usunięcia nadal odbywa się w ekranie usuwania.

Pierwsza kompilacja wykazała brak widoku usuwania w Release; udostępniono go bez trybu syntetycznego. Pierwszy UI dał 3/5 przez złą kategorię AX w dwóch nowych sprawdzeniach. Hierarchia i zrzuty potwierdziły tekst, nie kontener; poprawiono zapytanie. Pełne pięć i Release przeszły, a po ostatecznym oddzieleniu menu jeszcze raz przyjęto ten sam pełny zakres na zamrożonych źródłach. Nie pominięto testów, nie usunięto asercji i nie zmieniono starych 106 ciał lub limitów. Nowy zakres to 108 metod, bez zmiany workflow.

Domyślny `EchoApp` nadal wskazuje Firebase. Nowy ekran jest przygotowany i sprawdzony przez osobne wejście DEBUG bez aktywnej konfiguracji; nie podłączono produkcyjnych usług lub danych. Końcowy wybór nowego root i odłączenie SDK pozostają po niezbędnym rzeczywistym odbiorze.

## Przygotowane środowiska serwera — 6 grudnia

[Rozdzielono także backend i żądania aplikacji](SRODOWISKA_BRAMKI_I_KLIENTA.md): jawny tryb przyszłej aplikacji, osobny nazwany SQLite/checkpoint, trwałe powiązanie stanu oraz odrzucanie niezgodnego środowiska HTTP. Development zachowuje ograniczone okna i nazwy prób. Lokalnie 1057/1057 na Node 22 i Node 24, 891 raportowanych testów Swift / dwa sprzętowe pominięcia / zero błędów; Debug i Release bez podpisu oraz format poprawne. Nie wdrożono usług lub kluczy Production, nie przełączono zwykłego klienta i nie zaliczono A/B lub pełnego wydania. [Dowody](evidence/backend-environment-local-verification.json).

Nowy nagłówek wymaga zgodnej wersji aplikacji i serwera w następnej próbie Development. Nie ma obejścia dla starego klienta. Bieżące konfiguracje wdrożeniowe pozostają nieaktywne i nie wskazują Production. Rzeczywista rola/klucz Production, podpisane archiwum, zwykłe konta i końcowy cutover pozostają do odbioru.

## Stan w bazie audytu


| Miejsce | Aktualne zachowanie | Zakres końcowej zmiany |
| --- | --- | --- |
| `Echo/EchoApp.swift` | Zwykły start wywołuje `configureFirebase()` i tworzy `AppServices()`. Release pokazuje `ContentView`. Cztery importy Firebase, konfiguracja emulatora i fabryka App Check są w tym pliku. | Zwykły start nowej sesji Apple/Gateway; brak inicjalizacji Firebase, jego factory i domyślnej ścieżki awaryjnej do starego providera. Diagnostyka i demonstracja pozostają oddzielone od wydania. |
| `Echo/Services/AppServices.swift` | Konstruktor domyślny wybiera `FirebaseCommunityAPI`. Natywna prezentacja dostaje gotową sesję i osobny profil; nie używa starych preferencji. | Wymagana jawna kompozycja nowego klienta. Zachować odcinanie starej prezentacji, GPS, muzyki, cache i journalów po zmianie konta. Nie przypisywać dawnych danych anonimowego UID do konta Apple automatycznie. |
| `Echo/Services/CommunityAPI.swift` | Jedyny drugi plik z importami Firebase; loguje anonimowo i wywołuje Functions. | Po odbiorze nowej ścieżki wycofać ten adapter z aplikacji. Współdzielone błędy lub modele zachować w neutralnym miejscu, jeżeli nadal mają użytkowników. |
| `GatewayDevelopmentRuntime.swift` i `GatewayAuthCheckView.swift` | Całe pliki są pod `#if DEBUG`; ekran logowania i kompozycja służą kontrolowanej próbie. | Przygotować zwykły runtime i ekran logowania dostępne w Release. Nie publikować ekranów diagnostycznych ani przenosić ich flag uruchomienia do zwykłego wejścia. |
| `GatewayDevelopmentActivation.swift` | Konfiguracja z podpisanej paczki wymusza Development oraz termin do 7 dni; brak lub wygaśnięcie zamyka dostęp. | Oddzielna konfiguracja wydania musi wiązać właściwy origin, kontener i środowisko. Zachować obecne ograniczenia prób; nie usuwać ich globalnie. Tygodniowy termin próby nie stanowi docelowego cyklu życia opublikowanej aplikacji. |
| `gateway-runtime.mjs`, `cloudkit-request.mjs`, `cloudkit-public-client.mjs`, `cloudkit-avatar-assets.mjs` | Serwer odrzuca inne środowisko niż Development. Signer buduje ścieżkę `/development/public/`; runtime także wymaga wygasającej aktywacji do 7 dni. | Przygotować i lokalnie zweryfikować odrębny tryb wydania, granice środowisk i dostęp. Zmiana samego Info.plist telefonu nie przygotuje serwera Production. Żadna wartość z żądania klienta nie może wybierać serwerowego środowiska lub klucza. |
| `Echo/Echo.entitlements` / `Echo/Echo-Debug.entitlements` | Release ma Sign in with Apple i uprawnienie używane przez Firebase App Attest; nie ma CloudKit. Debug ma CloudKit Development i Sign in with Apple. | Docelowe podpisy, profil i rzeczywiste uprawnienia paczki muszą odpowiadać środowisku. Sam plik w repozytorium lub unsigned build nie dowodzi poprawnego profilu dystrybucyjnego. |
| `Echoes.xcodeproj/project.pbxproj` | Trzy produkty Firebase: Auth, Functions i AppCheck oraz zdalny pakiet. Projekt ma zachowane zmiany właściciela poza commitem. | Usunąć wyłącznie powiązania SDK i niepotrzebne ustawienia, zachowując pozostałe zmiany użytkownika oraz lokalne moduły aplikacji. Przygotować różnicę względem faktycznego projektu, nie nadpisywać go kopią roboczą. |
| `Package.resolved` | 13 wpisów rozwiązanych pakietów, m.in. Firebase i zależności Google. | Ponownie rozwiązać graf po odłączeniu pakietu. Sama obecność pinu nie dowodzi, że moduł Analytics lub pomiar reklam jest linkowany albo zbiera dane. Oceniać wynik linkowania i archiwum. |
| `Echo/GoogleService-Info.plist` | Lokalny plik istnieje i jest zignorowany przez Git. Audyt nie odczytał ani nie opublikował jego zawartości. | Wykluczyć niepotrzebny zasób z nowej paczki i sprawdzić archiwum. Lokalnego pliku i dawnych danych nie kasować automatycznie. |

## Środowiska i TestFlight

Apple wskazuje, że aplikacje dystrybuowane przez TestFlight korzystają z CloudKit Production. Rozdziela również schemat i dane Development/Production; wdrożenie schematu nie kopiuje rekordów. [Testowanie aplikacji CloudKit](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html), [środowiska CloudKit](https://developer.apple.com/library/archive/documentation/General/Conceptual/iCloudDesignGuide/DesigningforCloudKit/DesigningforCloudKit.html).

Natywna prywatna baza, backend publiczny i zakresy Keychain/journalów muszą więc używać zgodnej konfiguracji. Development nie może stać się zapasowym backendem Release. Przed przyszłą aktywacją potrzebne są właściwe uprawnienia, schemat, role, klucze i infrastruktura oraz ich rzeczywisty odbiór. Nie zakładać, że dowód lub uprawnienie z Development automatycznie obowiązuje w Production. SIWA nie ma takiego samego rozdziału środowisk jak CloudKit.

Nie przeprowadzono żadnej promocji, rejestracji, transferu sekretów lub publikacji. Wymagany zakres Production przygotowuje się po odbiorze niezbędnych funkcji i przedstawia właścicielowi przed wykonaniem. Ten audyt nie zmienia wcześniejszych zgód lub wygasłych okien.

## Granice danych i zabezpieczeń przy przełączeniu

Stare UID Firebase, lokalne preferencje i `private-profile.v1` nie są dowodem własności nowego konta Apple. Pozostają zachowane; automatyczny import lub usuwanie wymagają oddzielnego rozstrzygnięcia. Wylogowanie i zmiana konta mają odcinać stare odpowiedzi i widoki; istniejące zakresy konta/środowiska w tokenach, profilach, zdjęciach i journalach muszą przetrwać refaktor.

Usunięcie SDK usuwa również Firebase App Check i jego implementację App Attest. Obecna bramka stosuje własne uwierzytelnienie Apple, sesje, limity i kontrole dostępu; nie należy nazywać ich automatycznie atestacją urządzenia. Pozostaje ujawnione ograniczenie: dystans opiera się na współrzędnych zadeklarowanych przez klienta. Pozycja trafia do bramki także przy odczycie okolicy z ukrytym profilem, a własna niepewna wiadomość zawiera współrzędne w chronionym Keychain. Teksty prywatności muszą odpowiadać tej rzeczywistości.

Backend Node, reguły, indeksy, konfiguracja TTL i stare Firebase pozostają osobnym zakresem. Po zachowaniu punktu powrotu można przygotować ich wycofanie z aktywnego projektu/CI zgodnie z CK-06. Usunięcie zależności iOS nie upoważnia do wdrożenia nowych reguł, zamknięcia usług lub usunięcia kont i danych na serwerze.

## Dowody wymagane przy odbiorze R-09

1. Zaliczone niezbędne funkcje rzeczywistego Development, izolacja zwykłych A/B i pozostałe warunki z [mapy odbioru](ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md). Otwartych bramek nie zastępuje nowy zielony CI.
2. Jawny wybór konfiguracji klienta i serwera, testy mieszanych środowisk i odmowy nieprawidłowego origin/klucza/sesji; osobne bezpieczne tryby Development i wydania. Tryb demonstracyjny nie wymaga Firebase, Apple, GPS ani sieci.
3. Rzeczywista ścieżka start → SIWA → prywatny profil → mapa/czat → wylogowanie/usunięcie, również po restarcie i bez sieci, w docelowej kompozycji. Weryfikacja Debug i Release, bez powrotu do anonimowego Firebase po błędzie.
4. Czyste rozwiązanie zależności i obie kompilacje; brak Firebase w linkowaniu aplikacji i zbędnych zasobów w paczce. Ocena manifestów i raportu prywatności rzeczywistego archiwum. Sam `otool -L` nie wyklucza statycznie linkowanych bibliotek.
5. Zgodne podpisy, profil i uprawnienia finalnego archiwum; odbiór właściwego środowiska po konkretnych zgodach. Rzeczywiste TestFlight pozostaje po przygotowaniu i zatwierdzeniu odpowiedniego zakresu, nie wynika z pusha Git.
6. Udokumentowany punkt powrotu klienta i zachowanie dawnych danych. Cofnięcie klienta nie cofa schematu CloudKit ani skutków operacji serwerowych. Końcowy kontakt, moderacja i opisy prywatności nadal wymagają R-08.

Inwentarz nie wymagał nowej kompilacji lub testów, ponieważ nie zmieniono implementacji. Obecny CI149 dotyczy osobno zmienionej puli maszyn; nie jest testem tego przyszłego przełączenia.


## Kandydat klienta — 6 grudnia

W oddzielnej gałęzi `codex/cloudkit-cutover-candidate` przygotowano wykonanie części klienckiej: zwykły Root, usunięty adapter i trzy produkty Firebase wraz z pinami, usunięta inicjalizacja/App Check, wykluczona stara konfiguracja Google, szablon CloudKit Production dla Release i zachowane demo Debug. Nie zastosowano tego na gałęzi migracji. Backend/reguły/CLI oraz ich CI pozostają do końcowego wycofania po odbiorze.

[Wyniki lokalne](evidence/client-cutover-candidate-local-verification.json): czysty unsigned Release oraz końcowe5/5UI; pełny CI i rzeczywisty docelowy przepływ niezaliczone. Wymagania R-09 powyżej nie ulegają zmianie. Samo przygotowanie kodu nie jest zgodą na Production/TestFlight ani usuwanie starych danych. Punkt powrotu klienta b04c0e1.


Końcowy zakres kandydata zachowuje jawne ECHOES_GATEWAY_AUTH_CHECK również przy fladze pełnej próby społecznościowej; zwykły start prowadzi do wspólnego Root. Przeniesiono identyczną poprawkę wszystkich błędów atomic CloudKit z9dbde31. Końcowy unsignedRelease i5wybranychUI bez retry są poprawne. Błąd potwierdzenia moderatora zCI164 nie wystąpił; jego przyczyna nadal nieustalona. Nowe zrzuty zwykłego wejścia, potwierdzenia moderatora i wyniku superseded obejrzano; nie uruchamiano manualnej największej czcionki. Nie włączono backendu, konfiguracji docelowej ani Production. Ten kandydat nadal nie zastępuje wymaganego R-05/R-06/R-07/R-08.
