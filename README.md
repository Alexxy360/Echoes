# Echoes

> Kierunek rozwoju: migracja do CloudKit. Zwykły punkt wejścia nadal korzysta z adaptera Firebase; kontrolowany Debug ma podłączony nowy przepływ CloudKit/Cloudflare. Kolejność prac i odbiór opisuje [plan migracji](Docs/PLAN_MIGRACJI_CLOUDKIT.md), a wykonane modyfikacje — [dziennik zmian](Docs/DZIENNIK_ZMIAN.md).

Aplikacja iOS do odkrywania muzyki i rozmów w okolicy. Projekt edukacyjny inspirowany „Echoes” Pink Floyd; zachowuje mapę MapKit i kolorystykę pierwotnego prototypu.

## Wymagania

- iOS / iPadOS **26.1+**, Xcode **26.1+** (sprawdzono Xcode 27.1).
- Backend: **Node.js 22**, Java 21+ do emulatora Firestore; lokalne testy wykonano na Java 25.
- Dotychczasowy adapter: Firebase Auth Anonymous, App Check, callable Cloud Functions i Firestore. Zachowany do odbioru i przełączenia R-09; dokumentacja tej ścieżki nie jest instrukcją aktywacji nowych płatnych usług.
- Apple Music jest opcjonalne; integracja dotyczy aplikacji Muzyka, nie Spotify.

## Zachowanie i prywatność dotychczasowego klienta Firebase

Aplikacja uruchamia się z ukrytym profilem. Uprawnienie When In Use jest wymagane dopiero przy użyciu lokalizacji; Always i praca GPS w tle nie są włączone. Widoczność profilu oraz udostępnianie muzyki są osobnymi wyborami.

Bieżąca pozycja służy do zapytań o okolicę i jest przesyłana do backendu. Backend zapisuje wyłącznie pozycję przybliżoną do siatki około 500 m; nie przechowuje dokładnej trasy GPS. Publiczna mapa pokazuje przybliżone profile. Czat dotyczy okolicy około 3 km, z uwzględnieniem przybliżenia miejsca wiadomości, i nie zwraca współrzędnych wiadomości odbiorcom.

Obecność wygasa po 10 minutach bez odnowienia, wiadomości po 2 godzinach, zgłoszenia po 30 dniach. Widoczność wygasa niezależnie od fizycznego kasowania TTL. Utrata sieci może opóźnić natychmiastowe ukrycie profilu, co aplikacja sygnalizuje. Pseudonim i akceptacja zasad pozostają w UserDefaults; wiadomości są przechowywane przez klienta wyłącznie w pamięci procesu.

Backend ogranicza zapytania przestrzennie, sprawdza odległość przed wyborem strony wyników, uwierzytelnia autora i wymaga App Check poza emulatorami. Zapisy są limitowane, a ponowienie wiadomości z tym samym identyfikatorem jest idempotentne. Pozycja przekazana przez telefon nie jest dowodem fizycznego pobytu — nie obiecujemy odporności na fałszowanie GPS.

## Uruchomienie dotychczasowego klienta

1. Otwórz **Echoes.xcodeproj** i wspólny schemat **Echoes**.
2. Dodaj własny GoogleService-Info.plist do katalogu Echo, zgodny z projektem Firebase oraz Bundle ID aplikacji. Plik jest ignorowany przez Git.
3. Wybierz własny zespół podpisywania dla urządzenia.
4. Wdrożenie usług opisuje [Docs/DEPLOYMENT.md](Docs/DEPLOYMENT.md). Nowy klient nie będzie działał z samymi starymi regułami testowymi.

Do obejrzenia interfejsu bez backendu dodaj do zmiennych środowiska schematu Debug **ECHOES_DEMO_MODE=1**. To fikcyjne dane demonstracyjne, nie test produkcyjnego Firebase. Zmienna jest ignorowana w Release.

Do pracy z emulatorami dodaj **ECHOES_USE_EMULATORS=1** i uruchom lokalny backend. Debug automatycznie używa projektu demo-echoes. Domyślny host dla symulatora: 127.0.0.1; urządzenie fizyczne wymaga adresu lokalnego komputera w ECHOES_EMULATOR_HOST.

## Testy

```sh
swift test --package-path EchoesCore
npm ci --ignore-scripts
npm --prefix backend ci --ignore-scripts
npm run test:tooling
npm run test:backend
npm run test:integration
```

Testy UI uruchom przez Product → Test w schemacie Echoes. Testują prywatne wejście, wysłanie wiadomości, błąd bez utraty szkicu, ustawienia i największy Dynamic Type. Korzystają wyłącznie z trybu demonstracyjnego. Skrypt scripts/ci-ios.py automatyzuje kompilację Release i testy UI w CI; w jego środowisku może uruchomić dostępny symulator.

Workflow [.github/workflows/checks.yml](.github/workflows/checks.yml) sprawdza Swift, backend, reguły w emulatorze, audyt npm i aplikację iOS. Nie wdraża produkcji ani nie używa kluczy administracyjnych.

