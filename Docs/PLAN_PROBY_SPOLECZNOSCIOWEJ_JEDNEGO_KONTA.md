# R-07 / R-06 — rzeczywisty profil, mapa, czat i retencja jednego konta

Przygotowanie z 29 listopada 2026, baza `cb1ff48`. **Nie jest to zgoda ani aktywacja.** Wykonanie zaczyna się dopiero po zakończeniu obecnego R-04d i uzyskaniu konkretnej zgody na gotowy zakres. Aktualizacja29listopada: R-04d zakończony — rzeczywiste odnowienie, usunięcie/revoke, odłączenie dostępu i cleanup zaliczone ([dowód](evidence/lifecycle-real-24h-renewal-and-closure.json)). Ta następna próba nadal nie ma zgody ani aktywacji. Nowa instancja ma nazwę wynikającą z UUID, a stara baza pozostaje zachowana. [Gotowy zakres kolejnej próby](ZAKRES_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md) zastępuje poniższe początkowe założenia o wspólnym obiekcie i pustym ledger po kasowaniu.

## Cel i kolejność

Sprawdzić istniejący pełny przepływ iPhone → gateway → CloudKit na własnym nowym koncie: zapis pseudonimu, obecność i jej zatrzymanie, dwie wiadomości, zachowanie po restarcie/utracie sieci oraz usunięcie niepustego konta. Dodatkowo sprawdzić rzeczywisty alarm bez działającego klienta: obecność wygasa po 10 min, wiadomości po 2 h. Nie przyspieszać zegarów lub terminów aplikacji.

1. Dokończyć R-04d: wznowienie tej samej sesji po dobie, rzeczywista kontrola Apple, usunięcie konta/revoke, prywatny ACK, brak pozostałych sesji/credentials, wyłączenie tras i aktywnych sekretów, warunkowe sprzątanie własnego checkpointu. Bez tego następna próba nie rusza.
2. Odczytać świeże ustawienia usługi i metadane SQLite. Wymagane: właściwy namespace/obiekt, brak aktywnych kont i publicznych rekordów oraz brak niepewnych operacji poprzedniej próby. Nie resetować bazy ani barier tożsamości. Przy niezgodności przerwać przygotowanie aktywacji.
3. Na gotowych plikach ustalić jedno nieprzesuwane okno do 3 h, osobny receipt i zgodny deadline backendu/aplikacji. Przygotować dokładne metadane wdrożenia bez tworzenia namespace lub ponawiania migracji. Wtedy uzyskać zgodę na konkretny zakres; obecnie jej nie żądamy.
4. Po zgodzie wdrożyć sprawdzony Runtime i skonfigurować wskazane niżej flagi/sekrety. Potwierdzić wersję, binding, Free i deadline. Utworzyć tylko własny nowy checkpoint po stwierdzeniu pustego registry; kolizja lub rozbieżność oznaczają przerwanie, bez zastępowania istniejącego rekordu.
5. Podpisać i zainstalować Debug na tym samym iPhonie bez odinstalowania aplikacji. Właściciel potwierdza Apple i ewentualne zgody systemowe. Zapisać nowy accountID prywatnie i związać z nim inwentarz. Nie reaktywować poprzedniego usuniętego konta.
6. Wykonać poniższy scenariusz istniejącymi ekranami. Zapisać wyniki i dokładne identyfikatory własnych rekordów, bez tokenów, dokładnego GPS lub treści muzycznej w Git.
7. Dokończyć usuwanie własnego konta i sprawdzić treści oraz strefę prywatną. Wyłączyć flagi, trasę i pięć aktywnych sekretów. Ledger zachowuje wiersze phase=erased; wykazać0aktywnych wierszy i brak pending, a checkpoint pozostawić jako barierę PITR, zgodnie z gotowym zakresem. Nie usuwać namespace, historii wersji, nieznanych rekordów lub barier.

## Przygotowane zasoby

Usługa: istniejąca **echoes-lifecycle-development**, namespace `bd06dae982424319823d1a2cad3f56b2`, nowy obiekt `echoes-community-trial-v1-aa319e79-76fb-403c-81fc-668cc6e7b579`. Jej entrypoint wymaga poprawnego losowego scope przed inicjalizacją. Wykorzystanie następuje po pełnym zakończeniu poprzedniego zakresu, z nową zgodą i oknem; nie przedłuża obecnego R-04d.

