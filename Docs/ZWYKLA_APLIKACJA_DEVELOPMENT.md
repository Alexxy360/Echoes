# Zwykła aplikacja na CloudKit Development

Stan 7 grudnia 2026: backend Development jest aktywny, a zwykła wersja działa na iPhonie. Właściciel potwierdził logowanie Apple, trwały pseudonim, mapę, widoczność i dwie wiadomości oraz ich odczyt i zachowanie sesji po restarcie bez nowego arkusza Apple. [Rzeczywisty wynik](evidence/ordinary-development-activation-result-20261207.json). Zdjęcia profilowe są odłożone i wyłączone.

## Zmiana działania

Zwykły Debug odczytuje z podpisanej paczki `EchoesGatewayApplication` z `enabled=true`, właściwym origin, kontenerem `iCloud.mpvEcho.Echo` i `environment=Development`. Nie wymaga terminu krótkiej próby. Domyślny Debug w repozytorium ma zatwierdzoną aktywną konfigurację. CI podstawia osobny plik `Configuration/Echoes-UI-Tests-Info.plist` bez odbiorcy logowania; jego istniejące testy odmowy pozostają rzeczywistymi testami nieaktywnej paczki. Bez właściwej konfiguracji klient nadal odmawia logowania.

Release nadal wymaga Production. Kompozycja natywna odrzuca Development w Release oraz Production w Debug. Żądanie HTTP nie wybiera środowiska lub klucza serwera.

Backend otrzymał osobny tryb aplikacji Development: `GATEWAY_MODE=application`, zgodne oba środowiska Development i jawny UUID wdrożenia. Nie przyjmuje identyfikatora ani terminu próby. Nazwane instancje SQLite i checkpoint są oddzielone od prób, domyślnej starej instancji oraz Production. Nie wolno podłączać starej niepustej instancji do nowego trybu. Zmiana wdrożenia odcina spóźnione operacje.

Dotychczasowe próby pozostają ograniczone terminem. Nie zmieniono źródeł `GatewayDevelopmentActivation.swift` i `gateway-runtime.mjs`; testy nadal sprawdzają zamknięcie ich żądań po wygaśnięciu. Stały tryb aplikacji nie jest przedłużeniem wcześniejszej zgody na próbę.

## Pakowanie

`gateway/application-development.json` jest nieaktywną konfiguracją pakowania dla istniejącej usługi `echoes-lifecycle-development`. To plik dla lokalnego bundlera, nie konfiguracja do uruchomienia Wrangler. Wszystkie flagi funkcji, trasa i obserwowalność są wyłączone. Brak sekretów. Używa istniejącego namespace SQLite; nie tworzy migracji ani nowej klasy.

```sh
node gateway/scripts/bundle-community-development.mjs /absolute/output/parent --application-development
```

Pakowany jest zwykły `community-worker.mjs`; starszy `lifecycle-worker.mjs` nadal jest przeznaczony wyłącznie do izolowanych prób. Bundler nie wykonuje sieci ani wdrożenia. Obecne uruchomienie wykonano według [zatwierdzonego zakresu](ZAKRES_URUCHOMIENIA_APLIKACJI_DEVELOPMENT.md): pięć sekretów pozostaje wyłącznie w tej usłudze, a jeden ograniczony token wdrożeniowy został unieważniony po uploadzie. Nowe uprawnienia, odbiorcy lub Production wymagają odrębnego zakresu; tej samej przyjętej zgody nie ponawiamy dla już objętych nią czynności.

## Weryfikacja i granice wyniku

[Dowód lokalny](evidence/ordinary-development-application-local-verification.json): 916 wykonanych Swift / 2 sprzętowe pominięcia, 1102/1102 Node, 3/3 istniejących testów startu oraz unsigned Release. workerd ładuje rzeczywisty nieaktywny pakiet i sprawdza jego odmowę; przy aktywnych syntetycznych ustawieniach wiąże instancję z właściwym środowiskiem. Model protokołu sprawdza zapis, checkpoint, restart i odcięcie po zmianie wdrożenia. Pierwsze trzy niepowodzenia testów i poprawkę walidacji nowej nazwy zachowano w dowodzie.

Osobny rzeczywisty odbiór obejmuje już podpisany pakiet, właściwy profil Development, inicjalizację nowego pustego rejestru, odpowiedzi health/challenge200 oraz wyżej opisany przebieg na iPhonie. SQLite potwierdza jedno własne konto, jedną obecność i dwie wiadomości; dokładny odczyt CloudKit potwierdził trzy zgodne wersje rekordów. Nie wymaga zakładania i usuwania konta przed każdym otwarciem. Kontrola rzeczywistych terminów retencji jest odrębnym odczytem tych samych trzech rekordów, bez nowych zapisów. A/B, zakończenie retencji, dostępność przy większym obciążeniu oraz warunki wydania pozostają osobnymi otwartymi bramkami przed publikacją. Niczego nie wdrożono do CloudKit Production ani TestFlight.
