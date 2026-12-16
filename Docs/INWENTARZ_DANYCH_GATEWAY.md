# R-08 — techniczny inwentarz danych

Aktualizacja: 7 grudnia 2026. Mapa danych z przeglądu kodu `78be8b6`, uzupełniona wynikami rzeczywistego przełączenia klienta, SDK A/B i retencji. Ten dokument opisuje odczytany kod i granice dowodów. Nie jest opublikowaną polityką prywatności, deklaracją App Store ani potwierdzeniem wykonania wszystkich operacji retencji.

Zwykła ścieżka aplikacji korzysta już z Gateway/CloudKit; klient nie zawiera SDK Firebase. Development działa na istniejącym Cloudflare Workers Free. R-04d zakończyło się przyjęciem dobowego odnowienia i usunięcia własnego pustego konta, bez GPS, Muzyki lub profilu społecznościowego. Bieżący zwykły Development pozostaje aktywny; pełny bramkowy przepływ dwóch kont nadal czeka na odbiór. Funkcje i rzeczywiste odbiory należy rozróżniać według [mapy odbioru](ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md).

## Dane i miejsca przetwarzania

| Dane | Urządzenie i odbiorca sieciowy | Magazyn / dostęp wynikający z kodu | Usuwanie i granica dowodu |
| --- | --- | --- | --- |
| Logowanie Apple | Natywne Apple → aplikacja → Cloudflare; wymiana kodu/refresh/revoke między Cloudflare i Apple | Apple subject jest mapowany do accountID; SQLite zawiera hash subject, stan konta, generacje i czasy. Natywny request nie prosi o email lub imię. Weryfikator zwraca do logiki sesji tylko subject/iat/exp | Samo wylogowanie nie usuwa konta i nie oznacza revoke Apple. Rzeczywiste odnowienie po25,74h i końcowe revoke przyjęto w R-04d dla własnego pustego konta; pełna społeczność nadal przed odbiorem |
| Sesje i tokeny | Para access/renewal w Keychain urządzenia; sekrety backendu w Cloudflare | Hashe/stan sesji i grantów w SQLite. Refresh token Apple szyfrowany AES-256-GCM, z powiązaniem credential/subject/keyID; klucze są sekretami serwera | Purge sesji/credentials jest ograniczony i zależy od stanu usuwania. Usunięcie lokalnego tokenu nie dowodzi usunięcia jego kopii dostawcy lub historycznych wersji sekretów |
| Prywatny pseudonim i guard | Aplikacja → prywatna baza CloudKit przez SDK, z autoryzacją bieżącej sesji | Strefa związana z kontenerem/środowiskiem, iCloud userRecordName i backend accountID. Profil ma pseudonim; guard i tagi chronią stare zapisy. Ten prywatny rekord obsługuje SDK. Pseudonim użyty do publikacji jest osobno wysyłany do Cloudflare i rekordów publicznych | Cleaner działa tylko w przypisanej przestrzeni. Legacy `private-profile.v1` wymaga osobnego rozstrzygnięcia; jego wykrycie nie uprawnia do automatycznego usunięcia. Zaliczone syntetyczne SDK jednej tożsamości nie dowodzi dwóch kont |
| Profil publiczny, obecność, pozycja i utwór | Aplikacja → Cloudflare → publiczna baza CloudKit. Dokładna pozycja jest wejściem obliczeń; do rekordu trafia przybliżona siatka około 500 m. Utwór to tytuł i identyfikator, nie audio | Public profile: name. Presence: name, przybliżona pozycja, song/songID, generation i czasy. Odpowiedzi filtrowane przez gateway; SQLite przechowuje projekcje/hashe/statusy, nie nazwy lub współrzędne tych treści | Obecność ma termin 10 min, stop ukrywa ją wcześniej. Profil nie ma zwykłego TTL. Przełączenie klienta i usunięcie treści obecności po rzeczywistych 10 min przyjęte; nie obejmuje historycznych kopii |
| Wiadomości, blokady i zgłoszenia | Aplikacja → Cloudflare → publiczne typy CloudKit. Serwer sprawdza sesję, własność i politykę odczytu | Wiadomość: name/text/przybliżona pozycja. Blokada: targetID/blocked. Zgłoszenie: cel/powód; zgłoszenie zdjęcia także wersja/generation/hash obrazu. Metadane rekordów zawierają accountID/ownerKey, czasy i hashe | Wiadomości: 2 h, zgłoszenia obu rodzajów: 30 dni. Blokady nie mają zwykłego TTL. Zniknięcie z kanału nie dowodzi wykonania procesu usuwania pól |
| Zdjęcia profilu | Wybrany obraz → aplikacja → Cloudflare → CKAsset. Odczyt przez bramkę, Apple/CDN uczestniczy w przesyłaniu plików | Osobne image/thumbnail i manifesty wersji/hash; normalizacja w gateway. Publikacja, moderacja i ogląd mają osobne reguły. Lokalny cache jest związany z kontem i wersją | Cache kwalifikuje wpisy do 24 h i ma limity; lazy cleanup nie jest zegarem fizycznego nadpisania plików. Test transportu ASSET nie dowodzi wszystkich uprawnień A/B, pełnego hostingu ani usunięcia z kopii Apple/CDN |
| Antyspam i stan techniczny | Cloudflare otrzymuje platformowy adres IP i colo przy żądaniu | Budżet używa dziennego HMAC adresu/sieci; tabele zawierają klucz hash, okna i liczniki. Journale klienta przechowują minimalne metadane prób/recovery, nie kolejną kopię prywatnych kluczy serwera | Nie utożsamiać hashy z anonimowością. Wyłączenie aplikacyjnych logs/traces nie opisuje całej retencji infrastruktury dostawcy. Odtworzenie starego SQLite i pełna retencja są osobnymi bramkami |