Nowy przygotowany trial UUID: `aa319e79-76fb-403c-81fc-668cc6e7b579`.

Checkpoint: `community-registry-checkpoint-trial-v1-aa319e79-76fb-403c-81fc-668cc6e7b579`.

Rzeczywisty nieaktywny pakiet Lifecycle zawiera poprawkę kosztu SQL z `b774f4a`; `index.mjs` SHA-256 `420c50788d78d03ee73d47b92f4ea9f071bfc43ff0c161d9c1d3cdc6c8a5f83a`. Sprawdzono hashe plików; pakiet nie został wdrożony. Jego stary plik metadanych dotyczy poprzedniego scope: **nie wolno go wysłać jako aktywacji następnej próby**. Nowe metadane i końcowy inwentarz pozostają do przygotowania przy aktualnym stanie po zamknięciu R-04d.

[Nieaktywny szablon Debug](fixtures/community-owner-trial-debug-inactive.plist): pełny ekran Gateway, oba ograniczone warianty auth/lifecycle wyłączone, provider enabled=false i wygasły termin. Usunięto zbędny dla tego scenariusza wyjątek lokalnego HTTP. Przy składaniu kopii Info.plist najpierw usunąć istniejący klucz NSAppTransportSecurity; samo pominięcie go w szablonie nie usuwa wcześniejszego wpisu. Szablon nie daje zgody na podpisanie, instalację telefonu lub logowanie. Kopię zbudowanego Debug sprawdzono z podpisem ad hoc w istniejącym iPhone 17 Pro / iOS 26.1 Simulator: zimny start bez selektora env pokazał „Logowanie nieaktywne”, bez przycisku logowania. Proces zatrzymano; telefonu nie używano. Nie wykonywano przechwytywania ruchu sieciowego.

Odczyt panelu potwierdził również dostępną, nieaktywną usługę `echoes-community-development`: namespace `c56ebf43cfc246edb56e6615987b4c57`, wersja `27393579…`, brak aktywnych tras i sekretów, flagi 0. Nie zmieniano jej. Konto nadal Free/$0, panel pokazuje 100 000 żądań/dobę. [Dowód przygotowania](evidence/community-owner-trial-preparation.json).

## Dane i uprawnienia wymagające przyszłej zgody

- CloudKit wyłącznie Development, `iCloud.mpvEcho.Echo`, zespół `22YC9RAP4P`; bez nowych typów, ról i kluczy Apple.
- Istniejące klucze SIWA `QPBMSAY553` i CloudKit Development `e6017216…` oraz trzy nowe losowe sekrety szyfrowania/proof/budżetu do tej samej usługi Cloudflare: `APPLE_SIGNIN_PRIVATE_KEY`, `CLOUDKIT_PRIVATE_KEY`, `REFRESH_KEYS_JSON`, `RENEWAL_KEYS_JSON`, `REQUEST_BUDGET_KEY`. Teraz niczego nie generowano ani nie przekazano. Klucz CloudKit nadal daje Cloudflare prawa administratora całej publicznej bazy Development, także poza 3 km; prywatna baza nie jest udostępniana. Klucz SIWA nie ma rozdziału Development/Production. Historyczne kopie dostawcy mogą pozostać po usunięciu aktywnych bindingów.
- Pięć włączonych flag: GATEWAY, ACCOUNT_DELETION, PUBLIC_RECORDS, PUBLIC_RETENTION, COMMUNITY. Funkcje zdjęć i moderacji pozostają wyłączone, listy reviewerów/hostów puste, logi/traces/preview wyłączone.
- Własny testowy pseudonim, dwie wiadomości i bieżąca obecność. Przy zgodzie na czujniki dokładna pozycja trafia chwilowo do Cloudflare, do CloudKit trafia siatka około 500 m; MapKit korzysta z usług Apple. Publikowany jest tytuł/identyfikator aktualnego utworu, jeśli właściciel włączy Muzykę. To nowe operacje względem auth-only, dlatego mają być wymienione w zgodzie. Bez odczytu biblioteki zdjęć lub uploadu obrazów.
- Jedna własna nowa przestrzeń prywatnego profilu i jeden nowy backend accountID. Konto/rekordy są wyznaczane z rzeczywistej sesji i wiązane prywatnym inwentarzem przed dalszymi operacjami. Nie czytać pól ani nie usuwać dawnych prywatnych profili. Istniejący legacy guard ma przerwać cleanup, gdy nie potwierdzi bezpiecznego zakresu.
- Jedna instalacja Debug, starty/zatrzymania tej aplikacji i kontrolowane offline/tło. Bez odinstalowania, zmiany Apple ID, kasowania danych innych aplikacji lub wymuszonego odblokowania telefonu. Ewentualny dodatkowy token wdrożenia wymaga konkretnego uzasadnienia i zakresu; nie jest objęty tym przygotowaniem.

