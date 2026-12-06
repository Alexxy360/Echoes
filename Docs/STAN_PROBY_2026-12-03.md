# Stan próby społecznościowej — 3 grudnia 2026

**Aktualizacja6 grudnia:** [dokończenie zachowanego biletu jest przyjęte](WYNIK_DOKONCZENIA_PRYWATNEGO_USUWANIA.md): private ACK 1, removed i brak konta/sesji/credentials. Dalszy tekst zachowuje historyczny wynik3 grudnia; nie jest aktualną informacją o pozostającym koncie.

Poranna próba została zakończona wcześniej, ponieważ użytkownik musiał wyłączyć Maca z baterią 7%. Nie zaliczamy pełnego scenariusza profilu, mapy, czatu, retencji ani usuwania niepustego konta. Baza kodu: `f5ed721`.

## Potwierdzone

- Jedno zatwierdzone ponowienie aktywacji zadziałało po odczekaniu i kontroli trasy. Oryginalny błąd 404/1042 zachowano; przyczyna propagacji pozostaje hipotezą. Łącznie 18 wywołań konfiguracji i 3 żądania bez sekretów.
- Osobna instancja SQLite była pusta. Bootstrap własnego checkpointu CloudKit Development zaliczony trzema dokładnymi wywołaniami, bez innych rekordów.
- Podpisany Debug zainstalowano bez odinstalowania aplikacji. Użytkownik potwierdził Apple/Face ID; nową tożsamość sprawdzono w osobnej bazie. Na fizycznym iPhonie otwarto mapę i odczytano początkowy prywatny pseudonim.

## Nieprawidłowości i ograniczenia

- Po naciśnięciu „Zapisz pseudonim” użytkownik wrócił do ekranu „Logowanie — Development” z aktywną sesją. Ponowny odczyt pokazał poprzednią nazwę. Przyczyna nieustalona; aktualizacja profilu niezaliczona.
- Szybkie włączenie/wyłączenie/włączenie widoczności wywołało limit prób. Kod ogranicza publikację obecności do jednej na 5 sekund. Brak dowodu dokładnego kodu serwera; nie przypisujemy mu bezwarunkowo przyczyny.
- Następnie widoczność była nieaktywna, a ekran prosił o aktualną lokalizację, pomimo wcześniej widocznej pozycji. Nie uznano tego za cofnięcie zgody iOS; przyczyna wymaga diagnostyki.
- Nie wysłano dwóch wiadomości. Nie przeprowadzono rzeczywistej retencji 10 minut/2 godzin, kontrolowanego offline ani usuwania konta. Nie zastępujemy tych dowodów filtrem widoku lub licznikami alarmów.

## Zamknięcie i wznowienie

Zdalny operator potwierdził zamknięcie: 11 wywołań, obie trasy wyłączone, 13 flag wyłączonych, 0 aktywnych bindingów pięciu sekretów. Token wdrożeniowy usunięto; panel pokazał pustą listę tokenów konta. Osobny proces czasowego zamknięcia zatrzymano dopiero po potwierdzonym zamknięciu zdalnym. Nie przedłużono okna. Historycznych kopii dostawcy nie usuwano.

Nie usunięto nowego konta ani własnych treści testowych. Ich kontrolowany inwentarz i usunięcie pozostają do wykonania. Próba zatrzymania procesu iPhone’a zwróciła CoreDevice 4016 po rozłączeniu; użytkownika poproszono o ręczne zamknięcie Echoes. Nie deklarujemy zatrzymania procesu ani automatycznego fizycznego kasowania przy wyłączonej usłudze.

Prywatny checkpoint, receipts i niezbędne dotychczasowe klucze szyfrowania zachowano lokalnie poza Git z prawami 0700/0600. Nie reaktywować starego okna. Najpierw zdiagnozować błędy lokalnie; następna próba zewnętrzna wymaga świeżego konkretnego zakresu. Bez zmian Production, Firebase, cudzych danych i planów płatnych.

## CI

Pierwsza próba CI151: backend, testy jednostkowe i Release zaliczone; oba zadania UI nie otrzymały hostowanych maszyn ARM i nie rozpoczęły testów. W panelu GitHub ponowiono wyłącznie niewykonane zadania i zależny agregat jako próbę 2, ten sam commit. Próba 2 również zakończyła się niepowodzeniem: grupa 1 przekroczyła 300 sekund przy uruchamianiu systemu symulatora, przed kompilacją/testami; w grupie 0 dwie metody największego tekstu przekroczyły 180 sekund. Nie zaliczono całego UI. [Pełne wyniki obu prób i przegląd logów](evidence/ci-151-terminal-result.json). Wyłączenie lokalnego Maca nie zatrzymywało hostowanych zadań GitHub.


