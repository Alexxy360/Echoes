# Jedna próba rzeczywistego cyklu konta — zakres do zatwierdzenia

**Bieżący wynik:** [transfer i prawdziwe logowanie wykonane; trwa oczekiwanie na rzeczywiste 24 h](WYNIK_CYKLU_KONTA_DEVELOPMENT.md). Odnowienie nie wcześniej niż 29 listopada 20:01; efektywny deadline skrócono do 30 listopada 01:29:00 Europe/Warsaw. Opis poniżej zachowuje pierwotny zakres i jego historię; bieżącą realizację podaje raport.


Stan: 28 listopada 2026. Przygotowanie po `14129b1`; **pierwotnie przygotowany zakres; bieżący wynik poniżej**. Celem jest pierwszy pełny przebieg klient → bramka → Apple/CloudKit: logowanie, zimny start, odnowienie po prawdziwej dobie i usunięcie własnego nowego konta. Nie zalicza to jeszcze całej aplikacji ani zwykłych A/B.

## Stały zakres

- CloudKit: `iCloud.mpvEcho.Echo`, zespół `22YC9RAP4P`, wyłącznie Development.
- Nowy Worker `echoes-lifecycle-development`, jeden własny Durable Object SQLite i tylko jego namespace. Docelowy origin: `https://echoes-lifecycle-development.2rnd2bt6rd.workers.dev`. Dotychczasowe usługi/namespace pozostają zachowane.
- Trial UUID `373e6e88-9751-4cdd-aa50-80d0da85f4a2`; jedyny kontrolny rekord to `community-registry-checkpoint-trial-v1-373e6e88-9751-4cdd-aa50-80d0da85f4a2`. To istniejący typ EchoesRegistryCheckpointV1; bez zmiany schematu/ról.
- W panelu 28 listopada potwierdzono Free / $0; usługa lifecycle jeszcze nie istnieje. Przed zapisem ponownie sprawdzić właściwe konto i plan. Bez Paid, karty lub dodatkowych abonamentów.
- Użyć rzeczywistego pakietu z `14129b1` (index SHA `03ccd172…`) i istniejących tras/koordynatorów. Nowy wrapper wymaga trial UUID. Wszystkie funkcje społecznościowe i zdjęcia pozostają wyłączone; włączyć tylko GATEWAY, PUBLIC_RECORDS i ACCOUNT_DELETION. Nie otwierać mapy/czatu/operatora. Brak GPS, Muzyki, zdjęć i publicznych profili.

## Klucze i czas

Cloudflare otrzyma pięć sekretów tylko tej usługi: istniejący klucz SIWA `QPBMSAY553`, istniejący klucz CloudKit Development `e6017216…8330b10` oraz trzy nowe niezależne lokalne klucze techniczne: szyfrowania refresh, HMAC odnowienia i budżetów. Prywatne wartości i wyniki konta pozostają poza Git. Nie tworzyć nowych kluczy Apple ani rozszerzać ról.

**Klucz CloudKit działa jako administrator całej publicznej bazy Development**, także poza 3 km; kod próby ogranicza operacje do własnego checkpointu i nowego konta. Nie daje Cloudflare dostępu do prywatnej bazy iCloud. Klucz SIWA nie ma podziału Development/Production. Aktywne sekrety zostaną odłączone po próbie; kopie historycznych wersji/PITR dostawcy mogą pozostać.

Jedno wspólne okno do **30 godzin od pierwszej aktywacji sekretów/tras**, bez resetowania. Ten sam deadline w zaufanym env i podpisanym plist. Rzeczywiste odnowienie Apple nastąpi dopiero po 24 godzinach zgodnie z obecną polityką sesji aplikacji; nie zmieniać zegara, verified_at ani interwału. Po deadline Runtime odmawia dalszych operacji; odłączenie sekretów z aktywnej wersji wymaga osobnego końcowego działania operatora w tym samym workflow.

Wdrożenie przez panel. Jeżeli upload Wasm wymaga tokenu API: najwyżej jeden tymczasowy token ograniczony wyłącznie do nowej usługi, z unieważnieniem po użyciu. Jeżeli panel oferuje tylko szersze prawa, zatrzymać ten krok przed utworzeniem tokenu. Istniejący backend nie dostaje nowej aktywacji.

## Kolejność i dowody

