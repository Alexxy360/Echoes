# Echoes

Ta gałąź (`codex/cloudkit-cutover-candidate`) zawiera **kandydata końcowego przełączenia klienta**. Zwykły start prowadzi do wspólnego ekranu konta CloudKit/Cloudflare; SDK Firebase zostało usunięte z aplikacji iOS. Zmiana pozostaje oddzielona od `codex/foundation-hardening` do odbioru wymaganych funkcji. Produkt nie jest jeszcze gotowy do publikacji.

[Plan migracji](Docs/PLAN_MIGRACJI_CLOUDKIT.md), [dziennik wykonanych zmian](Docs/DZIENNIK_ZMIAN.md), [lokalne dowody kandydata](Docs/evidence/client-cutover-candidate-local-verification.json).

## Uruchamianie

Otwórz `Echoes.xcodeproj` i wybierz schemat Echoes. Klient używa lokalnych pakietów EchoesCore i EchoesCloudKit; GoogleService-Info.plist i SDK Google nie są potrzebne ani pakowane.

Zwykły start bez poprawnej zaufanej konfiguracji pokazuje nieaktywne logowanie. Nie uruchamia starego anonimowego konta lub zapasowego backendu. Release przyjmuje wyłącznie konfigurację Production z podpisanej paczki. Debug zachowuje dotychczasowe ograniczone okna Development. W repozytorium nie ma aktywnego docelowego wdrożenia lub sekretów serwera.

Do obejrzenia interfejsu bez logowania, GPS, Muzyki i sieci dodaj w schemacie Debug `ECHOES_DEMO_MODE=1`. Demo jest ignorowane w Release. Pozostałe narzędzia diagnostyczne są dostępne wyłącznie w Debug. Osobne próby logowania/usuwania zachowują interfejs Development; pełna próba społecznościowa korzysta już ze zwykłego ekranu konta, z zachowaniem terminu testu.

## Dane i dostęp

Prywatny pseudonim jest przechowywany w prywatnej bazie iCloud użytkownika. Profile udostępniane innym, zdjęcia, obecność, wiadomości i zgłoszenia używają chronionej bramki oraz publicznej bazy CloudKit dostępnej dla roli serwisowej. W przyjętym modelu Individual konto właściciela jest również administratorem; jego dostęp administracyjny wykracza poza ograniczenie 3 km.

Dokładna pozycja trafia do Cloudflare przy wyszukiwaniu okolicy również z ukrytym profilem. CloudKit otrzymuje przybliżenie. Odległość jest wyliczana na podstawie pozycji deklarowanej przez klienta; nie stanowi dowodu fizycznej obecności. Muzyka i widoczność wymagają osobnego włączenia. Usunięcie SDK Firebase usuwa również jego App Check; nowej bramki nie należy opisywać jako automatycznie atestowanej przez App Attest.

## Sprawdzanie kodu

```sh
swift test --package-path EchoesCore
swift test --package-path EchoesCloudKit
python3 scripts/test_ci_ios.py
python3 scripts/ci-ios.py --mode release
```

[Workflow CI](.github/workflows/checks.yml) obejmuje także pełne UI i gateway. Dotychczasowy backend Firebase, reguły i narzędzia pozostały na razie zachowane do końcowego wycofania; ich testy nadal istnieją. Instrukcje tego starego backendu nie są instrukcją wdrożenia klienta CloudKit.

Lokalna weryfikacja kandydata: czysty unsigned Release i cztery testy UI (4/4, bez pominięć), 23 kontrole sterownika CI. Zachowano wszystkie 108 wcześniejszych ciał testów, dodano jeden test zwykłego startu. Te wyniki nie zastępują pełnego CI ani odbioru rzeczywistych usług.

## Warunki przełączenia i wydania

Przed przeniesieniem kandydata do głównej gałęzi migracji nadal potrzebne są: rzeczywisty odbiór uprawnień zwykłych A/B i funkcji przez bramkę, retencja, wymagane pomiary i kontrole sprzętowe, obsługa moderacji i kontakt wsparcia, wycofanie starego backendu z aktywnego projektu, pełny zielony CI oraz podpisane archiwum. Szablon Release zawiera już CloudKit Production; nie jest to dowód zgodności profilu lub rzeczywistego podpisu. TestFlight i zmiany Production wymagają osobnego przygotowanego zakresu.

Punkt powrotu kodu: `b04c0e1`. Stare dane Firebase, konta, lokalne preferencje i poświadczenia pozostają zachowane; ich automatyczny import lub usuwanie nie jest częścią tego kandydata. Cofnięcie kodu nie cofa zmian schematu lub operacji danych wykonanych w usługach.
