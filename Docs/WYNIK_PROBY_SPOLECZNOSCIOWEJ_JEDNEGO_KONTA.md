# Próba społecznościowa jednego konta — niedokończona i zamknięta

Zgoda obejmowała [zakres z commitu 885c05f](ZAKRES_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md): od 29 listopada, godz. 22:30 do 30 listopada, godz. 01:30 CET. Terminu nie przesuwano. **R-06 i R-07 pozostają niezaliczone.** [Dowody i ograniczenia](evidence/community-owner-activation-and-late-closure.json).

## Wykonane operacje

29 listopada o 22:31:58 CET aktywowano przygotowany pakiet w istniejącym `echoes-lifecycle-development` na Workers Free. Wykonano osiem ograniczonych żądań konfiguracji: nowy identyfikator próby, wybór odrębnej nazwanej instancji SQLite, pięć sekretów i pięć aktywnych flag. Token wdrożeniowy ograniczony do tej usługi unieważniono o 22:37:08 CET; API potwierdziło HTTP 401, a lokalną wartość usunięto.

Pierwsze żądanie inicjalizujące zwróciło odpowiedź inną niż JSON. Parser nie zachował jej statusu ani surowej odpowiedzi, więc nie przypisujemy mu udowodnionego HTTP 403. Oddzielny kontrolny odczyt `/health` zwrócił HTTP 403 / kod 1010. [Dokumentacja Cloudflare](https://developers.cloudflare.com/support/troubleshooting/http-status-codes/cloudflare-1xxx-errors/error-1010/) opisuje blokowanie domyślnego nagłówka klienta Python urllib na workers.dev. Przygotowano klienta z jawnym identyfikatorem Echoes i zapisem odpowiedzi przed parsowaniem, ale automatyczna kontrola odrzuciła ponowienie jako wykraczające poza opis jednego żądania. Wysłano konkretne pytanie; odpowiedź nie nadeszła przed końcem okna. Nie wykonano ponowienia ani obejścia odmowy.

Nie wykonano lokalnego utworzenia checkpointu, instalacji aplikacji, nowego logowania Apple, publikacji profilu, obecności, wiadomości ani operacji GPS lub Muzyki. Brak intent/receipt tych operacji. Panel metryk namespace pokazał tylko starą instancję w ostatnich 24 godzinach; jest to ograniczony widok metryk, a nie pełny inwentarz baz. Nie uznajemy nieudanej inicjalizacji za odbiór nowej instancji.

## Zamknięcie i uchybienie terminowi

**Sprzątania nie zakończono przed godz. 01:30 CET.** Po wznowieniu 30 listopada o 09:38 CET stwierdzono pozostawione flagi, sekrety i trasę. Data wygaśnięcia w pakiecie pozostała bez zmian; sama data nie stanowi dowodu wycofania sekretów.

Do 09:44:17 CET odłączono trasę i adresy podglądu, ustawiono 13 flag na 0 oraz usunięto pięć aktywnych powiązań sekretów. Panel potwierdził każde usunięcie. Usunięto też jednorazowy lokalny payload sekretów; oryginalne klucze Apple pozostały. Nie utworzono nowego tokenu wdrożenia, nie reaktywowano próby i nie zmieniano płatnego planu, danych innych osób, CloudKit Production, Firebase ani starych baz. Historyczne kopie dostawcy mogą pozostać. [Zrzut końcowych tras](evidence/community-owner-closed-routes.jpg).

Wcześniejsze pytanie o ponowienie jest nieaktualne. Okno jest zamknięte, a przygotowany operator odmawia wykonania po terminie. Następny rzeczywisty przebieg wymaga świeżego, konkretnego zakresu i dostępności właściciela. Przed nową aktywacją trzeba rozwiązać zależność końcowego odłączania dostępu od ciągłej obecności agenta. Nie uruchamiać kolejnego okna automatycznie.

## Równoległy wynik CI

CI #142 dla commitu `4cb640b` zakończył wszystkie 11 zadań: siedem sukcesów, trzy niepowodzenia (UI4, UI6 i wynik zbiorczy) oraz UI1 anulowane po limicie 35 minut. UI3 przeszło. Zachowano [pełny wynik i adnotacje](evidence/ci-142-terminal-result.json), bez restartu biegu i pomijania metod. Pełny odbiór wydania pozostaje otwarty.