1. Utworzyć nową nieaktywną usługę/namespace i wgrać sprawdzony pakiet. Zapisać rzeczywiste ID namespace i obiektu. Następnie w wyżej opisanym oknie aktywować pięć sekretów i tylko wymagane funkcje oraz workers.dev (preview/logging wyłączone). Pierwszy kontrolowany challenge może odmówić z powodu brakującego checkpointu; jest to oczekiwane zabezpieczenie.
2. Odczytać wyłącznie metadata świeżego registry w tym namespace. `runtime-trial-inspection-plan.mjs` przygotowuje bounded SELECT i create-only body z rzeczywistych UUID. Wymagane 0 kont, 0 rekordów, brak confirmed/pending. Sprawdzić nieobecność dokładnego checkpointu, wykonać jedno create i exact lookup. Nie zastępować istniejącego rekordu i nie resetować SQLite.
3. Podpisać Debug dla `mpvEcho.Echo` (użycie/odnowienie profilu tego App ID), zainstalować na obecnym iPhonie 15 Pro bez odinstalowania i kasowania danych; uruchomić. Lokalny unsigned Debug jest już zbudowany. Właściciel sam zatwierdza jedno logowanie Apple/FaceID. Tożsamość/backend accountID musi być nowa w tym namespace i zgodna z natywnym wiązaniem.
4. Zachować prywatnie metadata verified_at/revision/proof_sequence i czasy obserwacji; bez tokenów/ciphertext/subject hash. Zatrzymać aplikację, odczekać rzeczywiste 24 h i wznowić bez interaktywnego ponownego logowania. To samo konto, wzrost verified_at/revision i proof_sequence oraz gotowość klienta są częścią dowodu; same SELECT nie wystarczają do automatycznego zaliczenia.
5. Właściciel zatwierdza w aplikacji usunięcie wyłącznie nowego konta Echoes i jego nowy dowód Apple. Natywny cleaner dotyczy świeżego scope zależnego od backend accountID. Może utworzyć pustą strefę/guard usuwania. Starszy private-profile.v1 sprawdza tylko metadata; jego obecność zatrzymuje zakończenie, bez odczytu pól lub usuwania. Nie otwierać dawnych prywatnych profili.
6. Rzeczywisty alarm i AccountDeletionProcessor wykonują istniejący adapter publicznego erasure oraz Apple revoke, z istniejącymi ograniczonymi retry. W tej próbie registry treści jest puste — to nie dowód usunięcia wiadomości lub zdjęć. Wymagać public_status=deleted, private_ack=1, apple_status=retained-tokens-processed, tokens_processed>0 i local_status=removed oraz braku konta/sesji/grantów/credentials/Apple state w dokładnym scope. manual-required lub brak odpowiedzi nie jest sukcesem serwerowego revoke.
7. Zatrzymać klienta, wyłączyć trasy/aktywację i odłączyć pięć aktywnych sekretów. Po potwierdzeniu pustego registry i braku pending IO warunkowo usunąć wyłącznie checkpoint próby oraz sprawdzić NOT_FOUND. Nie usuwać całego namespace/SQLite. Standardowe receipty/bariera usunięcia mogą pozostać zgodnie z istniejącą retencją; prywatny pusty guard chroni przed odtworzeniem dawnego scope. Nie obiecywać fizycznego usunięcia kopii historycznych Apple/Cloudflare.

Nie ma zgody na automatyczny nowy cykl/nowe okno po błędzie. Lokalne poprawki w ramach tego samego zakresu danych, praw i deadline mogą służyć dokończeniu rozpoczętej próby; nie obejmują nowego konta lub kolejnego logowania. Niepewne wyniki zachować do wyjaśnienia.

## Warunki zatrzymania i dalsze bramki

Zatrzymać przy innym namespace/kontenerze/środowisku, danych poza inwentarzem, potrzebie szerszego tokenu, płatnego planu, nierozliczonym IO, niezgodnym koncie iCloud lub dawnym prywatnym profilu. Nie raportować zaliczenia po ręcznej zmianie SQL/czasu lub po ręcznym cofnięciu zgody Apple zamiast revoke serwera.

Nie wykonano instalacji, tworzenia usługi/rekordu ani transferu sekretów. [Dowody przygotowania](evidence/runtime-lifecycle-scope-preparation.json): 9/9 focus obu Node, w tym dwa nowe testy generatora na rzeczywistym lokalnym SQLite; ostatnia pełna regresja 1027/1027 dotyczy `14129b1`. iPhone 15 Pro jest obecnie odłączony; podłączenie/FaceID zgłosić dopiero przy gotowym wdrożeniu.

Pozostają pełne profile/mapa/czat/zdjęcia, dwa zwykłe konta, kontakt wsparcia, pełny odbiór retencji i cutover Firebase/Release. Bez CloudKit Production, publikacji TestFlight, cudzych danych, usuwania Firebase i opłat.

## Aktualizacja wykonania

Właściciel28listopada odpowiedział „zgadzam sie”. Zasoby/nieaktywny Debug przygotowano; automatyczna kontrola odrzuciła transfer sekretów jako niewystarczająco jednoznacznie potwierdzony. **Aktualny stan i stały deadline:** [WYNIK_PRZYGOTOWANIA_CYKLU_KONTA.md](WYNIK_PRZYGOTOWANIA_CYKLU_KONTA.md). Pierwotna kopia zaakceptowanego zakresu SHA27a25082… pozostaje prywatnie zachowana. Dalsza aktywacja oczekuje na konkretne potwierdzenie pięciu sekretów i destination; nie wolno traktować opisu przygotowania jako dowodu zaliczenia próby.

Po późniejszej jednoznacznej zgodzie na dokładnie pięć sekretów i destination wykonano aktywację, bootstrap i logowanie. Rozpoczęto prawdziwą dobę bez przesuwania pierwotnego okna; termin jedynie skrócony o 40 s. Tymczasowy token wycofany/401/lokalna wartość usunięta. [Aktualny stan i następne kroki](WYNIK_CYKLU_KONTA_DEVELOPMENT.md).
