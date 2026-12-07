# Echoes

Klient iOS korzysta z przepływu CloudKit i bramki Cloudflare. Zwykły start Debug i Release prowadzi do nowego ekranu konta. SDK Firebase oraz zapasowy anonimowy backend zostały usunięte z aplikacji. Dawnych danych Firebase nie przeniesiono ani nie usunięto.

Obecny priorytet to działające logowanie Apple, pseudonim, mapa, obecność, czat i usuwanie konta. Zdjęcia profilowe są wyłączone w natywnym przepływie na życzenie właściciela. Kod rozszerzeń pozostaje zachowany do późniejszego etapu.

[Plan migracji](Docs/PLAN_MIGRACJI_CLOUDKIT.md), [dziennik zmian](Docs/DZIENNIK_ZMIAN.md), [dowody przełączenia klienta](Docs/evidence/main-client-core-cutover-local-verification.json).

## Uruchamianie

Otwórz `Echoes.xcodeproj`, schemat Echoes. Aplikacja używa lokalnych pakietów EchoesCore i EchoesCloudKit. GoogleService-Info.plist nie jest wymagany ani pakowany.

Zwykły Debug ma teraz podpisywaną konfigurację aktywnego CloudKit Development i istniejącej bramki Workers Free. Na iPhonie potwierdzono logowanie Apple, zapis/odczyt pseudonimu, mapę, widoczność, dwie wiadomości oraz zachowanie sesji i wiadomości po restarcie. [Dowód uruchomienia](Docs/evidence/ordinary-development-activation-result-20261207.json). Backend pozostaje aktywny bez krótkiego okna próby i bez stale włączonego Maca. Nie ma sekretów serwera w repozytorium lub aplikacji.

Release nadal wymaga osobnego CloudKit Production i nie ma aktywnego odbiorcy logowania. Nie wraca do Development ani Firebase. Wydanie produkcyjne i TestFlight nie zostały uruchomione.

Interfejs bez logowania, lokalizacji i sieci można obejrzeć w Debug z `ECHOES_DEMO_MODE=1`. Nie jest to dowód działania rzeczywistych usług.

## Sprawdzanie kodu

```sh
swift test --package-path EchoesCore
swift test --package-path EchoesCloudKit
python3 scripts/test_ci_ios.py
python3 scripts/ci-ios.py --mode release
python3 scripts/ci-ios.py --mode ui --core
```

Zwykły [CI](.github/workflows/checks.yml) sprawdza pakiety, gateway, Release i 31 testów podstawowego interfejsu. Wszystkie 110 metod UI pozostają w kodzie; [pełny rozszerzony workflow](.github/workflows/extended-ui.yml) jest uruchamiany ręcznie. Jego wcześniejsze błędy są zapisane i nie zostały uznane za zaliczone. Zielony wynik rdzenia nie oznacza odbioru zdjęć lub całej aplikacji do publikacji.

Testy UI używają osobnego nieaktywnego Info.plist, więc nie dziedziczą prawdziwej konfiguracji Development. Push zmieniający wyłącznie Markdown lub pliki dowodów JSON nie uruchamia ponownie całego CI; pull request pozostaje sprawdzany w całości. Zmiany schematów CloudKit nie są wyłączone tym filtrem.

Prywatny pseudonim jest przechowywany w prywatnym iCloud użytkownika. Dane społecznościowe przechodzą przez bramkę; dokładna pozycja trafia do Cloudflare, a do CloudKit przybliżenie. Konto właściciela jest również administratorem w zaakceptowanym modelu Individual. Kontrolowane testy na rzeczywistych usługach i przygotowanie TestFlight pozostają do zakończenia. Historyczny backend Firebase i jego testy pozostają w repozytorium, ale nie są częścią klienta iOS.
