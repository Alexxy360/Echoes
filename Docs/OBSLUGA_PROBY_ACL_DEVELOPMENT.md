# Serwerowy inwentarz próby ACL Development

6 grudnia 2026, R-05-acl-server-preparation, baza `be8d146`. Narzędzie przygotowano i sprawdzono lokalnie. **Nie uruchomiono go z rzeczywistym kluczem, nie utworzono rekordów CloudKit i nie zmieniono grantów.** [Wyniki](evidence/ordinary-account-acl-server-local-verification.json). Pełny scenariusz SDK: [kontrola zwykłego konta](TEST_IZOLACJI_ZWYKLEGO_KONTA.md).

## Kontrakt

`gateway/scripts/acl-development-cli.mjs` ma pięć poleceń: prepare, inspect, seed, finish i cleanup. Prepare/inspect nie wymagają klucza ani aktywacji i nie mają ścieżki sieciowej. Pozostałe polecenia wymagają jawnego opt-in `ECHOES_ALLOW_ORDINARY_ACL_DEVELOPMENT=1`, prywatnego permitu i istniejącego lokalnego klucza Development. Nie ma zmiany celu na Production, bazę prywatną, inny kontener lub dowolny URL.

Przygotowanie przyjmuje lokalny schemat z zamkniętymi prawami wszystkich 12 badanych typów. Domyślne publiczne granty trzech typów powodują odmowę zamiast uruchomienia przewidywalnie niezaliczonej próby. Świeżość i kontekst eksportu należy potwierdzić w konsoli Apple przed uzyskaniem konkretnej zgody.

Inwentarz zawiera jeden losowy UUID próby, dwa nowe UUID prywatnych scope, hash schematu oraz stały katalog typów i zakres Development/public. Wylicza dokładnie 24 publiczne nazwy z osobnym prefiksem; nie przyjmuje nazw istniejących danych aplikacji. Powstaje w prywatnym katalogu 0700, pliki mają 0600. Zapisy stanu używają atomowego publikowania bez nadpisywania i fsync. Przed pierwszym wywołaniem zapisane są inwentarz, rezerwacja fazy i rezerwacja limitu. SQLite utrzymuje wyłączną blokadę procesu, aby dwa polecenia nie wykonały jednocześnie tej samej próby.

Permit wiąże zakres, hash inwentarza, model Individual z właścicielem jako administratorem, ID i publiczny fingerprint istniejącego klucza, hash porównawczy tożsamości operatora i jedno okno do30min. Klucz wycofanej diagnostyki jest odrzucany. Permit jest ponownie sprawdzany podczas IO; cofnięcie, modyfikacja, cofnięcie zegara, brak opt-in lub koniec okna zatrzymują kolejne żądania. Klucz prywatny jest czytany dopiero po tych kontrolach, nie trafia do raportu ani do aplikacji.

## Seed i plan urządzenia

Seed wykonuje trzy wywołania S2S:

1. Lookup24nazw z desiredKeys=[]: potwierdzenie nieobecności bez odczytu pól ewentualnego wcześniejszego rekordu.
2. Create12rekordów wyłącznie w nazwach .existing, po trwałym zapisie inwentarza wysłanej operacji.
3. Lookup12utworzonych rekordów, porównanie pól i wersji oraz zapis potwierdzenia seed.

Wcześniejszy rekord zatrzymuje zapis. Wynik EXISTS po wyścigu jest trwale oznaczany jako pomijany; cleanup go nie czyta dla pól ani nie usuwa. Nieznany wynik create nie powoduje ponowienia create.

Każdy rekord ma wyłącznie pole schemaVersion. Wartość diagnostyczna jest znacznikiem wyliczanym z SHA-256 UUID próby, a nie zwykłą wersją1. Native SDK używa tego samego znacznika przy create i wartości+1 przy update. Utrata odpowiedzi nie pozwala uznać obcego rekordu z typową wartością1 za własny rekord do usunięcia. To celowo syntetyczne rekordy spoza nazw i rejestru danych aplikacji; nie są poprawnymi rekordami domenowymi profilu, czatu lub obecności.

Po poprawnym seed narzędzie publikuje potwierdzenie oraz plik EchoesCloudKitACLProbe.json do przyszłej paczki diagnostycznej. Hash potwierdzenia wiąże plan urządzenia i jego raport. Plik zawiera wyłącznie identyfikatory diagnostyczne, hashe i okno; bez PEM, OAuth, tokenów lub keyID. **Nie instaluje i nie uruchamia aplikacji.**

## Finish i sprzątanie

Po zakończeniu SDK i odebraniu autentycznego raportu z kontenera aplikacji finish wymaga tego samego permitu/okna/klucza co seed. Sprawdza runID, hashe schematu/seed, dodatnią kontrolę prywatną i pełne 48 jawnych odmów w oczekiwanym porządku. Sam syntetyczny plik testowy nie jest dowodem rzeczywistego wykonania.

Finish wykonuje maksymalnie trzy kolejne wywołania: lookup24, warunkowe delete obecnych własnych rekordów i kontrolny lookup. Dla zaliczenia wszystkie12seed muszą zachować pola i tag, a wszystkie .new mają pozostać nieobecne. Cleanup używa wyłącznie aktualnego recordChangeTag, bez forceDelete i bez ponawiania konfliktu. Obce pola, inny typ lub znacznik powodują odmowę przed delete. Niepełny lub dopuszczony dostęp SDK nie jest zaliczany, nawet jeśli sprzątanie się powiedzie.

