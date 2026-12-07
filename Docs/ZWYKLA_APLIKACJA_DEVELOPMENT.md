# Zwykła aplikacja na CloudKit Development

Stan 7 grudnia 2026: kod i lokalne pakiety przygotowane; zdalny backend pozostaje wyłączony. Zdjęcia profilowe są odłożone na wyraźne polecenie właściciela. Zakres bieżący to logowanie Apple, pseudonim, mapa, obecność, czat i usuwanie konta.

## Zmiana działania

Zwykły Debug może teraz odczytać z podpisanej paczki `EchoesGatewayApplication` z `enabled=true`, właściwym origin, kontenerem `iCloud.mpvEcho.Echo` i `environment=Development`. Nie wymaga terminu krótkiej próby. Bez tej konfiguracji nadal odmawia logowania. Domyślne pliki Info.plist w repozytorium pozostają nieaktywne; aktywną konfigurację przygotowano wyłącznie w lokalnej kopii pakietu do zatwierdzenia.

Release nadal wymaga Production. Kompozycja natywna odrzuca Development w Release oraz Production w Debug. Żądanie HTTP nie wybiera środowiska lub klucza serwera.

Backend otrzymał osobny tryb aplikacji Development: `GATEWAY_MODE=application`, zgodne oba środowiska Development i jawny UUID wdrożenia. Nie przyjmuje identyfikatora ani terminu próby. Nazwane instancje SQLite i checkpoint są oddzielone od prób, domyślnej starej instancji oraz Production. Nie wolno podłączać starej niepustej instancji do nowego trybu. Zmiana wdrożenia odcina spóźnione operacje.

Dotychczasowe próby pozostają ograniczone terminem. Nie zmieniono źródeł `GatewayDevelopmentActivation.swift` i `gateway-runtime.mjs`; testy nadal sprawdzają zamknięcie ich żądań po wygaśnięciu. Stały tryb aplikacji nie jest przedłużeniem wcześniejszej zgody na próbę.

## Pakowanie

`gateway/application-development.json` jest nieaktywną konfiguracją pakowania dla istniejącej usługi `echoes-lifecycle-development`. To plik dla lokalnego bundlera, nie konfiguracja do uruchomienia Wrangler. Wszystkie flagi funkcji, trasa i obserwowalność są wyłączone. Brak sekretów. Używa istniejącego namespace SQLite; nie tworzy migracji ani nowej klasy.

```sh
node gateway/scripts/bundle-community-development.mjs /absolute/output/parent --application-development
```

Pakowany jest zwykły `community-worker.mjs`; starszy `lifecycle-worker.mjs` nadal jest przeznaczony wyłącznie do izolowanych prób. Bundler nie wykonuje sieci ani wdrożenia. Wgranie lub aktywacja wymaga [zatwierdzenia przygotowanego zakresu](ZAKRES_URUCHOMIENIA_APLIKACJI_DEVELOPMENT.md).

## Weryfikacja i granice wyniku

[Dowód lokalny](evidence/ordinary-development-application-local-verification.json): 916 wykonanych Swift / 2 sprzętowe pominięcia, 1102/1102 Node, 3/3 istniejących testów startu oraz unsigned Release. workerd ładuje rzeczywisty nieaktywny pakiet i sprawdza jego odmowę; przy aktywnych syntetycznych ustawieniach wiąże instancję z właściwym środowiskiem. Model protokołu sprawdza zapis, checkpoint, restart i odcięcie po zmianie wdrożenia. Pierwsze trzy niepowodzenia testów i poprawkę walidacji nowej nazwy zachowano w dowodzie.

Te wyniki nie potwierdzają działania nowej zwykłej konfiguracji na prawdziwym backendzie. Następny krok to zatwierdzone uruchomienie Development i jeden przebieg aplikacji na iPhonie. Nie wymaga zakładania i usuwania konta przed każdym otwarciem. A/B, rzeczywista retencja, dostępność przy większym obciążeniu oraz warunki wydania pozostają osobnymi otwartymi bramkami przed publikacją. Niczego nie wdrożono do CloudKit Production ani TestFlight.
