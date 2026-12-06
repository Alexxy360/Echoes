# Jedna próba A po poprawce informacji o błędach

6 grudnia 2026. **Przygotowane offline; brak zgody, aktywnego okna i zapisów CloudKit tego inwentarza.**

Poprzednia próba jest zakończona: [autentyczny negatywny raport i cleanup](evidence/ordinary-account-acl-a-sdk-result-20261206.json). Prywatny zapis/odczyt działał, ale kontrola konfliktu nie została potwierdzona; publiczne48operacji nie ruszyły. Nowa poprawka zachowuje wszystkie błędy atomic modify i jest [sprawdzona lokalnie](evidence/private-zone-error-preservation-local-verification.json). Nie przyjmujemy jej za potwierdzenie rzeczywistej przyczyny lub izolacji.

## Zakres do zatwierdzenia

- Ten sam kontener iCloud.mpvEcho.Echo / zespół22YC9RAP4P, wyłącznie CloudKit Development. Istniejący lokalny klucz administratora e6017216… zachowuje obecne prawa do publicznej bazy; nie przenosimy go do Cloudflare. Bez importu schematu, przypisywania ról lub nowych kluczy.
- Jeden nowy inwentarz SHA-256 `7100502cff5468f65d363abf8b977745318754c3ec05fa2007b134c7b97157ea`:12własnych syntetycznych rekordów publicznych,24nowe losowe nazwy i2nowe prywatne strefy. Nie używa danych aplikacji ani poprzednich inwentarzy.
- Instalacja poprawionego Debug tylko w już zalogowanym symulatorze A, bez odinstalowania i zmiany konta. Pakiet bez planu uruchomiono; autorun bez planu nie zmienił claim/report. Efektywne uprawnienia Mach-O mają Development, właściwy zespół/kontener. Po zgodzie świeża kontrola dostępności konta i odrębności od administratora.
- Jedno nowe nieprzedłużane okno do30minut. Jeden automatyczny start istniejącego wykonawcy po kontroli braku claim/report i wgraniu dokładnego planu; nie trzeba klikać w Device Hub. Najpierw prywatny profil, konflikt wersji, dwa zakresy i bariera usuwania; trwałe sprzątanie tylko tych2stref. Następnie do48logicznych prób read/create/update/delete znanych rekordów publicznych. Pierwszy dopuszczony lub niejednoznaczny wynik zatrzymuje SDK.
- Maksymalnie9dodatkowychbatchS2S, zwykle6:seed/odczyt, kontrola i warunkowe sprzątanie wyłącznie własnych znaczników/wersji, potwierdzenie nieobecności24nazw. Bez automatycznego ponowienia seed/SDK, forceDelete lub query. Poprzednie limity są zamknięte i niewykorzystywane.
- Po każdej instalacji sterownik odczytuje aktualny kontener danych. Maksymalnie około22minut na raport, potem zatrzymanie i cleanup w pierwotnym oknie. Na końcu instalacja pakietu bez planu oraz kontrola jego braku w faktycznie zainstalowanej aplikacji. Błąd zatrzymuje tę próbę; nie tworzy nowego inwentarza lub okna.

Bez Cloudflare, fizycznego telefonu, GPS, Muzyki, zdjęć/ASSET, danych innych osób, opłat, Production lub zmian Firebase. Pełne konto B i test bramkowy A/B nie są zaliczane przez tę próbę. Nowa zgoda jest potrzebna wyłącznie na ten świeży zapis/usunięcie własnych danych po zakończeniu poprzedniego okna.


## Wynik — 7 grudnia 2026

[Jedna zatwierdzona próba wykonana i zamknięta](evidence/ordinary-account-acl-a-error-fix-result-20261207.json). Prywatna kontrola przeszła w całości, w tym rzeczywisty konflikt, dwa zakresy i bariera usuwania. Pierwszy publiczny read zwrócił unknownItem11, więc wykonawca zatrzymał się po1/48operacji jako inconclusive. Nie zmieniono kryterium odmowy. Dwie prywatne strefy i24publiczne nazwy posprzątane;6batchS2Słącznie, pakiet bez aktywnego planu. Zakres jest zużyty; nie służy do kolejnego przebiegu.
