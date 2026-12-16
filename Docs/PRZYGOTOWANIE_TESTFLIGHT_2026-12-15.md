# Echoes przed TestFlight

## 16 grudnia — profil, podpis i eksport lokalny

Profil „Echoes App Store Connect” dla `mpvEcho.Echo` utworzono na istniejącym Apple Distribution. Profil jest ważny do 18 maja 2027, a pliki skompilowano z `c85cebd` na Xcode 27.1. Ustawienia podpisu Release zmieniono wyłącznie w kopii wydania. `ARCHIVE SUCCEEDED` oraz `EXPORT SUCCEEDED` dotyczą lokalnego podpisania i eksportu 1.0, build 1. Kontrole potwierdziły podpis archiwum i IPA, profil App Store, wyłączony debug, Sign in with Apple, konkretne uprawnienie CloudKit Production, arm64, zgodność z dSYM archiwum oraz brak Firebase, znaczników lokalnych pinezek Debug i plików kluczy w IPA. Aplikacja w pakiecie nie ma aktywnego adresu bramki Production. Pliku nie wysłano do Apple.

Pakiet z aktualnego kodu bramki ma nazwę `echoes-community-production`, wyłączoną trasę i flagi oraz własny identyfikator wdrożenia i oddzielną instancję SQLite w konfiguracji. Adres wsparcia to `echoes.support@proton.me`. Nie wdrożono usługi, nie przypisano kluczy ani nie uruchomiono checkpointu. Lokalny workerd z zablokowanym ruchem wychodzącym potwierdził `/health` HTTP 200 i odmowę logowania HTTP 503 z `GATEWAY_DISABLED`.

Świeże eksporty z konsoli Apple dla `iCloud.mpvEcho.Echo` w zespole `22YC9RAP4P` porównano po zalogowaniu. Development ma 14 typów i dwie role. Eksport jest bajtowo zgodny z referencją z 6 grudnia (`64a263225972b9b9bd2c1956a9d4b4101e53e3ddd12f4c8dfc587db50aa2ac06`). Production ma tylko systemowy typ `Users`, z identycznymi polami i prawami jak w Development (`60fec48392126eab598a05dbe0f7f9557494a992df8fb62295ccd3752a7768db`). W Development sześć podstawowych typów publicznych i dwa typy prywatnego profilu mają w bazie publicznej prawa tylko dla `EchoesCommunityService`. Wymagane indeksy mapy i czatu przechodzą porównanie z zapytaniami bramki.

Podgląd `Confirm Deployment` pokazał 13 tworzonych typów, 41 indeksów w pięciu grupach oraz dwie role. Zawiera trzy definicje zdjęć i dwie definicje diagnostyczne. Konsola przedstawia jeden zestaw bez wyboru pojedynczych typów. Publikacja schematu kopiuje definicje i indeksy, a istniejące rekordy Development pozostają w swoim środowisku. Typów i pól dodanych do Production nie można później usunąć. [Dokumentacja Apple](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema).

Po zatwierdzeniu zakresu 16 grudnia Apple potwierdziło wdrożenie schematu do Production. Świeży eksport ma SHA-256 `64a263225972b9b9bd2c1956a9d4b4101e53e3ddd12f4c8dfc587db50aa2ac06` i jest bajtowo identyczny z zatwierdzonym Development. Porównanie potwierdziło 13 dodanych typów, 41 indeksów, dwie role, zgodne pola i uprawnienia oraz zachowany systemowy typ `Users`. Operacja obejmowała wyłącznie schemat. Następny etap to odrębna bramka z konfiguracją Production, jej checkpoint i podpisany build z docelowym adresem.

Sumy SHA-256 lokalnych plików:

| Plik | SHA-256 |
| --- | --- |
| Archiwum `.xcarchive.zip` | `f118c8aa12dacae1c33d3b6b42571f554fb844083eafd1ddac855f41a273a2eb` |
| Eksport `Echoes.ipa` | `d03347ece6e4310d8339364c793d7df49b0a4e1bfdc86ef66f2fe1a613a2ccbb` |
| Pakiet nieaktywnej bramki Production | `918f0164ca0c1667ed5548bc5a98caec9c9aed49833e79e5f60dcefd9bff7200` |

