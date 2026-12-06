# Konto A — wynik diagnostyki natywnego logowania

**Aktualny wynik, 6 grudnia 2026:** konto A zalogowane na iOS 27.1; natywne SDK potwierdziło dostępne iCloud oraz odrębną tożsamość od operatora. [Dowód](evidence/account-a-ios27-identity-verification.json). Brak operacji na rekordach aplikacji; pełne A/B i ACL nadal otwarte.

Historyczny stan 1 grudnia 2026: **logowanie w symulatorze niezaliczone; przyczyna nieustalona.** To nie jest wynik testu uprawnień CloudKit. [Sanityzowany dowód](evidence/account-a-native-login-diagnostic.json).

Właściciel potwierdził działanie account.apple.com i panelu iCloud.com. Jedna ręczna próba na nowym, czystym iPhone17Pro/iOS26.4 zakończyła się tym samym błędem weryfikacji co wcześniejszy26.1. Safari w symulatorze wyrenderowało apple.com. Właściciel nie używa wskazanych VPN lub filtrów; ustawień nie zmieniano. Działająca strona nie dowodzi sprawności ścieżki uwierzytelniania.

Przy rzeczywistym błędzie o17:03:31 CET logi AuthKit zawierają -7005, AppleIDAuthSupport6, NSCocoaErrorDomain3840 oraz błąd parsowania odpowiedzi/SRP. Nie zapisano statusu HTTP tej odpowiedzi i nie ustalono źródła błędu. Wcześniejsze błędy transportu podczas startu symulatora nie dowodzą przyczyny późniejszego logowania. Zegar symulatora nie został zmierzony — polecenie date nie powiodło się. Pierwszy szeroki odczyt logu był ucięty; dopiero węższy odczyt zakończył się poprawnie. Surowe logi, adres konta i porównawczy identyfikator pozostają poza Git.

Przygotowano nieuruchomioną diagnostykę statusu/tożsamości SDK, bez operacji na rekordach. Sprawdzono CloudKit Development w sekcji __TEXT,__entitlements pliku Simulator; sama odpowiedź codesign dla symulatora nie wystarczała do tej kontroli. Nie wykonano instalacji, kontroli SDK ani prób ACL. Brak konta lub dostępu do całego kontenera nie może uchodzić za poprawną odmowę dostępu do istniejącego rekordu.

Nie ponawiamy tego samego logowania bez nowej przesłanki. Nie resetujemy kont, nie zmieniamy Apple ID fizycznego iPhone'a i nie wyłączamy zabezpieczeń sieci. Test właściciela na iPhonie kontynuuje podstawowy przepływ, lecz nie zamyka R-05: konto właściciela jest administratorem; nadal potrzebne są dwa zwykłe konta z pozytywną kontrolą SDK i sprawdzeniem granic dostępu.


## Przegląd oficjalnych źródeł — 4 grudnia 2026

Dokumentacja Apple nadal wymaga logowania iCloud w każdym używanym symulatorze lub urządzeniu przed dostępem do prywatnej bazy; konto iCloud jest odrębne od członkostwa Developer. [Enabling CloudKit in Your App](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app).

