# Ponowna próba profilu, mapy i czatu — zakres do zatwierdzenia

**Aktualizacja2grudnia:** pytanie z1grudnia obejmowało najpóźniejszy start18:20CET i wygaśnięcie tokenu21:50CET. Wygasło bez zgody lub uruchomienia. Nie utworzono tokenu, okna, timera, instancji, checkpointu ani konta; nie przesłano sekretów i nie zainstalowano aplikacji. Poniższe pliki pozostają przygotowaniem, nie pozwoleniem na późniejszą aktywację. Nowy termin wymaga gotowości właściciela i konkretnego zakresu przed operacjami.

Przygotowanie 1 grudnia 2026. **Nie zatwierdzono ani nie aktywowano.** Poprzedni zakres wygasł; [jego wynik](WYNIK_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md) pozostaje negatywny. [Dokładny dowód przygotowania](evidence/community-owner-retry-preparation.json).

## Cel i czas

Jedna próba na obecnym iPhonie15Pro: nowe własne konto Echoes, prywatny pseudonim, publiczny profil, obecność, dwie neutralne własne wiadomości, restart/offline oraz usunięcie własnego niepustego konta z Apple revoke. Rzeczywista retencja obecności10min i wiadomości2h, bez przyspieszania zegara; aplikacja w tym czasie zatrzymana. Właściciel obsługuje Apple/FaceID na początku i po około2h; między tymi krokami telefon może być zablokowany.

Okno najwyżej3h. Dopiero po konkretnej zgodzie i potwierdzeniu gotowości zapisujemy jeden startedAt i niezmienny deadline w pliku wykonania, backendzie i podpisanym Info.plist. Aktywacja najpóźniej15min od startu; brak gotowości oznacza brak aktywacji. Nie przesuwamy końca, nie tworzymy kolejnego konta lub nowego okna automatycznie. Lokalna kopia Debug jest już podpisana, lecz nieaktywna (enabled=false, wygasły termin); instalacja dopiero w zatwierdzonej próbie, bez odinstalowania lub kasowania danych aplikacji.

## Zasoby i dostęp

Istniejąca Cloudflare **echoes-lifecycle-development**, Workers Free, ten sam namespace bd06dae982424319823d1a2cad3f56b2. Jedna nowa nazwana instancja `echoes-community-trial-v1-e6acfe84-559e-4c15-b58e-1e1d4ab5b5b0` oraz własny checkpoint o tym samym UUID. CloudKit wyłącznie Development, iCloud.mpvEcho.Echo, zespół22YC9RAP4P. Bez nowych usług, namespace, migracji, schematu, ról lub kluczy Apple; zachowujemy dawne bazy i bariery.

Najwyżej jeden token Cloudflare: **Editor ograniczony tylko do wskazanego istniejącego Workera**, z wygaśnięciem do4h od utworzenia. Formularz ma własne Start/End z dokładnością minuty; zakres i termin muszą zgadzać się w końcowym podsumowaniu przed utworzeniem. Token lokalnie poza Git; pozostaje do wyłączenia dostępu, potem zostaje unieważniony. Nie tworzyć tokenu z prawami do całego konta lub innych Workerów.

Do tej jednej usługi trafia pięć sekretów: APPLE_SIGNIN_PRIVATE_KEY (istniejący SIWA QPBMSAY553), CLOUDKIT_PRIVATE_KEY (istniejący Development e6017216…), REFRESH_KEYS_JSON, RENEWAL_KEYS_JSON i REQUEST_BUDGET_KEY. Trzy techniczne wartości przygotowano na nowo lokalnie. **Cloudflare otrzyma administracyjny dostęp do całej publicznej bazy CloudKit Development, również poza3km. Prywatna baza iCloud nie jest przekazywana serwerowi.** SIWA nie ma podziału Development/Production, a historyczne kopie dostawcy mogą pozostać po odłączeniu sekretów.

Dokładna pozycja trafia do Cloudflare także przy pobieraniu mapy i czatu, gdy aplikacja jest aktywna i ma aktualną lokalizację — również z ukrytym profilem. Po przyjęciu ekranu wejścia wcześniej udzielone uprawnienie iOS może wznowić lokalizację bez ponownego pytania systemu. Jawna widoczność decyduje o publikacji obecności; do publicznych rekordów CloudKit trafia siatka około500m. Przyszła konkretna zgoda obejmie ten rzeczywisty przepływ; sama stara zgoda na widoczność go nie zastępuje. Muzyka jest opcjonalna i wymaga zgody właściciela; udostępniany jest bieżący tytuł/identyfikator. Nie włączamy zdjęć lub moderacji. Bez cudzych danych, płatnego planu, CloudKit Production i zmian Firebase.