## 16 grudnia — podpisany kandydat z adresem wydania

Lokalny kandydat Echoes 1.0, build 2 ma adres `https://echoes-community-production.2rnd2bt6rd.workers.dev` zapisany w podpisanym `Info.plist`. Weryfikacja archiwum i lokalnego eksportu potwierdziła podpis dystrybucyjny, Sign in with Apple, CloudKit Production i właściwy build. Adres jest zaplanowany w osobnej usłudze, której działanie trzeba jeszcze potwierdzić. Plik IPA ma SHA-256 `6e56ad7d4026541261dd0c20a5760f6083518a618f9a8ec778fa2648464a2168`. Przeszło 19 istniejących lokalnych testów izolacji bramki. Pierwszy przebieg bez prawa nasłuchu lokalnego zatrzymał trzy testy workerd przed ich wykonaniem. Po uruchomieniu z uprawnieniami do lokalnego portu cały zestaw przeszedł.

Zakres przygotowanego Workera obejmuje własne SQLite, oddzielną nazwę checkpointu, trzy moduły i ustawienia Production z wyłączonymi funkcjami. Lokalnie powstała para klucza CloudKit Production, oczekująca na decyzję o rejestracji. Prywatne dane klucza pozostają poza repozytorium i poza Cloudflare.

Signed-in App Store Connect nie ma jeszcze rekordu Echoes. Próba otwarcia formularza New App wyświetliła `Agreement Update` wskazujące zaktualizowaną Paid Applications Agreement. W Business Free Apps Agreement jest aktywna, a Paid Apps Agreement ma status `Active (New Agreement Available)`. Dalsza decyzja o umowie należy do właściciela konta. Aplikacji nie przesłano do Apple.

## 16 grudnia — rekord aplikacji i oddzielna bramka Production

