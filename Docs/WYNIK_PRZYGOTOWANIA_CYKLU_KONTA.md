# Przygotowanie próby konta — wynik 28 listopada 2026

**Raport historyczny etapu przygotowania.** Po późniejszej dokładnej zgodzie transfer i logowanie zostały wykonane; [bieżący wynik cyklu](WYNIK_CYKLU_KONTA_DEVELOPMENT.md). Poniższy opis zachowuje stan wcześniejszych odmów.

Stan: utworzono zasoby i przygotowano telefon; **backend nieaktywny, klucze Apple nieprzekazane, logowanie i dobowe oczekiwanie nierozpoczęte**. [Dowody](evidence/runtime-lifecycle-development-preparation-executed.json).

## Wykonane działania

Po odpowiedzi właściciela „zgadzam sie” przyjęto zgodę na wcześniej opisany zakres i wyjaśniono cel okna30h. Prywatny receipt przypina pierwotny zakres z6bbab1f, SHA27a25082…, zachowany również jako niezmieniona kopia poza Git.

W panelu ponownie potwierdzono Workers Free. Utworzono `echoes-lifecycle-development`; kreator najpierw wystawił pusty Hello World, a jego trasę wyłączono przed wgraniem właściwego pakietu. Konserwatywny początek okna zapisano **28 listopada19:29:40 Europe/Warsaw**, przed tą pierwszą możliwą trasą. Nieprzesuwalny koniec: **30 listopada01:29:40 Europe/Warsaw** (00:29:40UTC). Ten termin nie był resetowany. To limit setupu i całej próby; rzeczywista dobowa część zacznie się dopiero po logowaniu Apple, którego jeszcze nie wykonano.

Utworzono jeden token API: wyłącznie nowy Worker, uprawnienie Individual Workers Editor, bez innych usług/konta. Payload polityki został sprawdzony przed utworzeniem. Token wygasa28listopada22:30UTC /23:30CET i ma być unieważniony po użyciu; obecnie pozostaje potrzebny do oczekującej aktywacji. Wartość zabezpieczono poza Git i nie wyświetlano.

Wgrano rzeczywisty nieaktywny pakiet z14129b1: index SHA03ccd172…, dwa Wasm i licencje. Utworzony jeden namespace SQLite `bd06dae982424319823d1a2cad3f56b2`, klasa CommunityAuthority. Odczyt API oraz odświeżony panel potwierdziły: właściwe bindingi, wszystkie flagi0, trasa/preview/logi/traces wyłączone,0sekretów. Nie zainicjalizowano przez workflow konta, rekordu CloudKit ani operacji SDK profilu. Etykieta „Production” w panelu jest nazwą środowiska Workera Cloudflare; konfiguracja kodu dopuszcza tu wyłącznie CloudKit Development.

Na iPhonie15Pro /iOS27.2.1 użyto istniejącego ważnego profilu tylko tego telefonu i istniejącego certyfikatu. Debug podpisany/zweryfikowany i zainstalowany bez odinstalowania lub kasowania danych. Lista CoreDevice początkowo pokazała USB z nieaktywnym tunelem; odczyt details ustanowił połączenie i instalacja się powiodła. Uruchomienie bez selektora env dało stały marker `ECHOES_GATEWAY_AUTH_CHECK state=unconfigured`. Konsolę zakończono sygnałem; nie twierdzimy, że był to aktywny test usług lub przechwytywanie ruchu.

## Wstrzymany krok

Pięć sekretów przygotowano wyłącznie lokalnie: istniejące SIWA QPBMSAY553 i CloudKit Development e6017216…8330b10 o zgodnych publicznych fingerprintach oraz trzy nowe niezależne klucze techniczne. Dwa przedstawienia tego samego polecenia activate odrzuciła automatyczna kontrola przed uruchomieniem procesu. Drugi wniosek nastąpił po kontroli dokumentu/zgody, dokładnego zestawu i destination; nie zmieniano sposobu wykonania, kodu lub uprawnień. Kontrola nadal uznała „zgadzam się” za niewystarczająco jednoznaczne dla dokładnego payloadu i usługi, wskazując starsze zakresy bez transferu.

Odczyt po odmowie potwierdził0sekretów i wyłączoną trasę. Nie istnieje intent aktywacji ani receipt transferu; niczego nie przekazano Apple/Cloudflare tym odrzuconym procesem. Nie omijamy odmowy przez UI lub inny skrypt. Dalsza aktywacja wymaga jawnego potwierdzenia pięciu nazw sekretów i tej konkretnej usługi.

Klucz CloudKit daje Cloudflare prawa właściciela-administratora całej publicznej bazy Development, także poza3km; nie daje dostępu do prywatnej bazy iCloud. SIWA nie ma podziału Development/Production. Po próbie aktywne bindingi zostaną odłączone, lecz kopie historyczne dostawcy mogą pozostać. Te skutki muszą być częścią potwierdzenia.

## Dalej

Po jednoznacznym potwierdzeniu: ta sama aktywacja do istniejącego deadline; pierwsze wywołanie ma zainicjalizować własny obiekt, a brak checkpointu musi blokować wyzwanie. Następnie odczyt metadata wyłącznie nowego namespace, create-only bootstrap dokładnego checkpointu, aktywacja/podpis aplikacji z tym samym deadline i jedno rzeczywiste logowanie. Dopiero wtedy zapisać verified_at i termin odnowienia po24h. Nie zmieniać zegara/interwału ani automatycznie otwierać nowego okna po błędzie lub spóźnionej odpowiedzi.

Bez zmian produktu, ponowienia niezmienionych testów lokalnych, danych użytkowników, GPS/Muzyki, CloudKitProduction, Firebase, publikacji TestFlight lub płatnych planów. Wcześniejsze1027testów i9focus pozostają wynikami ich etapów; nie są nowym odbiorem aktywnego Runtime.
