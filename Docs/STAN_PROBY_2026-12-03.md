# Stan próby społecznościowej — 3 grudnia 2026

Próba została zakończona wcześniej, ponieważ użytkownik musiał wyłączyć Maca z baterią 7%. Nie zaliczamy pełnego scenariusza profilu, mapy, czatu, retencji ani usuwania niepustego konta. Baza kodu: `f5ed721`.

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