## Scenariusz do wykonania po zgodzie

| Krok | Czynność | Dowód wymagany do zaliczenia |
| --- | --- | --- |
| S01 | Logowanie Apple po zakończeniu poprzedniego usuwania | Gotowa sesja; nowy accountID; poprzednie konto i sesje nie wracają |
| S02 | Testowy pseudonim, edycja i zimny restart | Prawidłowy odczyt bieżącego prywatnego profilu; nazwa zgodna z wysłanymi własnymi treściami |
| S03 | Jawne włączenie obecności, zatrzymanie i ponowne włączenie | Odpowiedzi publish/stop oraz generacje; brak przywrócenia starego zamiaru; CloudKit zawiera przybliżoną pozycję |
| S04 | Dwie własne wiadomości; krótka utrata sieci i odzyskanie | Odczyt zapisu przez rzeczywisty backend; prawidłowa kolejność/stan błędu; brak ślepej ponownej wysyłki. Utrata sieci nie jest automatycznie dowodem utraconego ACK serwera |
| S05 | Zatrzymanie procesu po potwierdzonych zapisach, bez wysyłania stopu | Własna obecność ma w registry termin +10 min, wiadomości +2 h; aplikacja nie działa i nie odnawia zapisów |
| S06 | Odczyt po rzeczywistych terminach, alarm i wznowienie aplikacji | Własne wygasłe rekordy mają potwierdzone usunięcie pól przez retencję, nie tylko filtr widoku; wiadomości nie wracają. Sam licznik alarmów nie wystarcza |
| S07 | Usunięcie konta ze świeżym potwierdzeniem Apple | Erasure niepustego profilu/registry, brak docelowej prywatnej strefy, ACK, rzeczywiste przetworzenie tokenów Apple, brak lokalnej sesji i kontrolne counts |
| S08 | Zamknięcie usługi i własnego checkpointu | Trasa/flag off, 0 aktywnych sekretów, brak pending,0aktywnych wierszy; zachowany checkpoint/metadane erased jako bariera PITR |

Aktywną obsługę telefonu ograniczyć do scenariuszy i kontroli; podczas oczekiwania na 2 h retencji telefon nie musi pozostawać odblokowany. Podczas całej próby zachować rzeczywisty czas i deadline. Przy błędzie lub wyczerpaniu limitu zapisać pending i przerwać nowe operacje; nie resetować budżetów lub bazy. Obecne serwerowe pułapy Development wynoszą 2000 żądań/300 ciężkich na dobę oraz 12 ciężkich na minutę na budżet sieci. To ograniczenia kontrolnego testu, nie potwierdzenie pojemności publicznej aplikacji.

Ten etap nie zalicza dwóch zwykłych kont A/B, pełnych granic 3 km, zgłoszeń/blokad między osobami, zdjęć, moderacji, PITR, kontaktu wsparcia, przełączenia Release/Firebase lub TestFlight. Są zachowane w [mapie odbioru](ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md). Obecnie przygotowujemy ten następny rzeczywisty krok, bez kolejnego modelu zastępującego usługę.

## Kontrola łączności przed następną aktywacją — 30 listopada

[Osobny test bez sekretów](evidence/keyless-development-connectivity.json) zaliczony: obecny endpoint lifecycle przy wyłączonych funkcjach zwrócił health200 i challenge503/GATEWAY_DISABLED. Worker URL ponownie off, preview/flag/sekretów nie zmieniono. Brak konta, bootstrapu lub CloudKit. Nie wznowiono wygasłego zakresu aa319… i nie zinterpretowano tej kontroli jako testu treści albo retencji. Przed przyszłym przekazaniem kluczy wykonywać kontrolę transportu bez dostępu do danych; ograniczona odpowiedź i status mają być zapisane przed JSON.
