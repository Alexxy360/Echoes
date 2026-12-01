# Konto A — wynik diagnostyki natywnego logowania

Stan 1 grudnia 2026: **logowanie w symulatorze niezaliczone; przyczyna nieustalona.** To nie jest wynik testu uprawnień CloudKit. [Sanityzowany dowód](evidence/account-a-native-login-diagnostic.json).

Właściciel potwierdził działanie account.apple.com i panelu iCloud.com. Jedna ręczna próba na nowym, czystym iPhone17Pro/iOS26.4 zakończyła się tym samym błędem weryfikacji co wcześniejszy26.1. Safari w symulatorze wyrenderowało apple.com. Właściciel nie używa wskazanych VPN lub filtrów; ustawień nie zmieniano. Działająca strona nie dowodzi sprawności ścieżki uwierzytelniania.

Przy rzeczywistym błędzie o17:03:31 CET logi AuthKit zawierają -7005, AppleIDAuthSupport6, NSCocoaErrorDomain3840 oraz błąd parsowania odpowiedzi/SRP. Nie zapisano statusu HTTP tej odpowiedzi i nie ustalono źródła błędu. Wcześniejsze błędy transportu podczas startu symulatora nie dowodzą przyczyny późniejszego logowania. Zegar symulatora nie został zmierzony — polecenie date nie powiodło się. Pierwszy szeroki odczyt logu był ucięty; dopiero węższy odczyt zakończył się poprawnie. Surowe logi, adres konta i porównawczy identyfikator pozostają poza Git.

Przygotowano nieuruchomioną diagnostykę statusu/tożsamości SDK, bez operacji na rekordach. Sprawdzono CloudKit Development w sekcji __TEXT,__entitlements pliku Simulator; sama odpowiedź codesign dla symulatora nie wystarczała do tej kontroli. Nie wykonano instalacji, kontroli SDK ani prób ACL. Brak konta lub dostępu do całego kontenera nie może uchodzić za poprawną odmowę dostępu do istniejącego rekordu.

Nie ponawiamy tego samego logowania bez nowej przesłanki. Nie resetujemy kont, nie zmieniamy Apple ID fizycznego iPhone'a i nie wyłączamy zabezpieczeń sieci. Test właściciela na iPhonie kontynuuje podstawowy przepływ, lecz nie zamyka R-05: konto właściciela jest administratorem; nadal potrzebne są dwa zwykłe konta z pozytywną kontrolą SDK i sprawdzeniem granic dostępu.