Po przyjęciu umowy przez właściciela App Store Connect pokazuje obie umowy jako aktywne. Utworzono rekord Echoes dla iOS, `mpvEcho.Echo`, z językiem polskim, SKU `echoes-ios` i ograniczonym dostępem. Zakładka [TestFlight](https://appstoreconnect.apple.com/teams/3f4c3b35-57cf-4a39-89eb-4c46c7edf49d/apps/6848108925/testflight) pokazuje `No Builds`. Podpisany build 2 pozostaje lokalnie.

Zarejestrowano odrębną parę klucza serwerowego w CloudKit Production. Apple przyjęło podpisany, precyzyjny odczyt wybranego checkpointu i zwróciło `NOT_FOUND`, zgodnie ze stanem przed inicjalizacją. Potwierdza to odczyt podpisanym kluczem. Uprawnienie do zapisu pozostaje do weryfikacji. Nie utworzono rekordów ani nie przypisano roli w Production.

Na Workers Free utworzono `echoes-community-production` z nowym namespace SQLite. Tymczasowa trasa domyślnej odpowiedzi Hello World została wyłączona przed wdrożeniem właściwego kodu. Wersja `cc268408-4836-4337-a541-9d3a9d505aee` ma oddzielną instancję Production i wyłączone flagi funkcjonalne, trasę workers.dev i podglądy. Odczyt zwrotny potwierdził zgodność wszystkich trzech modułów, w tym dwóch WASM, z lokalnymi sumami SHA-256. Cloudflare nie otrzymało sekretów. Tymczasowy token wdrożeniowy ograniczony do tego Workera został unieważniony, a jego wpis zniknął z panelu. Dotychczasowy Worker Development pozostaje dostępny.

Podpisany build wskazuje na adres nowej bramki. Gotowość dla testerów wymaga uruchomienia tej trasy, potwierdzenia zapisu i odczytu checkpointu oraz przejścia do wyzwania Apple. Wysyłka podpisanego buildu do TestFlight jest zatwierdzona po pomyślnej weryfikacji bramki. Zdjęcia, zaproszenia dla testerów i zgłoszenie do App Review są poza tym etapem.

## 16 grudnia — działająca bramka Production

W odrębnym Workerze na Free zapisano pięć zatwierdzonych sekretów. Odczyt ustawień potwierdził tryb Production, istniejące oddzielne SQLite i wyłączone podglądy oraz zdjęcia. Pierwsze wyzwanie zwróciło `GATEWAY_DISABLED` przed inicjalizacją SQLite. Identyfikator klucza odnowienia przekraczał limit 16 znaków. Trasę wyłączono, a poprawkę samej nazwy przy zachowaniu tego samego materiału klucza sprawdzono na pełnym lokalnym starcie z pustym SQLite. Ponowne wyzwanie zwróciło spodziewane `PUBLIC_REGISTRY_UNVERIFIED` przed inicjalizacją checkpointu.

Data Studio potwierdziło właściwe wdrożenie i zero kont oraz rekordów społecznościowych. Ograniczony token wdrożeniowy otrzymał HTTP 403 od API SQL, więc odczyt wykonano w panelu tej konkretnej instancji. CloudKit początkowo odrzuciło zapis `ACCESS_DENIED`. Podpisane odczyty `users/caller` wskazały tego samego właściciela kluczy Development i Production. W publicznej bazie Production przypisano wyłącznie temu kontu istniejącą rolę `EchoesCommunityService`.

Utworzono jeden checkpoint pustego rejestru. Odczyt z CloudKit potwierdził zgodność wartości i tagu. Bramka potwierdziła `/health` HTTP 200, odrzuciła nagłówek Development kodem HTTP 409 i zwróciła poprawne wyzwanie logowania w Production z HTTP 200. Jego obsługa oznaczyła checkpoint jako potwierdzony w SQLite. Liczniki kont i treści pozostały na zero. Jest to odbiór infrastruktury i pierwszej fazy logowania. Pełny przebieg z kontem Apple, mapą i czatem pozostaje do sprawdzenia w becie. Tymczasowy token wdrożeniowy unieważniono i usunięto jego lokalny plik. Trasa bramki Production działa na Workers Free.

## 16 grudnia — wysłanie build 2 do TestFlight

Xcode przesłał Echoes 1.0, build 2 do App Store Connect. O 13:18:59 czasu polskiego zwrócił `Upload succeeded` oraz `EXPORT SUCCEEDED` i potwierdził rozpoczęcie przetwarzania przez Apple. Opcje zachowały numer 2 i wyłączyły ograniczenie „TestFlight Internal Only”, aby można było później wybrać ten sam build do zgłoszenia w App Store. Na tym etapie nie wysłano zaproszeń ani zgłoszenia do App Review.

Po przetworzeniu Apple pokazało [build 2](https://appstoreconnect.apple.com/teams/3f4c3b35-57cf-4a39-89eb-4c46c7edf49d/apps/6848108925/testflight/ios/685a402f-e193-4e1f-95c4-e8c4582b4cbe) ze statusem `Missing Compliance`. Pakiet korzysta z mechanizmów systemowych iOS. W podpisanej binarce potwierdzono powiązania z CryptoKit i Security, a w dołączonym MapLibre powiązania z NSURLSession oraz Security. Odczyt symboli MapLibre i przegląd zależności pakietu nie wykazały dodatkowej implementacji szyfrowania. W podpisanym `Info.plist` brakuje klucza `ITSAppUsesNonExemptEncryption`, dlatego panel wymaga odpowiedzi. Przygotowano odpowiedź „None of the algorithms mentioned above”, odnoszącą się do algorytmów poza systemem Apple. Zapisany stan opisano poniżej. [Dokumentacja Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption).

## 16 grudnia — gotowość buildu 2 do testów wewnętrznych

Po zgodzie właściciela zapisano w App Store Connect odpowiedź „None of the algorithms mentioned above” dla buildu 2. Status `Missing Compliance` zniknął. Build można wybrać do testów. W grupie [Echoes – testy wewnętrzne](https://appstoreconnect.apple.com/teams/3f4c3b35-57cf-4a39-89eb-4c46c7edf49d/apps/6848108925/testflight/groups/8938a58d-c200-42d7-b3f4-8967ded10343) widnieje Echoes 1.0, build 2 ze statusem `Ready to Test` i ważnością 90 dni w dniu weryfikacji. Grupa korzysta z ręcznego dodawania buildów.

Po odświeżeniu potwierdzono polską notatkę „What to Test” z logowaniem Apple, pseudonimem, mapą, trybem duszka, czatem i kontaktem `echoes.support@proton.me`. Po zgodzie właściciela wysłano jedno zaproszenie, wyłącznie na jego istniejące konto App Store Connect. Po odświeżeniu panel potwierdził jednego testera ze statusem `Invited` i jeden build w grupie. App Store Connect potwierdził następnie `Installed 1.0 (2)` na iPhonie 15 Pro z iOS 27.2.1 w grupie z jednym testerem. Kontrola działającej bramki Production zwróciła HTTP 200. Właściciel potwierdził działanie mapy i pseudonimu, a mapa była bez pinezek innych osób. Po całkowitym zamknięciu Echoes z przełącznika aplikacji i ponownym uruchomieniu właściciel potwierdził zachowaną sesję oraz ten sam pseudonim. Podstawowa próba buildu 2 na jednym iPhonie przeszła. Wzajemną widoczność i czat między zwykłymi kontami sprawdzimy w odłożonej próbie dwóch kont.

Odczyt czterech znanych syntetycznych rekordów w CloudKit Development potwierdził komplet 4/4 zgodny z inwentarzem. Trzy wcześniejsze pinezki w promieniu 3 km i czwarta kontrolna istnieją w Development. Build TestFlight korzysta z osobnego Production, więc widoczność tych pinezek nie należy do kryteriów próby jednego konta. Odczyt nie zmienił rekordów.

## 15 grudnia — wcześniejsza regresja i przygotowanie

15 grudnia 2026. Archiwum iOS powstało z czystego commitu `2a3a44a`. Poprawki z tej sesji dotyczą bramki i testów UI. Źródła aplikacji w archiwum odpowiadają najnowszym źródłom iOS.

## Regresja i Cloudflare

- Przeszło 1137 testów bramki na Node 24, 42 testy EchoesCore, 964 testy EchoesCloudKit i 34 testy narzędzi Pythona. Zestaw bramki obejmował odtworzenie starszego SQLite z aktualnym checkpointem CloudKit w modelu testowym, próbę użycia wylogowanej sesji oraz dostarczenie alarmu retencji w lokalnym workerd. Rzeczywista próba PITR po stronie Cloudflare pozostaje otwarta. Próba wymaga osobnego, syntetycznego Durable Object i potwierdzenia po jego restarcie, że dawny zapis nie przywrócił sesji ani treści. [Dokumentacja PITR](https://developers.cloudflare.com/durable-objects/api/sqlite-storage-api/#pitr-point-in-time-recovery-api).
- Przeszło 12 różnych scenariuszy UI na iOS 26.4 w dwóch przebiegach. Pierwszy zaliczył 10 z 11. Test braku konfiguracji nadal oczekiwał nagłówka na pełnoekranowym logowaniu. Po zmianie asercji oba testy braku konfiguracji przeszły, w tym wariant wymuszający tryb demonstracyjny. Zachowano oba wyniki XCTest.
- Publiczne `/health` działającego Development odpowiedziało HTTP 200 z wersją protokołu 1. Panel Cloudflare potwierdził aktywny Workers Free. W ruchomym oknie 24 godzin Worker miał 343 wywołania. Durable Object miał 339 żądań HTTP, około 2 mln odczytów i 5 tys. zapisów SQL, 1,22 MB stanu oraz dziewięć rozłączeń klienta. Dashboard wykazał zero przekroczeń CPU w tej klasie. Odczyty stanowiły około 40% dobowego limitu 5 mln. Próbka opisuje aktualny ruch Development. [Limity Durable Objects](https://developers.cloudflare.com/durable-objects/platform/pricing/).
- Przy uruchomionej retencji dwie funkcje sprawdzały obecność tabel zdjęć przez płatne odczyty `sqlite_master`. Zastąpiono je istniejącym odczytem metadanych `PRAGMA main.table_list`, zachowując odmowę przy częściowo zainstalowanym schemacie. Lokalny workerd wykazał spadek z 453 do 53 odczytów na jeden alarm w syntetycznej, bezczynnej bazie, czyli około 88%. Pełna regresja bramki po tej zmianie przeszła. Wynik zużycia po wdrożeniu wymaga ponownego odczytu metryk.
- Przy odświeżaniu co 15 s mapa i otwarty czat generują łącznie około 8 odczytów na minutę. Publikacja widocznego punktu co minutę daje w sumie około 9 żądań społecznościowych na minutę, przed logowaniem, zmianą obszaru, wysyłaniem i ponowieniami. Limit aplikacji wynosi 8000 takich żądań na dobę dla jednej instancji, a 60 na minutę z jednej sieci. To podstawa do małej bety i pomiaru rzeczywistego zużycia. [Budżety bramki](BUDZETY_ZWYKLEJ_APLIKACJI_FREE.md).

## Pakiet lokalny

Katalog roboczy `TestFlight-2026-12-15` zawiera archiwum `.xcarchive.zip`, pakiet nieaktywnej bramki Production, wzór `Info.plist`, `ExportOptions-TestFlight.plist` oraz `SHA256.txt`. Archiwum ma `arm64`, zgodny UUID binarki i dSYM, manifest prywatności, MapLibre i CloudKit. Zbudowano je przy użyciu Xcode 27.1 i SDK 27.1. Minimalna wersja systemu w archiwum to iOS/iPadOS 26.1. Pakiet nie zawiera SDK Firebase, śladów GPX, pliku klucza ani profilu dystrybucyjnego. Źródłowe uprawnienia przechodzą kontrolę kontenera Production.

W lokalnym workerd uruchomiono gotowe moduły bramki z konfiguracją Production bez trasy i z wyłączonymi flagami. Test użył daty zgodności obsługiwanej przez lokalną wersję workerd. Odczyt stanu zwrócił 200, a próba logowania została odrzucona kodem `GATEWAY_DISABLED` i HTTP 503. Konfiguracja wdrożeniowa zachowuje datę działającego Workera.

Eksport App Store Connect zatrzymał się na braku lokalnego profilu dystrybucyjnego dla `mpvEcho.Echo`. Mac ma tożsamość podpisu Apple Distribution. Wzór eksportu używa `destination=export` i metody `app-store-connect`. Przed podpisaniem użytecznego buildu trzeba skonfigurować i zweryfikować origin Production w `Info.plist`, a potem ponownie zbudować archiwum. [Instrukcja Apple](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds).

## Kolejność uruchomienia wersji beta

1. Porównać świeży eksport uprawnień i schematu CloudKit z docelowym zakresem. Po uzgodnieniu wdrożyć sprawdzony schemat do Production. Zweryfikować odczyt kontrolnego schematu i uprawnienia, zanim aplikacja skieruje tam żądania. [Wdrażanie schematu CloudKit](https://developer.apple.com/documentation/CloudKit/deploying-an-icloud-container-s-schema).
2. Użyć przygotowanego pakietu bramki z odrębnym identyfikatorem wdrożenia i oddzielną instancją SQLite. Pakiet zaczyna z flagami wyłączonymi i bez trasy. W docelowym środowisku wymagane są przynależny klucz CloudKit Production, odpowiednie ustawienia Sign in with Apple i osobne klucze bramki. Weryfikacja obejmuje start pustej instancji, jej własny checkpoint oraz zgodność nagłówka i origin. Funkcje zdjęć pozostają odłożone.
3. Wygenerować podpisane archiwum z profilem App Store, właściwym numerem buildu oraz podpisanymi uprawnieniami CloudKit Production i Sign in with Apple. Zweryfikować profil, zawartość IPA i działanie na ograniczonym zbiorze testowym. Wysyłka ma osobny krok w App Store Connect. [Scenariusze odbioru](INSTRUKCJA_KONTROLOWANYCH_TESTOW_TESTFLIGHT.md).
4. Po udostępnieniu drugiego urządzenia uruchomić uzgodniony przepływ dwóch zwykłych kont i potwierdzić obsługę zgłoszeń przed zaproszeniem zewnętrznych testerów. W wydaniu i polu opinii testerów użyć kontaktu `echoes.support@proton.me` skonfigurowanego 16 grudnia w Development. Integrację Last.fm zaplanowano po pierwszej becie.
