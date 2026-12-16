# EchoesCloudKit

Natywna warstwa migracji Echoes: tożsamość Apple/iCloud, sesje bramki, prywatny pseudonim, obecność/czat, chronione zdjęcia, moderacja i trwałe usuwanie. Jest zależnością aplikacji. Zwykły `AppServices` w Debug i Release używa tego pakietu oraz bramki Cloudflare. Debug łączy się z CloudKit Development, a Release wymaga skonfigurowanego CloudKit Production. Sam pakiet nie rejestruje usług Apple, nie wdraża backendu ani nie nadaje ról.

[Bieżący odbiór i ograniczenia](../Docs/ODBIOR_MIGRACJI_STAN_I_KOLEJNOSC.md) są głównym źródłem stanu. [Plan](../Docs/PLAN_MIGRACJI_CLOUDKIT.md) i [dziennik](../Docs/DZIENNIK_ZMIAN.md) zachowują wyniki historyczne; ich dawne liczby testów nie opisują automatycznie bieżącego commitu.

## Główne komponenty

| Obszar | Implementacja i kontrakt |
| --- | --- |
| Konfiguracja/tożsamość | CloudKitConfiguration, NativeCloudKitAccountSource, CloudKitAccountSession i revision konta. Konfiguracja pochodzi z zatwierdzonego buildu. |
| Logowanie i sesje | GatewaySignInHost, GatewaySessionController, GatewayHTTPClient, NativeAppleGatewayAuthorizer i KeychainGatewaySessionStorage. Oddzielne access/renewal i trwałe odzyskiwanie nieznanej rotacji. [Sesja](../Docs/NATYWNA_SESJA_GATEWAY.md). |
| Prywatny profil | PrivateAccountScope, PrivateProfileStore i NativePrivateProfileDatabase: iCloud + konto Echoes + środowisko, konflikt wersji, bariera usuwania i sprawdzenie tożsamości po IO. Podłączone do onboarding/ustawień. [Pseudonim](../Docs/TRWALY_PSEUDONIM_IOS.md). |
| Mapa i czat | GatewayCommunityClient/Host/Domain, chroniony journal wiadomości i adapter CommunityClient. [Natywny adapter](../Docs/NATYWNY_ADAPTER_SPOLECZNOSCIOWY.md), [kontrolowany widok](../Docs/KONTROLOWANY_WIDOK_SPOLECZNOSCIOWY.md). |
| Zdjęcia | HTTP, manifest/SHA, ImageIO, cache per konto i aktualnie autoryzowane uchwyty, upload/owner preview/publikacja oraz trwałe intencje. [Plan i kontrakty](../Docs/PLAN_AVATAROW_CLOUDKIT.md). |
| Moderacja | Rozłączne hosty/journale zgłoszeń wiadomości, zdjęć i decyzji operatora, bootstrap pending przed nową prezentacją. [Integracja Runtime](../Docs/PODLACZENIE_OPERATORA_ZDJEC_RUNTIME_PLAN.md). |
| Usuwanie | GatewayDeletionHost/Controller, bilet/status w Keychain, NativePrivateProfileDatabase i selektywne czyszczenie lokalnego scope. [Przepływ](../Docs/NATYWNE_USUWANIE_UI.md). |

`Echo/Services/GatewayDevelopmentRuntime.swift` składa rzeczywiste zależności; `GatewayAuthCheckView` jest kontrolowanym ekranem wejścia. Brak/wygasła aktywacja odcina tworzenie natywnych źródeł oraz wywołania API. Podglądy UI są oddzielnymi fixture i nie stanowią odbioru usług.

## Co zostało sprawdzone

Rzeczywisty SDK prywatnego profilu na jednym koncie przeszedł ograniczoną próbę scope/CAS/cleanup. Fizyczny iPhone przeszedł rzeczywiste logowanie Apple, zimne restarty, krótką rotację i logout-all. Oddzielne próby Development potwierdziły metadane/query i transport plików. Szczegóły i granice znajdują się w bieżącej mapie odbioru.

Nadal wymagane są pełny zalogowany Runtime, serwerowy refresh/revoke, zwykłe A/B, publikacja i chroniony odczyt zdjęć, hosted retencja/alarm, pomiary urządzenia i przełączenie Release. Właściciel jest administratorem w przyjętym modelu Individual; jego SDK nie zastępuje zwykłych kont A/B. Nie deklarujemy gotowości TestFlight.

## Sprawdzanie lokalne

```sh
swift test --package-path EchoesCloudKit
python3 scripts/test_cloudkit_preflight.py
```

Polecenia uruchamiać z katalogu repozytorium. Testy z modelami dostawców nie wykonują prawdziwego Apple login/CloudKit i nie zaliczają izolacji kont. Sprzętowe testy wymagające fizycznego urządzenia zachowują jawny status pominięcia do czasu rzeczywistego odbioru. Kontrolę podpisu wykonywać narzędziem `scripts/cloudkit-preflight.py` na rzeczywistych entitlements i profilu; zgodność nie dowodzi ról/dostępu.

[TestFlight: warunki, przebieg i raport](../Docs/INSTRUKCJA_KONTROLOWANYCH_TESTOW_TESTFLIGHT.md). Podpisany trial Development nie jest wersją dystrybucyjną. Publikacja, konfiguracja Production i nowe uprawnienia wymagają osobnego przygotowanego zakresu.
