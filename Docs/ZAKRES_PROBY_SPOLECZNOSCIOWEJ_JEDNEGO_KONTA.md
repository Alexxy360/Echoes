# Jedna rzeczywista próba społecznościowa — gotowy zakres do zgody

**Aktualizacja 30 listopada:** zakres zatwierdzony w tej rozmowie, częściowo wykonany, zamknięty po terminie; funkcjonalnie niezaliczony. [Rzeczywisty wynik](WYNIK_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md). Poniżej zachowany opis przygotowania.

Przygotowanie: 29 listopada 2026 r. po zamkniętym R-04d. **Nie zatwierdzono ani nie aktywowano.** [Dowód przygotowania](evidence/community-owner-isolated-trial-preparation.json). [Scenariusz S01–S08](PLAN_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md) pozostaje planem, z korektą instancji i końcowego ledger poniżej.

## Co sprawdzamy

Jeden pełny przebieg na obecnym iPhonie 15 Pro i jednym własnym, nowym koncie: logowanie Apple, prywatny pseudonim, publiczny profil, jawna obecność, dwie neutralne własne wiadomości, restart/offline, alarm przy zatrzymanej aplikacji po 10 minutach i 2 godzinach, a następnie usunięcie własnej zawartości/konta i serwerowy Apple revoke. Nie przyspieszamy czasu ani TTL. Właściciel musi być dostępny na początku oraz po około 2 godzinach do końcowego Apple/FaceID. Gdy nie ma takiej możliwości, próba nie rusza; nie przedłużać okna.

## Zasoby i izolacja

- Istniejąca usługa `echoes-lifecycle-development`, Workers Free, ten sam namespace `bd06dae982424319823d1a2cad3f56b2`. Bez nowej usługi/namespace, migracji lub płatnego planu.
- Nowa nazwana instancja SQLite: `echoes-community-trial-v1-aa319e79-76fb-403c-81fc-668cc6e7b579`. Jej nowy trial UUID wybiera wyłącznie konfiguracja wdrożenia; nie nagłówek, URL lub body klienta. Stara baza i jej bariery pozostają zachowane. Sprawdzone lokalnie1035/1035 na obu Node; hosting tej poprawki nadal wymaga próby.
- Własny checkpoint: `community-registry-checkpoint-trial-v1-aa319e79-76fb-403c-81fc-668cc6e7b579`, istniejący typ EchoesRegistryCheckpointV1. Najpierw metadata świeżej instancji:0 kont i rekordów oraz brak confirmed/pending. Maksymalnie 3 lokalne wywołania create-only bootstrap: NOT_FOUND, create, exact lookup. Brak zastępowania istniejącego rekordu, query lub zmiany schematu/ról.
- CloudKit wyłącznie Development, `iCloud.mpvEcho.Echo`, zespół 22YC9RAP4P. Nie używać CloudKit Production.

## Nieprzesuwane okno

Aktywacja nie wcześniej niż **29 listopada 22:30 CET / 21:30 UTC**, nie później niż 22:45 CET / 21:45 UTC. Koniec całej próby: **30 listopada 01:30 CET / 00:30 UTC**. To nowe, osobno zatwierdzane okno najwyżej 3 godzin; poprzedni cykl zakończono i nie jest przedłużany. Ten sam termin w backendzie i podpisanym plist. Jeśli zgoda lub gotowość przyjdą za późno, nie uruchamiać i nie przesuwać dat automatycznie.

Okno obejmuje aktywację, scenariusz, 2 godziny prawdziwej retencji oraz zamknięcie. Przed deadline zatrzymać klienta i odłączyć trasę/preview, flagi i pięć sekretów. W razie niepełnego etapu zachować wynik, bariery i inwentarz; nie tworzyć drugiego konta lub nowego okna bez przygotowania.

## Dostęp i dane

Cloudflare otrzyma dokładnie pięć sekretów tylko tej usługi: `APPLE_SIGNIN_PRIVATE_KEY` (istniejący SIWA QPBMSAY553), `CLOUDKIT_PRIVATE_KEY` (istniejący Development e6017216…), `REFRESH_KEYS_JSON`, `RENEWAL_KEYS_JSON`, `REQUEST_BUDGET_KEY`. Trzy techniczne wartości przygotowano od nowa lokalnie; brak nowych kluczy Apple. Prywatne pliki z uprawnieniami 0600 poza Git. **Klucz CloudKit daje Cloudflare prawa administratora całej publicznej bazy Development, także poza 3 km**; aplikacja i ta próba używają jednego własnego konta. Prywatna baza iCloud nie jest przekazywana serwerowi. SIWA nie ma podziału Development/Production; kopie historyczne dostawcy mogą pozostać.

Włączyć tylko GATEWAY, PUBLIC_RECORDS, ACCOUNT_DELETION, COMMUNITY i PUBLIC_RETENTION. Zdjęcia/upload/odczyt, moderacja, preview, logi i ślady pozostają wyłączone. Jeden ograniczony token wdrożeniowy tylko dla tej usługi może być potrzebny, ponieważ pakiet zawiera Wasm. Po uploadzie unieważnić i usunąć jego lokalną wartość. Szerszego tokenu nie tworzyć. Ten token nie służy do odczytu SQLite; odczyt i końcowe wyłączenie przez panel.

