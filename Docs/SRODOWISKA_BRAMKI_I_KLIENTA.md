# Środowiska bramki i klienta

6 grudnia 2026, etap R-09-backend-environments, baza `2e6e80b`. Zmiana przygotowuje wspólny kod do przyszłego wydania. Nie uruchamia Production, nie tworzy usług ani nie przekazuje kluczy. Zwykły start aplikacji nadal używa Firebase. [Wyniki lokalne](evidence/backend-environment-local-verification.json).

## Wybór celu

Docelową bazę wybiera zaufana konfiguracja wdrożenia serwera, a w aplikacji konfiguracja paczki. Nagłówek HTTP służy wyłącznie do odrzucenia rozbieżności. Nie wybiera kontenera, bazy, obiektu SQLite ani środowiska CloudKit i nie zastępuje uwierzytelnienia.

| Właściwość | Kontrolowana próba Development | Przygotowany kod przyszłej aplikacji |
| --- | --- | --- |
| GATEWAY_MODE | brak albo development | wymagane application |
| GATEWAY_ENVIRONMENT i CLOUDKIT_ENVIRONMENT | oba development | oba production |
| Kontener | iCloud.mpvEcho.Echo | iCloud.mpvEcho.Echo |
| GATEWAY_EXPIRES_AT | jawny, poprawny termin; aktywny najwyżej 7 dni od odczytu konfiguracji | brak lub pusty; nie dziedziczy okna próby |
| GATEWAY_TRIAL_ID | brak/pusty albo kanoniczny UUID | brak/pusty |
| GATEWAY_DEPLOYMENT_ID | brak/pusty | wymagany kanoniczny UUID |
| SQLite i checkpoint | zachowane dotychczasowe nazwy domyślne lub nazwy konkretnej próby | osobne nazwy z production i UUID wdrożenia |
| Warunek aktywacji | dotychczasowe flagi i ich zależności | jawne włączenie; także publiczne rekordy i usuwanie konta z checkpointem |

Ta sama wartość UUID w dwóch trybach nie wskazuje tego samego obiektu ani checkpointu. Wrapper `lifecycle-worker.mjs` nadal jest wyłącznie narzędziem odizolowanych prób Development. Nie można przekształcić go w Production przez podmianę jednej wartości.

`CloudKitPublicSigner` podpisuje dokładny adres `/database/1/<container>/<environment>/public/…`, z zamkniętym zestawem operacji i limitem JSON. Klienci rekordów i plików nadal wymagają właściwego kontenera. Stare wejście diagnostyczne `CloudKitDevelopmentSigner` nadal odrzuca Production. Nie dodano podpisywania na żądanie klienta, generycznego proxy ani dostępu serwerowego do prywatnej bazy iCloud. [Apple: CloudKit Web Services](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/SettingUpWebServices.html).

## Trwałe powiązanie stanu

Tabela `gateway_deployment_v1` zapamiętuje wersję powiązania, kontener, środowisko, tryb, nazwę obiektu i checkpointu. Sprawdzenie i pierwszy zapis są jedną transakcją. Kolejne uruchomienia wymagają identycznego powiązania. Inny cel lub usunięty/uszkodzony wiersz nie jest automatycznie naprawiany.

Production może zainicjalizować wyłącznie pustą instancję. Nie przejmuje istniejącej bazy bez powiązania. Historyczne instancje były wyłącznie Development; ten tryb może dopisać powiązanie, zachowując istniejące dane i bariery. Rzeczywisty Worker dodatkowo sprawdza tożsamość nazwanego obiektu przed SQL i alarmem. Przeniesienie starego snapshotu do nowego obiektu wymaga zgodności również trwałego powiązania; dotychczasowy protokół zdalnego checkpointu i brak automatycznego bootstrapu pozostają wymagane.

Lokalne sprzątanie może działać po wygaśnięciu próby i usunięciu sekretów. Może także dopisać powiązanie dawnej instancji Development. Nie inicjalizuje w ten sposób Production ani nie wykonuje żądań dostawców. Bieżący runtime zapamiętuje także zaakceptowany termin próby: podmiana terminu nie przedłuża już utworzonego runtime.

## Kontrakt żądań aplikacji

Każdy z dziewięciu konstruktorów HTTP klienta dodaje `X-Echoes-Environment` o dokładnej wartości `development` albo `production`. Obejmuje to logowanie, sesje, usuwanie konta, społeczność, zdjęcia, podgląd właściciela, zgłoszenia i narzędzia moderacji. Trzy transporty ze ścisłym sprawdzaniem nagłówków dopuszczają wyłącznie wartość zgodną z własną konfiguracją, przed utworzeniem zadania URLSession.

Publiczna bramka odrzuca brak, obcą lub połączoną wartość kodem 409/ENVIRONMENT_MISMATCH przed dispatch do Durable Object. Nagłówek jest zachowany także na specjalizowanych ścieżkach i niezależnie sprawdzany na wewnętrznej granicy obiektu. Płytki GET `/health` pozostaje kontrolą żywotności, nie dowodem uprawnień lub gotowości bazy.

Nagłówek można podrobić. Ochrona dostępu nadal wynika z sesji i osobnego trwałego stanu; nagłówek pomaga wykryć błędne zestawienie buildu i usługi. Kontrola efektywnych uprawnień podpisanego klienta, roli i klucza serwera oraz rzeczywiste testy zwykłych kont pozostają konieczne.

## Zgodność i następny krok

Następna próba Development wymaga zgodnej wersji aplikacji i serwera. Stary klient bez nowego nagłówka otrzyma odmowę; nie ma wyjątku dopuszczającego brak nagłówka. Nie zmieniono formatu tokenów, treści żądań, protokołu usuwania ani checkpointu. Nie zaktualizowano działających usług lub istniejącej instalacji telefonu w tym etapie.

Lokalne testy używają kluczy syntetycznych, pamięciowego URLProtocol i lokalnego workerd z zablokowanym ruchem do dostawców. Test kompozycji Production poprawnie odmawia wydania challenge, gdy rzeczywisty zdalny checkpoint jest niedostępny. Nie stanowi to testu CloudKit Production ani zaliczenia rzeczywistego A/B, retencji, mapy/czatu lub TestFlight. Te bramki nadal obowiązują przed końcowym przełączeniem klienta i odłączeniem Firebase.