## Poprawki po wznowieniu pracy

[Weryfikacja lokalna](evidence/community-recovery-local-verification.json): 30/30 Core; CloudKit raportuje 858 testów, 856 zaliczonych i dwa jawne sprzętowe skipy; trzy istniejące scenariusze profilu/czatu przy standardowym tekście 3/3, bez retry lub skip; unsigned Release poprawny. 217 źródeł nie zmieniło się podczas sprawdzania, projekt właściciela zachowany. Lokalny Xcode 27.1 różni się od Xcode 26.6 użytego w CI151.

- Wymuszone zamknięcie mapy po błędzie autoryzacji nie uruchamia już automatycznego odtworzenia sesji, które kasowało komunikat błędu. Zwykły powrót nadal odświeża poprawną sesję. Nowe testy sprawdzają zachowanie błędu, jawną naprawę i brak wznowienia zawieszonego konta. To naprawa utraty informacji o błędzie, nie dowód usunięcia pierwotnej przyczyny nieudanego zapisu profilu.
- Klient odczekuje znane minimum 5 sekund po potwierdzonej publikacji obecności. Widok pokazuje odliczanie. Ukrycie nie jest blokowane przez odliczanie, upływ czasu nie publikuje automatycznie, nowe konto nie dziedziczy ograniczenia starego. Błąd limitu pokazuje otrzymany czas Retry-After, gdy jest prawidłowy.
- Odświeżanie GPS wykonuje ograniczony restart standardowych aktualizacji zamiast ignorowanego przy ich działaniu `requestLocation()`. Wznowienie rejestruje czas rozpoczęcia, aby nie restartować od razu trwającego ustalania pozycji. Nadal obowiązują zgoda, aktywny ekran i walidacja wieku/dokładności; nie wprowadzono pracy w tle. Dla udzielonej zgody przycisk mówi „Odśwież lokalizację”. Według [Apple requestLocation](https://developer.apple.com/documentation/corelocation/cllocationmanager/requestlocation%28%29) nie działa przy uruchomionej usłudze, a [stop/start wymusza nowy początkowy odczyt](https://developer.apple.com/documentation/corelocation/cllocationmanager/startupdatinglocation%28%29). Brak nowego testu rzeczywistego sensora; nie uznano tego za udowodnioną jedyną przyczynę zdarzenia na telefonie.
- Limit oczekiwania CI na start symulatora wynosi teraz 600 zamiast 300 sekund. Brak automatycznego ponowienia startu, zmiany limitu testów 180 sekund lub pomijania scenariuszy; 14 kontraktów sterownika poprawnych. Nie deklarujemy naprawy dwóch timeoutów największego tekstu.

Następny zewnętrzny etap powinien być krótką diagnostyką i kontrolowanym usunięciem istniejącego własnego konta, po przygotowaniu świeżego konkretnego zakresu i zgody. Nie zaczynać kolejnej długiej retencji przed rozpoznaniem błędu zapisu.

## Wieczorna diagnostyka istniejącego konta — zamknięta

[Dowody](evidence/community-recovery-trial-20261203-result.json). Po świeżej konkretnej zgodzie użyto tej samej usługi/instancji/checkpointu i istniejącego konta, bez nowego logowania, bootstrapu lub kluczy Apple. Stały koniec 20:10 CET, zamknięcie od 20:07. Wykonano 12 wywołań aktywacji, 2 kontrole bez sekretów, 6 ograniczonych zapytań SQL i 2 dokładne odczyty jednego własnego rekordu CloudKit.

- Dotychczasowa sesja wróciła bez SIWA. Użytkownik zapisał nazwę i po ponownym otwarciu ustawień potwierdził odczyt „EchoTest03B”. Przyjęto ten ograniczony scenariusz, bez dowodu zimnego restartu ani ustalenia pierwotnej przyczyny porannego błędu.
- Nie włączano obecności, Muzyki, zdjęć lub wiadomości. Własny dawny rekord obecności już nie zawierał treści; po żądaniu usunięcia potwierdzono minimalną barierę deletion. To nie odbiór terminowej retencji 10 minut/2 godzin.
- **Bieżące konto nie jest w pełni usunięte.** Końcowy SQL: 1 rekord konta, 0 sesji, 0 zachowanych credentials providera, 0 nieusuniętych rekordów publicznych, 1 minimalna bariera, public_status=deleted, private_ack=0, apple_status=retained-tokens-processed, local_status=blocked i brak completed_at. Bilet „Zapisane usuwanie 2” pozostaje na telefonie. Nie tworzyć nowego żądania ani konta.
- Starsze zakończone potwierdzenie było wyświetlone nad bieżącym. Deklaracja użytkownika „usunęło” nie została uznana za pełny odbiór po sprzecznym SQL. Poproszono o dokończenie istniejącego żądania; do zamknięcia nie potwierdzono prywatnego etapu. Sterowanie podglądem Device Hub było niedostępne; nie zastosowano innego mechanizmu klikania.
- Przy pierwszym pakowaniu dwie biblioteki Debug nie miały podpisu mimo udanego top-level deep verify. Podpisano i osobno sprawdzono obie oraz podpis główny; ta sama kompilacja uruchomiła się po ponownej instalacji bez odinstalowania. Przed kolejną instalacją sprawdzać każdy dołączony dylib, a nie tylko cały pakiet.

Niezależny proces zamknął dostęp o **20:07:11 CET**: 11 wywołań, 13 flag 0, 0 aktywnych sekretów, Worker i preview URL wyłączone. Token usunięto przed jego wygaśnięciem; panel pokazał pustą listę. Próba zatrzymania procesu telefonu została odrzucona przez automatyczną kontrolę i nie została wykonana ani ponowiona. Nie deklarujemy zatrzymania aplikacji. Biletu i danych telefonu nie kasowano. Receipts zachowano lokalnie poza Git; kopii historycznych dostawcy nie usuwano. Nie reaktywować tego planu.

## Poprawka kolejności żądań i CI152

GatewayDeletionHost zachowuje niezakończone żądania przed zakończonymi potwierdzeniami, bez usuwania historii i automatycznego rozpoczynania pracy. Nowy test odtwarza stare zakończone konto i nowe bieżące żądanie oraz ponowne otwarcie hosta. Wszystkie 19 testów tego hosta i strict format przeszły. Ta poprawka nie była instalowana na telefonie.

[CI152](evidence/ci-152-terminal-result.json), commit a20dd6d: backend i unsigned Release zaliczone; unit oraz UI1 nie dostały maszyny ARM i nie rozpoczęły testów. UI0 zgłosił trzy błędy w oczekiwaniu na stan zgody=1, w tym jeden przy standardowym tekście. Bez retry. Nie zaliczono całego UI ani nie wyliczano liczby sukcesów z niepełnego zestawienia. [Końcowa poprawka testu](evidence/consent-switch-hit-testing-verification.json) używa jednego tapnięcia w widoczny przełącznik przy prawej krawędzi wiersza. Natywny Toggle i polityka zgody pozostają zachowane; odrzucono eksperymentalne zmiany układu. Wszystkie trzy wskazane scenariusze przeszły na tej samej wersji źródeł (1 standardowy + 2 istniejące automatyczne), bez retry/skip, a końcowy unsigned Release przeszedł. To nie odbiór całego zdalnego UI.

## R-10 — 4 grudnia, stabilizacja testów i kolejki ARM

Zapis zdarzenia i zrzut standardowego testu pokazały, że natywne tapnięcie trafiało w środek etykiety, a nie widoczny switch. Wcześniejsze rozdzielenie etykiety i kontener dostępności nadal dawały ramkę370pt i oblały dodatkową diagnostyczną asercję przed tapnięciem; wycofano te zmiany produktu. Natywne tapnięcie środka oblało rzeczywiste value=1. Końcowy helper kieruje pojedynczy tap w trailing control, nie wylicza rozmiaru kciuka z UIKit ani nie wykonuje drag. Zachowano label/enabled, początkowe value0, końcowe value1, brak automatycznej publikacji i nową zgodę po ponownym wyborze. [Pełny lokalny wynik i nieudane warianty](evidence/consent-switch-hit-testing-verification.json).

Workflow uruchamia UI po zaliczeniu unit oraz po jednej grupie naraz. Zachowano106metod/15klas, grupy51/55, fail-fast=false,120min/grupę i180s/metodę. Jeśli unit nie przejdzie, UI nie startuje, a agregat pozostaje niezaliczony. To zmniejsza jednoczesne zapotrzebowanie na ARM po dwóch rzeczywistych nieudanych pozyskaniach hostów; nie gwarantuje dostępności dostawcy. YAML i14kontraktów poprawne; potrzebny pełny nowy CI.