## Kolejność wykonania i ograniczenia

1. Potwierdzić połączenie/odblokowanie telefonu, istniejący profil i Free oraz bieżące zużycie konta. Zamrozić okno, podpisać lokalnego kandydata z tym samym deadline; nie uzyskiwać nowych uprawnień Apple.
2. Uruchomić osobny lokalny proces zamknięcia oraz zapobieganie bezczynnemu uśpieniu Maca. Aktywator wymaga świeżego receipt i żywych obu procesów przed transferem kluczy.
3. Przed kluczami krótko włączyć URL istniejącej zamkniętej usługi: dokładnie GET health i POST challenge, bez credentials, z13flagami0 i bez sekretów. Oczekiwane200/503 i JSON; odczyt statusu/typu/rozmiaru zapisany przed parsowaniem. URL ponownie wyłączyć. Niepowodzenie zatrzymuje transfer; bez automatycznego retry.
4. Wgrać sprawdzony moduł i Wasm, własne metadane bez migrations i pięć sekretów; włączyć tylko Gateway, account deletion, public records, public retention i community. Preview/logi oraz pozostałe8flag wyłączone. Aktywator najwyżej11wywołań konfiguracji Cloudflare i2żądania bez sekretów.
5. Na świeżej (do5min) obserwacji własnej pustej instancji wykonać create-only bootstrap: NOT_FOUND → create własnego checkpointu → exact lookup, najwyżej3wywołania. Bez query/replace lub nadpisania istniejącego rekordu.
6. Zainstalować Debug bez odinstalowania, wykonać S01–S07 z [planu próby](PLAN_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md). Własny nowy accountID i dokładne rekordy wiążemy prywatnym inwentarzem. Czekając na2h retencji, sprawdzamy alarm/stan i wykonujemy niezależną pracę; nie podtrzymujemy obecności klientem.
7. Sprawdzić rzeczywiste usunięcie pól treści po terminach oraz usunięcie własnego konta: private_ack/public_deleted/przetworzone tokeny Apple/local_removed, brak własnego scope i aktywnych sesji/credentials. Ledger może zachować erased oraz minimalne bariery i checkpoint. Nie czyścić namespace ani liczników dla pozornego zera.

## Zamknięcie niezależne od rozmowy

Nowy lokalny operator `gateway/scripts/close-community-development-trial.mjs` ma9/9 testów bez sieci. Osobny proces zaczyna zamknięcie3min przed deadline: URL/preview off → usunięcie wyłącznie pięciu znanych aktywnych sekretów →13flag0 → kontrola ustawień i potwierdzenie. Najwyżej11żądań; nie dotyka SQL/CloudKit/danych kont. Nie uznaje samego ACK dostawcy za sukces. Nieznany namespace/sekret lub rozbieżna konfiguracja zatrzymuje mutacje; niepewna operacja nie jest automatycznie powtarzana.

To nie jest jeszcze test tego operatora w Cloudflare. Wymaga działającego Maca, sieci i tokenu; wymuszone uśpienie, awaria sieci lub dostawcy może opóźnić odłączenie bindingów. Niezależnie kod backendu i klienta odcina nowe wywołania po stałym deadline. Jeśli zamknięcie nie zostanie potwierdzone, raportujemy brak, odcinamy dostęp przy pierwszej możliwości i nie przedłużamy pracy z danymi. Usuwanie aktywnych bindingów nie usuwa historycznych kopii dostawcy. Token ma własny limit4h i zostaje unieważniony po kontroli zamknięcia.

Próba nie zamyka R-05 dwóch zwykłych kont, pełnych granic3km, zdjęć/moderacji, PITR, kontaktu wsparcia, migracji Release/Firebase lub TestFlight. Obecne niepowodzenie logowania konta A jest zapisane [osobno](DIAGNOSTYKA_LOGOWANIA_KONTA_A.md). Pełny bieżący CI pozostaje wymagany; test lokalnego operatora i podpis nie zastępują odbioru usługi lub produktu.