Apple opisuje także ograniczony dostęp web-only iCloud oraz uzyskanie pełnych funkcji po zalogowaniu konta na urządzeniu Apple. Sam działający panel w przeglądarce nie rozstrzyga więc stanu natywnego konta. Nie potwierdzono, że web-only jest przyczyną błędu tego konkretnego konta A. [Web-only access to iCloud](https://support.apple.com/en-us/102447).

Ograniczone wyszukanie dokładnych kodów i objawu w źródłach Apple nie dostarczyło potwierdzonego rozwiązania dla zestawu -7005/AppleIDAuthSupport6/3840 z tej próby. Starsze relacje innych użytkowników o regulaminie lub resetach nie są takim dowodem i nie uzasadniają powtarzania już nieudanych czynności. Nie wykonywano nowego logowania, resetu, zmiany konta, zabezpieczeń, diagnostyki SDK lub kontaktu z Apple. R-05 pozostaje otwarty.


Odczyt zainstalowanych środowisk z4grudnia: iOS26.1 (23B80 i23B86) oraz26.4 (23E244). Nie znaleziono innego zainstalowanego wydania do nowej próby porównawczej. Odczyt w piaskownicy nie połączył się z CoreSimulator; poprawny inwentarz uzyskano poza nią. Nie jest to dowód awarii symulatora ani przyczyny logowania. Żadnego środowiska nie pobrano, uruchomiono lub zresetowano.

## Nowe środowisko —6 grudnia 2026

[Pobrano oficjalny iOS27.1/24A94232 i przygotowano osobny symulator](evidence/account-a-ios27-preparation.json). Xcode zarejestrował runtime także przy eksporcie; dostępny typ to iPhoneDuo. Dotychczasowy26.4 oraz konto fizycznego iPhone'a zachowano. Pierwszy bootstatus zakończył się kodem0, ale tekstem Data Migration Failed — nie traktujemy samego kodu jako gotowości. Następnie rzeczywiście pokazano działający ekran główny, Ustawienia i formularz ręcznego logowania Apple w DeviceHub. Przyczyny ostrzeżenia nie ustalono.

Przygotowano aktualny podpisany wariant wyłącznie do odczytu tożsamości, z niezmienionych217 źródeł i zgodnym Mach-O CloudKit Development. Zimny start tego wariantu wyłącza inicjalizację Firebase/gateway i nie uruchamia SDK samoczynnie. Surowej tożsamości operatora nie publikowano. Przy przygotowaniu wynik nowej próby logowania/SDK był jeszcze nieznany; użytkownik wpisał dane wyłącznie w oknie Apple. To jedna nowa przesłanka diagnostyczna, nie ponawianie niezmienionego26.4 i nie dowód naprawy AuthKit.


## Przyjęty wynik natywny — 6 grudnia 2026

Po potwierdzeniu przez użytkownika logowania zainstalowano i uruchomiono przygotowany wariant. Jedno naciśnięcie „Sprawdź konto” o 13:43:36 UTC dało „Konto iCloud: Dostępne” oraz „Porównanie: Inne konto”. Raport JSON z kontenera tej aplikacji potwierdził accountAvailable=true, accountMatchesServiceIdentity=false, tryb account-identity-only, właściwy kontener Development i brak błędu. Surowy identyfikator konta, porównawczy hash, e-mail i dane logowania pozostają poza Git. Nie inicjalizowano Firebase/bramki, nie czytano lub zapisywano profili ani innych rekordów aplikacji; nie zmieniono Apple ID telefonu. Sam dodatni wynik metadanych tożsamości nie jest kontrolą zapisu/odczytu prywatnego rekordu lub dowodem odmowy uprawnień publicznych. Nie wykonano logowania SIWA zwykłego A, testu B lub A/B. Nie powtarzamy zaliczonego odczytu tożsamości.

## Przygotowanie właściwego testu SDK — 6 grudnia

[Przygotowano diagnostykę SDK zwykłego konta](TEST_IZOLACJI_ZWYKLEGO_KONTA.md): dodatnia kontrola prywatna, 48 jednoznacznych odmów na 12 typach, jednorazowy plan i ścisłe rozróżnianie permissionFailure od błędów kontenera/sieci/nieistniejącego rekordu. Lokalnie 899 raportowanych testów Swift / dwa sprzętowe pominięcia / zero błędów; generator grantów 5/5 na Node 22 i Node 24, Debug/Release bez podpisu i format poprawne. Narzędzia nie uruchomiono na koncie. Świeży schemat, serwerowy inwentarz/cleanup, konkretna zgoda, rzeczywiste A oraz B i pełne A/B pozostają wymagane. [Dowody](evidence/ordinary-account-acl-local-preparation.json).

Nie powtarzano zaliczonej diagnostyki tożsamości, nie zmieniono konta iCloud ani nie instalowano nowej wersji. Historyczny eksport zawiera trzy domyślne publiczne granty wymagające świeżego sprawdzenia; nie oznacza to upublicznienia rekordów przechowywanych przez aplikację w prywatnej bazie.