**„Publiczna baza CloudKit” nie oznacza publicznego HTTP dostępu bez kontroli.** Projekt zakłada zamknięte zwykłe role i dostęp przez bramkę, bezpośredni SDK A/B jest przyjęty z niezależnym świadkiem serwera. Przepływ zwykłej aplikacji A/B przez bramkę pozostaje wymagany. Właściciel zaakceptował rolę administratora swojego konta: ma ono również dostęp SDK do danych społecznościowych poza ograniczeniem 3 km. Nie jest to szyfrowanie, które ukrywa te dane przed operatorem.

Lokalizacja do odczytu i publikacja obecności to oddzielne czynności. `AppServices.activate()` po przyjęciu wejścia może wznowić istniejące uprawnienie iOS bez nowego promptu. `CommunitySession.tick()` odświeża okolicę co15s także przy `isSharing=false`; otwarty czat też wysyła pozycję. `GatewayCommunityAPI` przekazuje dokładne latitude/longitude do Cloudflare. Ekran Welcome informuje już o serwerowym wykorzystaniu pozycji do funkcji lokalnych. Publiczny zapis jest przybliżony; ukryty profil nie oznacza braku serwerowego przetwarzania współrzędnych zapytania.

Niepewne wysłanie wiadomości ma lokalny journal obejmujący treść, nazwę i współrzędne próby. Przechowuje go Keychain z `WhenUnlockedThisDeviceOnly` i bez synchronizacji, oddzielnie dla zakresu konta. Nie należy więc deklarować, że dokładna pozycja istnieje wszędzie wyłącznie chwilowo w pamięci. To oddzielne od przybliżonej pozycji publicznej i retencji infrastruktury dostawcy.

Ograniczenie odległości dotyczy współrzędnych zadeklarowanych przez klienta. Nie jest dowodem fizycznego GPS. Dane już dostarczone odbiorcy mogą zostać zachowane przez niego mimo późniejszego cofnięcia widoczności.

## Co faktycznie oznaczają terminy

