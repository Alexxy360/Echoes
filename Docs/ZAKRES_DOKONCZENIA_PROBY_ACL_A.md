# Dokończenie jednej próby SDK konta A po poprawieniu pakietu

6 grudnia 2026. **Próba wykonana i zamknięta; ACL niezaliczone.** [Wynik SDK i potwierdzone sprzątanie](evidence/ordinary-account-acl-a-sdk-result-20261206.json). Poniżej zachowano zatwierdzony zakres historyczny.

Poprzednia próba utworzyła i odczytała 12 własnych syntetycznych rekordów, ale SDK nie wystartowało z powodu lokalnego błędu uruchomienia pakietu. Wszystkie rekordy usunięto i potwierdzono nieobecność 24 nazw; zużyto łącznie 6 wywołań batch. Prywatne strefy i 48 operacji SDK nie zostały wykonane. [Wynik](evidence/ordinary-account-acl-development-attempt-20261206.json).

Poprawiony nieaktywny pakiet uruchomił się w tym samym symulatorze A. Xcode umieszcza uprawnienia symulatora w sekcji Mach-O; zweryfikowano w niej `22YC9RAP4P.mpvEcho.Echo`, kontener iCloud.mpvEcho.Echo i środowisko Development, przy standardowym pustym podpisie systemowym. Nie ma aktywnego planu SDK. [Dowód pakowania i startu](evidence/ordinary-account-acl-simulator-packaging-verification.json).

## Konkretny zakres

- Wyłącznie Development/public kontenera `iCloud.mpvEcho.Echo`, zespół `22YC9RAP4P`, istniejący lokalny klucz administratora `e6017216…`. Schemat `64a26322…` jest już zaimportowany i porównany ze świeżym eksportem. Bez ponownego importu, nowych ról lub kluczy; klucz nie trafia do Cloudflare.
- Nowy przygotowany inwentarz SHA-256 `29614e23f3ac07617b1bc78214445434cb7c5eba3895b90d8edd38a28f3fa4bd`: te same 12 typów, 24 nowe losowe nazwy publiczne i dwie nowe losowe strefy prywatne. Nie używa nazw poprzedniej próby ani danych aplikacji.
- Jeden przebieg SDK w już zalogowanym `Echoes Konto A — iOS 27.1`, w świeżym nieprzedłużanym oknie do 30 minut po kontroli konta i pakietu. Instalacja poprawionego Debug tylko w tym symulatorze, bez odinstalowania i zmiany konta. Potrzebne będzie jedno naciśnięcie „Sprawdź izolację konta”.
- Najpierw serwer tworzy i odczytuje 12 własnych rekordów ze znacznikiem schemaVersion. Potem dodatnia kontrola prywatna: syntetyczna nazwa, konflikt wersji, bariera usuwania oraz trwałe usunięcie tylko dwóch nowych stref. Następnie do 48 logicznych prób odmowy read/create/update/delete tylko w tym inwentarzu. Pierwszy dopuszczony lub niejednoznaczny wynik zatrzymuje SDK.
- Dodatkowo maksymalnie 9 wywołań batch S2S na tę próbę, zwykle 6; nie korzystamy z pozostałego limitu starej próby. Kontrola serwerowa i warunkowe sprzątanie tylko własnych znaczników/wersji, z potwierdzeniem nieobecności. Bez forceDelete/query i automatycznego ponowienia SDK lub seed. Wcześniejsze 6 wywołań pozostaje osobnym wynikiem.
- Sterownik zapisuje dokładny etap i wynik każdego lokalnego polecenia. Po odczycie raportu zatrzymuje aplikację przed finish. Przy braku raportu oczekuje najwyżej około 22 minut od instalacji, a potem zatrzymuje aplikację i sprząta w pierwotnym oknie. Niepotwierdzonego cleanup nie uznaje za zaliczony. Po próbie instalujemy nieaktywny wariant bez planu, aby uniemożliwić omyłkowe użycie posprzątanego inwentarza.

Bez Cloudflare, fizycznego iPhone'a, GPS, Muzyki, zdjęć/ASSET, danych innych osób, opłat, Production i zmian Firebase. Zgoda dotyczy dodatkowych wywołań i świeżych własnych danych; poprzednie 48 operacji SDK nie jest zaliczone ani ponawiane jako wykonany test. Pełne konto B i A/B przez bramkę pozostają odrębnymi wymaganiami.