Narzędzia w głównym katalogu wymagają Node22+ (sprawdzone22.23.5, Java25 dla emulatorów). Root `.npmrc` pomija niewykorzystywane natywne zależności optional; osobne instalacje przez `--prefix backend` i `--prefix gateway` zachowują własną konfigurację. TAR8 jest przypisany tylko do FirebaseCLI, a test pakowania wywołuje jego rzeczywistą funkcję i odczytuje wynik systemowym tar. Test wymaga też nieobecności opcjonalnych re2/node-gyp. **Pełny rozwiązany graf optional nadal zawiera podatny TAR7:** nie włączać go ponownie bez migracji jego klienta i ponownej weryfikacji. Nie jest to stwierdzenie, że cały lockfile ma0luk. [Zakres i dowód aktualizacji](Docs/evidence/dependency-hardening-20261202.json).

Zależności runtime backendu i narzędzia mają pliki blokady. Root package.json zawiera jawne poprawki pośrednich zależności Firebase CLI; ich zgodność sprawdzono przebiegiem emulatorów. Przy aktualizacjach ponawiać te testy oraz sprawdzać pakowanie i wdrożenie na środowisku testowym.

## Struktura

- EchoesCore — modele, walidacja, czas, linki oraz testowalna sesja społecznościowa.
- Echo/Services — adapter Firebase, GPS, zdarzenia aplikacji Muzyka i składanie zależności.
- Echo/Views oraz ContentView i ChatView — komponenty SwiftUI i dostępne stany interfejsu.
- backend/src — funkcje serwerowe i testy domeny oraz integracji.
- firestore.rules — blokada bezpośredniego dostępu klienta do dokumentów.
- firestore.indexes.json — indeksy i konfiguracja TTL do wdrożenia.
- Docs/DEPLOYMENT.md — wdrożenie, ograniczenia, koszty i moderacja.

## Przed publikacją

Wymagane są rzeczywisty kontakt wsparcia, obsługa moderacji i odbiór docelowego backendu CloudKit/Cloudflare oraz klienta. Konfiguracja prywatności i manifest muszą odpowiadać faktycznemu wydaniu. Warunki i otwarte zależności zawiera instrukcja TestFlight poniżej.

Stare kolekcje users i messages nie są automatycznie migrowane ani usuwane. Fizyczne testy Apple Music, App Attest, baterii i urządzeń innych niż zweryfikowany symulator pozostają częścią odbioru urządzeniowego. Kod jest nadal projektem edukacyjnym; ten plik nie ustanawia nowej licencji.

## Migracja CloudKit i Cloudflare — bieżący stan

Pełny adapter społecznościowy, prywatny pseudonim, zdjęcia, moderacja i usuwanie są połączone w kontrolowanym `GatewayDevelopmentRuntime` dla Debug. Zwykły punkt wejścia i Release nadal używają Firebase. Aktywacja jest jawna i ograniczona do zaufanego origin oraz okna Development; podglądy UI używają danych syntetycznych.

Rzeczywiste dowody obejmują prywatny SDK na jednym koncie, schemat/metadane CloudKit, ograniczone query, logowanie Apple/code exchange z restartem i krótką rotacją oraz transport ASSET/upload/download-SHA. Nie zastępują odbioru całego Runtime, dwóch zwykłych kont, retencji lub docelowego Release.

- [Bieżący stan i otwarte bramki](Docs/ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md) — główne źródło stanu odbioru.
- [Plan migracji](Docs/PLAN_MIGRACJI_CLOUDKIT.md) i [dziennik](Docs/DZIENNIK_ZMIAN.md) — implementacja oraz historyczne wyniki.
- [Zakończony cykl testowego konta Development](Docs/WYNIK_CYKLU_KONTA_DEVELOPMENT.md) — rzeczywiste odnowienie po 25,74 h, usunięcie i serwerowy Apple revoke.
- [Niedokończona próba społecznościowa](Docs/WYNIK_PROBY_SPOLECZNOSCIOWEJ_JEDNEGO_KONTA.md) — zamknięta; spóźnione sprzątanie opisano jawnie. Backend ma wyłączone flagi/trasy i nie ma aktywnych sekretów. Profil, mapa, czat i retencja nadal wymagają odbioru.
- [Instrukcja kontrolowanych testów TestFlight](Docs/INSTRUKCJA_KONTROLOWANYCH_TESTOW_TESTFLIGHT.md) — warunki wydania, scenariusze i raport; nie jest potwierdzeniem gotowości lub zgodą na publikację.
- [Moduł natywny](EchoesCloudKit/README.md), [architektura](Docs/CLOUDKIT_ARCHITEKTURA.md), [model Individual](Docs/MODEL_UPRAWNIEN_INDIVIDUAL.md).

Aktualny Release nie ma jeszcze CloudKit w swoim szablonie uprawnień. Przed TestFlight potrzebne są R-09 i osobno przygotowana konfiguracja docelowa; TestFlight nie używa bazy CloudKit Development. Stare dane/usługi Firebase pozostają zachowane, bez automatycznej migracji lub usuwania.