Właściciel wybiera testowy pseudonim; bez danych osób trzecich. Prywatny zapis trafia do własnego nowego scope iCloud; publikowana nazwa jest osobną kopią w publicznym profilu. Wysyłamy tylko dwie neutralne wiadomości. Dokładny GPS trafia chwilowo do Cloudflare przy jawnej obecności, do CloudKit trafia siatka około 500 m; MapKit korzysta z usług Apple. Muzyka jest opcjonalnym, jawnym wyborem: po zgodzie udostępniany tytuł/identyfikator bieżącego utworu. Nie odczytywać zdjęć, starszych profili lub danych innych kont. Przed publikacjami związać prywatny inwentarz z dokładnym nowym backend accountID; ma różnić się od poprzedniego usuniętego konta.

Podpisana lokalna kopia Debug udostępnia pełny Gateway, z tym samym Bundle ID/Keychain i nowym deadline. Podpis oraz entitlements Development zweryfikowane; istniejący certyfikat/profil. Instalacja zastąpi wersję deweloperską bez odinstalowania lub kasowania starych danych. Właściciel sam obsługuje Apple/FaceID i zgody GPS/Muzyki; nie podaje haseł/kodów w czacie.

## Usuwanie i wymagane dowody

Po zapisach zatrzymać proces bez wysyłania stopu. Odczyty po rzeczywistych 10 minutach / 2 godzinach mają wykazać usunięcie pól zawartości przez serwerowy alarm, nie tylko zniknięcie elementu mapy/czatu. Zachować konkretne własne ID/tagi i metadane, bez dokładnego GPS, tokenów lub tytułu utworu w Git. Nie uznawać samych liczników alarmów za odbiór.

Przed końcem okna właściciel potwierdza usunięcie nowego konta i świeży dowód Apple. Wymagane private_ack=1, public_deleted, retained-tokens-processed z tokens_processed>0 i local_removed oraz 0 kont/sesji/grantów/credentials/Apple state. Sprawdzić brak własnego prywatnego scope. Stary legacy-profile guard ma odmówić obcego zakresu; nie usuwać go ręcznie.

**Registry jest monotonicznym ledger.** Po kasowaniu zawartości mogą pozostać wiersze phase=erased oraz publiczne bariery bez nazwy/tekstu/lokalizacji. Count wszystkich wierszy nie musi wrócić do 0. Nie zmieniać SQL, licznika lub anti-rollback, żeby uzyskać pozorne puste registry. Zachować odpowiadający im checkpoint i minimalne metadane jako barierę dla przyszłego odbioru PITR; końcowe odłączenie dostępu obowiązuje niezależnie. Pusty cleaner z poprzedniej próby nie jest narzędziem dla niepustego ledger. Stan aktywnych i wszystkich rekordów raportować osobno. Nie deklarujemy fizycznego usunięcia kopii historycznych Apple/Cloudflare lub plików CDN.

Po zamknięciu sprawdzić13 flag o wartości 0,0 aktywnych sekretów, trasę/preview off i brak oczekujących operacji IO. Nie usuwać całego namespace, starych baz lub nieznanych rekordów. Ta próba nie zalicza zwykłych A/B, pełnych granic 3 km, zdjęć/moderacji, odtworzenia PITR, Release/Firebase, kontaktu lub TestFlight.

## Przygotowane, jeszcze niewysłane pliki

Nowy pakiet index SHA-256 `3e5992a337d35c58ef85abd882e5efa12b04abf69b4416ec8676099568c44511`. Metadane aktywacji bez sekretów SHA-256 `9df01afbcfc8edfe37fda759570aff260ab08afd67e23305dad1f4d191269907`; **nie wysyłać domyślnego metadata.json ze starego szablonu bundlera**. Przygotowany payload nie ma migrations i ma nowy UUID. Operator SHA-256 `35bf3e41e403632078df0de0e0194f437c77f0458b372719e7299d7d90ac1461`, najwyżej 8 żądań ustawień/uploadu/trasy, jednorazowy intent przed uploadem, bez automatycznego ponawiania po niepewnym wyniku. Jego tryb bez sieci zweryfikował lokalne pliki i zakończył się z 0 żądań.

Żadnego tokenu wdrożenia nie utworzono. Nie przesłano sekretów, nie utworzono instancji/rekordów, nie zainstalowano aplikacji i nie uruchomiono telefonu w tym nowym zakresie. Najpierw konkretna zgoda właściciela na powyższy zakres i dostępność w tym oknie.

Operator create-only bootstrap również jest przygotowany, SHA-256 `6e05cf043cdbf8fa8295be99661a70d3bfc2c83ea121aab7a54949168fd5ee44`. Wykonanie wymaga zgody, receipt aktywacji i obserwacji świeżego pustego registry nie starszej niż 5 minut. Ma oddzielny jednorazowy intent i najwyżej 3 żądania, stały kontener/środowisko/ID, bez query, replace lub automatycznej ponownej próby. Sprawdzono składnię i nieaktywny tryb z 0 żądań; rzeczywistego bootstrapu jeszcze nie wykonano.


## Sprostowanie opisu lokalizacji — 2 grudnia 2026

Powyższy historyczny zakres błędnie wiązał przekazanie dokładnej pozycji do Cloudflare wyłącznie z jawną obecnością. Kod przekazuje pozycję również do odczytu okolicy/mapy/czatu przy ukrytym profilu, po włączeniu przepływu i dostępie do lokalizacji. Widoczność kontroluje publikację. Ta próba została zamknięta bez instalacji lub publikacji, więc nie wysłano w niej GPS z aplikacji. Nie rozszerzamy starej zgody; poprawiony [nowy zakres](ZAKRES_PONOWNEJ_PROBY_SPOLECZNOSCIOWEJ.md) wymaga własnego aktualnego terminu i konkretnej zgody.
