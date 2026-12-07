# Echoes

Klient iOS korzysta z przepływu CloudKit i bramki Cloudflare. Zwykły start Debug i Release prowadzi do nowego ekranu konta. SDK Firebase oraz zapasowy anonimowy backend zostały usunięte z aplikacji. Dawnych danych Firebase nie przeniesiono ani nie usunięto.

Obecny priorytet to działające logowanie Apple, pseudonim, mapa, obecność, czat i usuwanie konta. Zdjęcia profilowe są wyłączone w natywnym przepływie na życzenie właściciela. Kod rozszerzeń pozostaje zachowany do późniejszego etapu.

[Plan migracji](Docs/PLAN_MIGRACJI_CLOUDKIT.md), [dziennik zmian](Docs/DZIENNIK_ZMIAN.md), [dowody przełączenia klienta](Docs/evidence/main-client-core-cutover-local-verification.json).

## Uruchamianie

Otwórz `Echoes.xcodeproj`, schemat Echoes. Aplikacja używa lokalnych pakietów EchoesCore i EchoesCloudKit. GoogleService-Info.plist nie jest wymagany ani pakowany.

Do rzeczywistego działania potrzebna jest aktywna bramka i zgodna konfiguracja w podpisanej paczce. Bez niej logowanie jest niedostępne, a klient nie wraca do Firebase. Backend jest przygotowywany osobno; samo skompilowanie aplikacji nie oznacza uruchomienia usługi. Release wymaga CloudKit Production; dotychczasowe próby Debug pozostają w Development. Nie ma sekretów serwera w repozytorium lub aplikacji.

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

Prywatny pseudonim jest przechowywany w prywatnym iCloud użytkownika. Dane społecznościowe przechodzą przez bramkę; dokładna pozycja trafia do Cloudflare, a do CloudKit przybliżenie. Konto właściciela jest również administratorem w zaakceptowanym modelu Individual. Kontrolowane testy na rzeczywistych usługach i przygotowanie TestFlight pozostają do zakończenia. Historyczny backend Firebase i jego testy pozostają w repozytorium, ale nie są częścią klienta iOS.
