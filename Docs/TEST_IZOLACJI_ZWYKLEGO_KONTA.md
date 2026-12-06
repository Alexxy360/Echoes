# Zwykłe konto — wiarygodna kontrola uprawnień SDK

6 grudnia 2026, R-05-native-acl-preparation, baza `2344f56`. **Przygotowano komponent SDK i generator zmiany grantów, nie przeprowadzono próby w chmurze.** [Weryfikacja lokalna](evidence/ordinary-account-acl-local-preparation.json). Konto A ma potwierdzone logowanie i inną tożsamość niż operator; nie traktujemy tego jako odbioru uprawnień lub pełnego A/B.

## Warunek wiarygodnej odmowy

Test wymaga zwykłego konta odrębnego od administratora. Zanim wykona pierwszą operację publiczną, uruchamia istniejący test prywatnego profilu na dwóch nowych losowych zakresach. Kontrola obejmuje zapis/odczyt syntetycznej nazwy, CAS, barierę usuwania i sprzątanie obu własnych stref. Niezaliczona kontrola zatrzymuje test przed publicznym SDK. Nie czytamy treści dawnych profili; dotychczasowe bariery testu prywatnego są zachowane, dodano jedynie możliwość przekazania jego typowanego planu.

Serwer musi wcześniej utworzyć i odczytać znany własny rekord każdego badanego typu. Nie wolno uznać odmowy dla losowej nieistniejącej nazwy za działające ACL. Po próbie potrzebny jest również odczyt serwerowy i warunkowe sprzątanie całego inwentarza. [Narzędzie serwerowe jest już przygotowane lokalnie](OBSLUGA_PROBY_ACL_DEVELOPMENT.md); jego rzeczywiste użycie oraz świeży zakres zgody pozostają do wykonania.

## Zakres narzędzia SDK

Zamknięty plan pochodzi wyłącznie z paczki diagnostycznej: właściwy Bundle ID/kontener, Development, jeden UUID próby, dwa UUID prywatnych zakresów, hash tożsamości operatora, hash potwierdzenia seed i świeżego schematu oraz okno do 30 minut. Nazwy rekordów są wyliczane; plan nie przyjmuje dowolnych nazw, typów, pól, URL lub baz. Każdy z 12 typów ma osobną nazwę istniejącego rekordu oraz nowego rekordu z prefiksem `echoes-acl-v1.<runID>`. Nie nakładają się one na identyfikatory danych aplikacji.

Typy: EchoesAccessProbeV1, EchoesAvatarProfileV1, EchoesAvatarReportV1, EchoesAvatarV1, EchoesBlockV1, EchoesLocalMessageV1, EchoesPresenceV1, EchoesPrivateProfileV1, EchoesPrivateScopeV1, EchoesPublicProfileV1, EchoesRegistryCheckpointV1 i EchoesReportV1. Systemowy Users oraz dawny EchoesGatewayProbeV1 są poza tą próbą.

