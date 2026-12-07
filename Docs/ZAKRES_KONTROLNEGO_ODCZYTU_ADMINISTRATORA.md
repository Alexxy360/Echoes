# Jeden kontrolny odczyt administratora — Development

Przygotowanie: 7 grudnia 2026. **Próba nie została uruchomiona i wymaga zgody właściciela.**

Cel: ustalić, czy natywne SDK administratora widzi dokładnie te same syntetyczne rekordy co serwer. To wyjaśnia blokadę po wyniku `unknownItem` zwykłego konta A. Ten krok nie zalicza izolacji A/B i nie ponawia zakończonego zestawu A.

- Wyłącznie `iCloud.mpvEcho.Echo`, zespół `22YC9RAP4P`, publiczna baza **Development**. Nowy inwentarz SHA-256 `91c3901f286ffa98680c459b0a5f8118ee10b3bcbc5663b324783125cb4addc0`: 12 nowych własnych syntetycznych rekordów, po jednym istniejącym typie. Serwer sprawdza 24 dokładne losowe nazwy; dodatkowych 12 nie tworzy. Nie powstają prywatne strefy ani nowe typy.
- Istniejący klucz administratora `e6017216…` pozostaje lokalnie i zachowuje obecne prawa; nie przekazujemy go Cloudflare. Do 9 wywołań batch serwera łącznie, oczekiwane 6: sprawdzenie nazw, zapis, odczyt oraz warunkowe sprzątanie i potwierdzenie nieobecności. Obcy lub zmieniony rekord nie jest bezwarunkowo usuwany.
- Istniejący iPhone 15 Pro z kontem administratora. Instalacja przygotowanego podpisanego Debug zastępuje wersję deweloperską bez odinstalowania i bez kasowania danych: najpierw pakiet nieaktywny, potem aktywny zestaw, na końcu ponownie nieaktywny pakiet. Używamy istniejącego certyfikatu i profilu, bez odnowienia capabilities. SHA-256 podpisanego pliku wykonywalnego pakietu nieaktywnego: `df52dfe38b831ddfdcd1b6e56d7e921a0ee92b1a730660bc4f6f15312c8bee14`. Dodanie wejścia wymaga ponownego podpisu wyłącznie lokalnej kopii.
- Najpierw odczyt dostępności/tożsamości iCloud, bez profilu. Tylko gdy potwierdza istniejącego administratora, zaczynamy jedno nieprzedłużane okno do **20 minut**. Następuje jeden przebieg SDK: najwyżej 12 odczytów dokładnych rekordów z kontrolą wersji; brak natywnego zapisu/usuwania, ponowienia i prób zwykłych ACL. Sprawdzanie konta w trakcie obejmuje systemowe odczyty dostępności/tożsamości. Błąd zatrzymuje przebieg.
- Telefon musi pozostać podłączony i odblokowany podczas próby. Nie ma logowania Apple/Face ID, mapy, GPS, Muzyki, zdjęć ani danych profilu. Do Maca kopiowane są wyłącznie dwa pliki diagnostyczne tej próby: potwierdzenie tożsamości bez surowego identyfikatora oraz raport odczytów ze skrótami nazw/tagów.
- Raport czeka najwyżej 8 minut; następnie serwer sprząta tylko dane tego inwentarza, a telefon otrzymuje nieaktywny pakiet bez wejścia. Przerwanie połączenia może uniemożliwić natychmiastową instalację nieaktywnego pakietu; sam plan wygasa po stałym terminie, a trwałe zajęcie blokuje powtórzenie.

Pakiet jest podpisany i zweryfikowany, lecz nie zainstalowany na telefonie. Sterownik przeszedł sprawdzenie offline: brak wywołań urządzenia i chmury. Nie utworzono okna ani permitu i nie użyto klucza serwerowego. Prywatne artefakty i sterownik pozostają poza Git; ich skróty są w [dowodach przygotowania](evidence/acl-owner-control-device-preparation.json).

Bez nowych kont, kluczy, grantów lub importu schematu, Cloudflare, opłat, cudzych danych, CloudKit Production i zmian Firebase. Zgoda dotyczy tylko tego świeżego inwentarza i jednego przebiegu.

## Wynik — zakres wykorzystany i zamknięty

Właściciel zatwierdził cały zakres. [Rzeczywisty wynik](evidence/acl-owner-control-development-result-20261207.json): 12/12 odczytów SDK administratora zgodnych z dokładnymi nazwami, typami, znacznikiem i tagami serwera; bez natywnych mutacji. Sześć batch serwera łącznie, potwierdzona nieobecność wszystkich 24 nazw, bez blokowanych obcych rekordów. Nieaktywny pakiet przywrócony, telefon można odłączyć. Okno 00:24:19–00:44:19 UTC; zakończenie 00:24:34 UTC. Brak kolejnej próby, przedłużenia i odbioru zwykłych ACL.

Przed startem SDK i okna pierwsze lokalne uruchomienie miało złą kolejność argumentów devicectl. Zachowano błąd; polecenie skorygowano w tym samym zatwierdzonym zakresie, bez zużytych operacji SDK lub serwera. Po rzeczywistym starcie nie było ponowienia. Późniejsze operacje zapisujące nowe dane wymagają odrębnego przygotowanego zakresu; tego inwentarza nie uruchamiać ponownie.