- `public-retention-policy.mjs` wyznacza terminy 600 000 / 7 200 000 / 2 592 000 000 ms dla obecności / wiadomości / zgłoszeń. Profile, blokady i avatary nie mają tej samej automatycznej reguły TTL.
- Proces retencji zastępuje zawartość minimalną barierą `erased=1`, ownerKey i retentionKey. Usuwanie konta ma odrębny deletionKey. Nie należy obiecywać usunięcia wszystkich metadanych identyfikujących wcześniejszy zapis.
- Sam licznik alarmów lub reguła ukrywająca przeterminowaną treść nie dowodzi usunięcia pól z CloudKit. Wyłączenie flagi retencji/kluczy, błąd dostawcy lub pending mogą opóźnić fizyczne wykonanie.
- Lokalny FileProtection, nadpisanie pliku, brak w SDK, usunięcie strefy oraz usunięcie z backupu/CDN to różne twierdzenia. Potwierdzać tylko zakres rzeczywistego wyniku.

## Manifest i teksty aplikacji

[PrivacyInfo.xcprivacy](../Echo/PrivacyInfo.xcprivacy) deklaruje tracking=false, brak domen tracking i sześć kategorii: zdjęcia/wideo, precyzyjna/przybliżona lokalizacja, UserID, Name oraz OtherUserContent. Wszystkie są oznaczone jako linked oraz AppFunctionality. Wskazane required-reason API to UserDefaults, FileTimestamp i SystemBootTime. To opis pliku; nie jest potwierdzeniem prawidłowości formularza App Store lub wszystkich manifestów zależności w podpisanym archiwum.

Przed dystrybucją porównać końcowy kod i SDK po R-09, zagregowany raport prywatności archiwum oraz faktyczne ustawienia dostawców. Klasyfikacja chwilowego GPS, IP/hashów, tokenów i diagnostyki wymaga weryfikacji według aktualnych definicji Apple; nie zmieniamy kategorii na podstawie domysłu. Nie opublikowano tu deklaracji w App Store Connect.

Rzeczywisty odczyt trzech własnych rekordów potwierdził brak treści w CloudKit po 10 min/2 h, z zachowaniem minimalnych barier. [Dowód](evidence/ordinary-development-real-retention-result-20261207.json). Nie potwierdza usunięcia kopii historycznych ani pełnej pojemności Free. Teksty produktu należy uzgodnić z zakresem tych dowodów przed publikacją.

W „Pomoc i kontakt” aplikacja Development korzysta z publicznego adresu `echoes.support@proton.me` ustawionego w bramce. Skrzynka służy do pomocy i opinii. Użytkownicy mogą zgłaszać wiadomości przez menu czatu. Przed dystrybucją sprawdzić odbiór poczty oraz potwierdzić obsługę zgłoszeń zgodnie z planem R-08/R-10.

## Źródła w repozytorium

- [Native request Apple](../EchoesCloudKit/Sources/EchoesCloudKit/AppleGatewayAuthorization.swift), [weryfikacja identity](../gateway/src/apple-identity.mjs), [vault refresh tokenów](../gateway/src/refresh-credential-vault.mjs), [stan/retencja auth](../gateway/src/authentication-state.mjs).
- [Pola publicznych rekordów](../gateway/src/public-record-schema.mjs), [reguły terminów i bariery](../gateway/src/public-retention-policy.mjs), [budżety sieci](../gateway/src/gateway-limits.mjs), [alarm](../gateway/src/gateway-maintenance.mjs).
- [Prywatne dane konta](PRYWATNE_DANE_KONTA.md), [cache zdjęć](../EchoesCloudKit/Sources/EchoesCloudKit/GatewayAvatarCache.swift), [czyszczenie danych lokalnych](../EchoesCloudKit/Sources/EchoesCloudKit/GatewayLocalAccountData.swift), [teksty ustawień](../Echo/Views/SettingsView.swift).
- [Aktualny wynik cyklu konta](WYNIK_CYKLU_KONTA_DEVELOPMENT.md), [następna planowana próba rzeczywistych danych](PLAN_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md), [pełna mapa pozostałych bramek](ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md).