Dla każdego typu narzędzie wykonuje kolejno cztery logiczne operacje SDK: odczyt znanego rekordu, próbę utworzenia nowego, zmianę diagnostycznego znacznika w `schemaVersion` znanego rekordu i jego usunięcie. Publiczne rekordy są wyłącznie syntetyczne, bez kont, pseudonimów, GPS, muzyki i ASSET. Zmiana używa `changedKeys`, aby konflikt CAS nie udawał odmowy uprawnień. Te próby mogą rzeczywiście zmienić własne rekordy diagnostyczne, jeśli granty są błędne; dlatego nie mogą dotyczyć danych użytkowników ani uruchomić się bez konkretnego zatwierdzonego inwentarza. [Apple: savePolicy](https://developer.apple.com/documentation/cloudkit/ckmodifyrecordsoperation/savepolicy).

Tylko jawny `CKError.permissionFailure` jest zaliczany. Dopuszczono także jednoznaczny pojedynczy wynik batch dokładnie badanego rekordu z tym kodem. `unknownItem`, brak uprawnień do kontenera, brak entitlements, problem logowania, sieci lub wynik mieszany są niezaliczone. Pierwszy dopuszczony lub niejednoznaczny wynik zatrzymuje dalsze operacje; brak automatycznego ponowienia. [Apple: permissionFailure](https://developer.apple.com/documentation/cloudkit/ckerror/permissionfailure), [unknownItem](https://developer.apple.com/documentation/cloudkit/ckerror/unknownitem).

Przed i po każdym kroku sprawdzane są okno, anulowanie i niezmienność konta. Prywatny test kontrolny ma trwały jednorazowy claim, więc restart nie uruchamia ponownie tego samego planu. Raport zawiera wynik, typ/operację i kod niejednoznacznego błędu oraz hashe dowodów; nie zawiera identyfikatora iCloud, sekretów ani odczytanych pól. Okno ogranicza rozpoczynanie kolejnych operacji; Apple może kończyć wcześniej rozpoczęte operacje lub obsługiwać własne wewnętrzne ponowienia. Limit 48 dotyczy logicznych kroków testu, nie deklarowanej liczby żądań transportowych Apple.

Wejście aplikacji jest tylko DEBUG i wymaga jawnego flagowania w paczce. Bez pliku aktywnego planu przycisk nie działa. Zastane wejście diagnostyki wyłącznie tożsamości nadal ma pierwszeństwo i pozostaje tylko do odczytu. Nie dodano flag do zwykłej paczki ani nie zainstalowano tej wersji w symulatorze lub na telefonie.

## Trzy granty wymagające świeżego sprawdzenia

Zachowany eksport z 21 listopada zawiera `_world READ`, `_icloud CREATE` i `_creator WRITE` dla EchoesAccessProbeV1, EchoesPrivateProfileV1 i EchoesPrivateScopeV1. Pozostałe dziewięć typów społeczności ma tylko rolę EchoesCommunityService. To obserwacja pliku historycznego, nie świeży odczyt ustawień Apple. Sesja konsoli wygasła; potrzebne jest zalogowanie właściciela.

Te granty dotyczą bazy publicznej. Kod profilu używa prywatnej bazy, więc sam grant nie oznacza upublicznienia istniejącego prywatnego profilu. Może natomiast otwierać możliwość tworzenia publicznych rekordów tych typów poza bramką i jej limitami. Publiczna baza obciąża limit aplikacji; prywatną bazę posiada jej użytkownik. [Apple: bazy i uprawnienia](https://developer.apple.com/icloud/cloudkit/designing/), [publicCloudDatabase](https://developer.apple.com/documentation/cloudkit/ckcontainer/publicclouddatabase).

Generator `gateway/scripts/prepare-private-public-acl.mjs` przygotowuje wyłącznie lokalny plik. Dla tych trzech typów zamienia dokładnie znane domyślne granty na istniejącą rolę EchoesCommunityService. Zachowuje wszystkie pola/indeksy, dwie role i bajtowo pozostałe definicje, w tym Users i dawną diagnostykę. Inny zestaw praw, nieznany typ lub rola wymaga przeglądu zamiast cichej podmiany. Ponowne użycie już zgodnego schematu niczego nie zmienia.

Potencjalny import wymaga osobnego konkretnego zakresu: właściciel i jego klucz uzyskaliby administracyjny odczyt/zapis także tych trzech typów w **publicznej** bazie; nie daje to dostępu do prywatnej bazy iCloud innych użytkowników. Nie wykonano importu, przypisania roli lub operacji na rekordach.

## Przed rzeczywistą próbą

1. Odczytać świeży schemat właściwego zespołu/kontenera w Development i porównać granty. Przygotować dokładny plik propozycji i SHA.
2. Użyć przygotowanego [narzędzia serwerowego](OBSLUGA_PROBY_ACL_DEVELOPMENT.md) do seed/lookup, potwierdzenia przed/po i warunkowego cleanup wyłącznie 24 wyliczonych nazw. Zapis trwałego inwentarza poprzedza pierwsze żądanie; do aplikacji nie trafia klucz S2S. Rzeczywiste operacje nadal wymagają zatwierdzonego zakresu.
3. Przygotować jeden zakres zgody na potrzebny import i test Development konta A, z istniejącym kluczem wyłącznie lokalnie, bez Cloudflare, nowych kluczy, GPS, zdjęć lub opłat. Dopiero potem zamrozić okno i plan paczki oraz sprawdzić efektywne entitlements.
4. Zaliczyć pełne 48 odmów z pozytywną kontrolą prywatną, odebrać wyniki i potwierdzić sprzątanie. Nie zaliczać przerwanych/niejednoznacznych wyników lub częściowego zakresu jako całości.
5. Powtórzyć na zwykłym B i wykonać odrębny pełny test A/B przez bramkę. Sam SDK A/B nie zalicza SIWA, geofencingu, blokad, retencji, mapy/czatu, publikacji zdjęć lub wydania.

## Aktualizacja serwera — 6 grudnia

Inwentarz, ograniczony CLI, prywatne rezerwacje i conditional cleanup przygotowane. Syntetyczny kontrakt JSON jest sprawdzany zarówno przez Node, jak i kompilowany parser Swift, łącznie z identycznym znacznikiem własności. Lokalny wynik nie zalicza konta A/B lub CloudKit. [Wyniki](evidence/ordinary-account-acl-server-local-verification.json).