Zwykły przebieg ma sześć wywołań S2S. Dodatkowe polecenie cleanup może zużyć do trzech w pierwotnym pełnym oknie, z trwałym wspólnym limitem dziewięciu. Wydanej fazy seed/finish nie można powtórzyć po restarcie. Po wygaśnięciu cleanup wymaga odrębnego świeżego permitu cleanup, nowego UUID okna i konkretnej zgody; jego limit to trzy wywołania. Nie przywraca seed ani nie zmienia wcześniejszego wyniku SDK. Stan po cleanup opisuje potwierdzoną nieobecność w danym odczycie; nie zaliczamy niejednoznacznego testu jako poprawnego ACL.

Transport jest przypięty do API Apple Development/public, ogranicza JSON do64KiB, operacje do znanego inwentarza, odmawia redirectów i zatrzymuje dalsze IO po niebezpiecznym niedokończonym drain. Nie jest serwerem HTTP lub generycznym proxy. W razie zawieszonego IO CLI ma końcowy watchdog okno+8s; jego zakończenie nie stanowi dowodu zdalnej nieobecności.

## Kolejność rzeczywistej próby

1. Właściciel kończy logowanie do Apple. Odczytać świeży schemat we właściwym zespole/kontenerze Development i przygotować dokładną propozycję trzech grantów, jeśli nadal jest potrzebna.
2. Zatwierdzić jeden konkretny zakres ewentualnego importu i próby konta A. Wskazać rzeczywiste SHA, istniejący klucz, 12typów/24nazwy, dwie prywatne strefy, okno, limity i cleanup. Nowe prawa roli obejmą również istniejący klucz administratora w publicznej bazie, przy zachowaniu modelu Individual. Nie daje to dostępu do prywatnej bazy iCloud innych użytkowników.
3. Dopiero po zgodzie potwierdzić gotowość symulatora A, tożsamość inną niż operator i efektywne entitlements Development; zamrozić okno, wygenerować permit i wykonać seed.
4. Zbudować i zainstalować zgodną diagnostykę z przygotowanym plikiem, uruchomić jeden test SDK, odebrać jego raport i wyłączyć aplikację przed finish. Nie zmieniać konta na Macu lub fizycznym iPhonie.
5. Wykonać finish, zapisać rzeczywiste wyniki i potwierdzić cleanup; przy błędzie nie generować automatycznie nowego inwentarza lub okna. KontoB oraz pełne A/B przez bramkę nadal są osobnymi wymaganymi etapami.


## Weryfikacja pakietu symulatora przed seed — 6 grudnia

Pierwszy rzeczywisty seed i cleanup przeszły, lecz diagnostyka nie wystartowała. Przed kolejnym seed wymagany jest potwierdzony start nieaktywnego pakietu. Dla tej konfiguracji build Xcode z CODE_SIGNING_ALLOWED=YES/CODE_SIGN_IDENTITY=- tworzy sekcję Mach-O `__TEXT,__entitlements` z application-identifier22YC9RAP4P.mpvEcho.Echo, CloudKit Development i właściwym kontenerem. Systemowy podpis hosta ma pusty słownik uprawnień. Nie zastępować tej konstrukcji ręcznym wpisaniem uprawnień iOS do podpisu hosta; sam codesign --verify nie potwierdza prawidłowego środowiska lub uruchamialności symulatora. [Rzeczywista kontrola](evidence/ordinary-account-acl-simulator-packaging-verification.json).

Sterownik musi zachować etap, exit code/stdout/stderr każdego lokalnego polecenia, sprawdzić świeżą dostępność konta przed oknem i zatrzymać aplikację przed serwerowym finish/cleanup. Błąd startu po seed nie upoważnia do ponownego seed lub przekroczenia zatwierdzonego limitu. Po sprzątaniu odłączyć plan z faktycznie zainstalowanej aplikacji.


## Odbiór raportu po instalacji

Po **każdej** instalacji ponownie odczytać bieżący kontener danych `simctl get_app_container … data`; aktualizacja pakietu może zmienić jego ścieżkę. Nie przechowywać ścieżki sprzed instalacji jako miejsca oczekiwania na raport. Zatrzymanie procesu, bieżący runID, czas modyfikacji i ograniczenie rozmiaru raportu nadal obowiązują. 6 grudnia raport istniał od 21:06:29Z, lecz sterownik czekał w dawnym kontenerze. Odzyskany rzeczywisty wynik był negatywny, a publiczny cleanup wykonał się przed terminem.

Debug obsługuje jawne `ECHOES_CLOUDKIT_ACL_AUTORUN=1` w widoku diagnostycznym. Samo ustawienie tej zmiennej bez aktywnego planu nie uruchamia SDK. Pozostają wszystkie istniejące kontrole planu, czasu, konta i trwałe jednorazowe claim; zmienna nie daje prawa do ponowienia próby. Przed pierwszym automatycznym startem po instalacji sprawdzić brak claim i raportu danego inwentarza. Nie używać jej do dodatkowego przebiegu po ręcznym uruchomieniu. Po końcu ponownie zainstalować pakiet bez planu i sprawdzić jego brak w faktycznie zainstalowanej aplikacji.
