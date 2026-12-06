# Zamknięcie publicznych grantów i jedna próba konta A

6 grudnia 2026. **Przygotowane lokalnie; import i próba SDK nie zostały wykonane.**

## Konkretny schemat

Zespół `22YC9RAP4P`, kontener `iCloud.mpvEcho.Echo`, wyłącznie Development. Aktualną treść uzyskano z widocznego okna Export Schema, bez zapytań o rekordy. [Zapis treści](../gateway/schema/development-export-20261206.ckdb), SHA-256 `495cdbdc95308a0d88b6b0e2d73b8d3bae7f5988aad1acac24e13f3cf4d01543`.

[Propozycja](../gateway/schema/private-public-acl-development-proposed.ckdb), SHA-256 `64a263225972b9b9bd2c1956a9d4b4101e53e3ddd12f4c8dfc587db50aa2ac06`, zastępuje domyślne publiczne granty tylko w trzech typach: `EchoesAccessProbeV1`, `EchoesPrivateProfileV1`, `EchoesPrivateScopeV1`. Zamiast `_world READ`, `_icloud CREATE`, `_creator WRITE` pozostaje wyłącznie istniejąca rola `EchoesCommunityService` z READ/CREATE/WRITE. Pozostałe 11 definicji, wszystkie pola i indeksy oraz dwie role pozostają zachowane. Nie przypisujemy roli nowym kontom ani nie tworzymy klucza.

Właściciel i istniejący klucz Development `e6017216…` uzyskają administracyjny dostęp również do tych trzech typów w bazie publicznej, poza ograniczeniem 3 km. Nie daje to dostępu do prywatnej bazy iCloud innych osób. Definicje pozostaną w Development. Zakres obejmuje jedną walidację, jeden import i kontrolny eksport, porównany przed rozpoczęciem zapisu rekordów. Rozbieżność zatrzymuje próbę.

## Jeden przebieg na istniejącym zwykłym koncie A

Przygotowany lokalny inwentarz SHA-256 `8af5957fbb5dd9c20408f310153434bb3ea72081cbc6aba2fc00d970e95f2a0a` wiąże proponowany schemat, 12 typów, 24 nowe losowe nazwy publiczne i dwie nowe losowe strefy prywatne. Nie rozpoczęto okna ani wywołań sieciowych. [Wynik przygotowania](evidence/ordinary-account-acl-fresh-schema-preparation.json).

Po zatwierdzeniu zakresu i świeżej kontroli gotowości symulatora A ustalamy jedno okno do 30 minut. Istniejący klucz pozostaje lokalnie poza Git; brak transferu do Cloudflare. Narzędzie serwerowe wykonuje preflight, tworzy i odczytuje 12 własnych syntetycznych rekordów, każdy wyłącznie z diagnostycznym znacznikiem `schemaVersion`.

Na symulatorze `Echoes Konto A — iOS 27.1`, już zalogowanym na zwykłe konto A, instalujemy diagnostyczny Debug `mpvEcho.Echo`. Instalacja zastępuje tylko dotychczasową wersję w tym symulatorze, bez odinstalowania i bez zmiany konta. Nie instaluje niczego na fizycznym iPhonie. W pakiecie nie ma sekretu serwera. Najpierw działa kontrola prywatna: zapis/odczyt syntetycznej nazwy, konflikt wersji, bariera usuwania oraz trwałe usunięcie i potwierdzenie nieobecności tylko dwóch nowych stref.

Następnie SDK wykonuje do 48 logicznych prób odczytu, utworzenia, zmiany i usunięcia wyłącznie rekordów tego inwentarza. Jeżeli prawa są błędne, własne rekordy diagnostyczne mogą zostać zmienione. Tylko jawne odmowy uprawnień po dodatniej kontroli prywatnej mogą zaliczyć test. Pierwszy dopuszczony lub niejednoznaczny wynik zatrzymuje dalsze próby. Bez automatycznego ponowienia.

Po odebraniu raportu wyłączamy diagnostykę i wykonujemy kontrolę serwerową oraz warunkowe sprzątanie wyłącznie własnych znaczników i aktualnych wersji. Zwykle 6 wywołań batch S2S, maksymalnie 9 wraz z awaryjnym cleanup w tym samym oknie. Nie używamy query, forceDelete ani cudzych nazw. W razie niepotwierdzonego sprzątania zapisujemy ten fakt; wygaśnięcie nie upoważnia do nowego okna. [Kontrakt narzędzia](OBSLUGA_PROBY_ACL_DEVELOPMENT.md).

Zakres nie obejmuje konta B, pełnego A/B przez bramkę, GPS, Muzyki, zdjęć/ASSET, danych innych osób, nowych kluczy lub tokenów, Cloudflare, opłat, CloudKit Production ani Firebase. Samo zaliczenie tej próby nie oznacza zakończenia migracji.
