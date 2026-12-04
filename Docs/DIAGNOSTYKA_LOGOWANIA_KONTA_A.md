# Konto A — wynik diagnostyki natywnego logowania

Stan 1 grudnia 2026: **logowanie w symulatorze niezaliczone; przyczyna nieustalona.** To nie jest wynik testu uprawnień CloudKit. [Sanityzowany dowód](evidence/account-a-native-login-diagnostic.json).

Właściciel potwierdził działanie account.apple.com i panelu iCloud.com. Jedna ręczna próba na nowym, czystym iPhone17Pro/iOS26.4 zakończyła się tym samym błędem weryfikacji co wcześniejszy26.1. Safari w symulatorze wyrenderowało apple.com. Właściciel nie używa wskazanych VPN lub filtrów; ustawień nie zmieniano. Działająca strona nie dowodzi sprawności ścieżki uwierzytelniania.

Przy rzeczywistym błędzie o17:03:31 CET logi AuthKit zawierają -7005, AppleIDAuthSupport6, NSCocoaErrorDomain3840 oraz błąd parsowania odpowiedzi/SRP. Nie zapisano statusu HTTP tej odpowiedzi i nie ustalono źródła błędu. Wcześniejsze błędy transportu podczas startu symulatora nie dowodzą przyczyny późniejszego logowania. Zegar symulatora nie został zmierzony — polecenie date nie powiodło się. Pierwszy szeroki odczyt logu był ucięty; dopiero węższy odczyt zakończył się poprawnie. Surowe logi, adres konta i porównawczy identyfikator pozostają poza Git.

Przygotowano nieuruchomioną diagnostykę statusu/tożsamości SDK, bez operacji na rekordach. Sprawdzono CloudKit Development w sekcji __TEXT,__entitlements pliku Simulator; sama odpowiedź codesign dla symulatora nie wystarczała do tej kontroli. Nie wykonano instalacji, kontroli SDK ani prób ACL. Brak konta lub dostępu do całego kontenera nie może uchodzić za poprawną odmowę dostępu do istniejącego rekordu.

Nie ponawiamy tego samego logowania bez nowej przesłanki. Nie resetujemy kont, nie zmieniamy Apple ID fizycznego iPhone'a i nie wyłączamy zabezpieczeń sieci. Test właściciela na iPhonie kontynuuje podstawowy przepływ, lecz nie zamyka R-05: konto właściciela jest administratorem; nadal potrzebne są dwa zwykłe konta z pozytywną kontrolą SDK i sprawdzeniem granic dostępu.


## Przegląd oficjalnych źródeł — 4 grudnia 2026

Dokumentacja Apple nadal wymaga logowania iCloud w każdym używanym symulatorze lub urządzeniu przed dostępem do prywatnej bazy; konto iCloud jest odrębne od członkostwa Developer. [Enabling CloudKit in Your App](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app).

Apple opisuje także ograniczony dostęp web-only iCloud oraz uzyskanie pełnych funkcji po zalogowaniu konta na urządzeniu Apple. Sam działający panel w przeglądarce nie rozstrzyga więc stanu natywnego konta. Nie potwierdzono, że web-only jest przyczyną błędu tego konkretnego konta A. [Web-only access to iCloud](https://support.apple.com/en-us/102447).

Ograniczone wyszukanie dokładnych kodów i objawu w źródłach Apple nie dostarczyło potwierdzonego rozwiązania dla zestawu -7005/AppleIDAuthSupport6/3840 z tej próby. Starsze relacje innych użytkowników o regulaminie lub resetach nie są takim dowodem i nie uzasadniają powtarzania już nieudanych czynności. Nie wykonywano nowego logowania, resetu, zmiany konta, zabezpieczeń, diagnostyki SDK lub kontaktu z Apple. R-05 pozostaje otwarty.


Odczyt zainstalowanych środowisk z4grudnia: iOS26.1 (23B80 i23B86) oraz26.4 (23E244). Nie znaleziono innego zainstalowanego wydania do nowej próby porównawczej. Odczyt w piaskownicy nie połączył się z CoreSimulator; poprawny inwentarz uzyskano poza nią. Nie jest to dowód awarii symulatora ani przyczyny logowania. Żadnego środowiska nie pobrano, uruchomiono lub zresetowano.
