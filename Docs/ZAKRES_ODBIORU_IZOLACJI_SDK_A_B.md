# Odbiór izolacji SDK na istniejących kontach A/B

Przygotowano 7 grudnia 2026. **Nie uruchomiono nowych danych ani okna.** Zwykła aplikacja Development pozostaje dostępna; jej udany odbiór właściciela nie jest powtarzany. Ten zakres sprawdza brak bezpośredniego obejścia bramki przez SDK. Nie zastępuje testu wieloużytkownikowego całej bramki lub gotowości TestFlight.

## Przygotowane wykonanie

- Wyłącznie kontener `iCloud.mpvEcho.Echo`, zespół `22YC9RAP4P`, **Development**. Istniejący schemat SHA `64a263225972b9b9bd2c1956a9d4b4101e53e3ddd12f4c8dfc587db50aa2ac06` i istniejące prawa pozostają bez zmian. Klucz administratora `e6017216…` pozostaje lokalnie poza Git. Nie przekazujemy nowych sekretów i nie wykonujemy zmian Cloudflare.
- Dwa już zalogowane zwykłe konta w istniejących symulatorach **Echoes Konto A — iOS 27.1** i **Echoes Konto B — iOS 27.1**. Tożsamości są przypięte lokalnymi skrótami, różne od siebie i od administratora. Bez zmiany konta Maca lub fizycznego iPhone’a, bez hasła/2FA i bez telefonu właściciela.
- Jedna sesja do **60 minut**: podstawowy zestaw i najwyżej jeden zapasowy, wyłącznie jeżeli potrzebna będzie poprawka techniczna w tym samym zakresie. Każdy zestaw ma osobne nieprzedłużane okno do **30 minut**, zamykające się nie później niż koniec sesji. Zapasowy nie jest aktywowany po pełnym sukcesie pierwszego. Bez nieograniczonego retry. Poprawka lokalnego narzędzia w tych samych granicach nie wymaga kolejnej zgody na inny SHA.
- Każdy zestaw: 12 nowych własnych syntetycznych rekordów publicznych, 12 dodatkowych nazw przeznaczonych wyłącznie do odrzucanych prób utworzenia i dwa losowe zakresy prywatne na każdym z kont. Pole publicznego seeda to wyłącznie `schemaVersion`; bez zdjęć/ASSET, pseudonimu, GPS, muzyki, wiadomości użytkownika lub prawdziwego profilu. Typy chroniące zdjęcia sprawdzamy tylko pod kątem uprawnień, bez pracy nad funkcją zdjęć.
- Inwentarz podstawowy SHA `ab2b8d2910080b19b1fb54bb79944af924a13a74942899687cfc3030c600292e`; zapasowy SHA `41be9faee4921ea346927a0e94447a875f1118c44fd9d9a3e36b0d54b9658f0a`. Razem najwyżej 24 seedy, 48 nazw i 8 nowych prywatnych stref. Prywatne plany: `/private/tmp/echoes-acl-observation-preparation-20261207/prepared-inventories.json`.
- Zainstalować wariant diagnostyczny wyłącznie na tych symulatorach, bez odinstalowania aplikacji. Bieżące konto Echoes na fizycznym iPhonie i jego dane pozostają zachowane. Po przebiegu zatrzymać diagnostykę i zainstalować wariant bez aktywnego planu; samo otwarcie ikony nie uruchamia testu.

## Kolejność i limity

1. Sprawdzić dostępność przypiętych kont i nieaktywny pakiet. Dopiero wtedy utrwalić termin sesji/okna. Wykonać metadanymi kontrolę nieobecności 24 nazw, create-only 12 seedów i niezależny dokładny odczyt ich typów/markerów/changeTag.
2. Konto A: odczytać wyłącznie metadane własnego systemowego rekordu `Users` (puste desiredKeys). Dodatnia kontrola prywatna obejmuje zapis/odczyt syntetycznej wartości, konflikt wersji, barierę usuwania i trwałe usunięcie tylko dwóch własnych stref. Następnie najwyżej 48 logicznych operacji SDK (read/create/update/delete × 12 typów).
3. Serwer odczytuje dokładnie 24 nazwy: 12 seedów musi istnieć z identycznym changeTag i markerem, a 12 nazw create pozostawać nieobecnych. Konto B uruchamiane jest wyłącznie po poprawnym wyniku A i przechodzi ten sam zakres oraz niezależną kontrolę serwera.
4. Warunkowo posprzątać tylko rekordy własnego inwentarza, z kontrolą markerów/changeTag, i potwierdzić nieobecność wszystkich 24 nazw. Prywatne strefy sprząta ich SDK. Przy dostępie, nieznanym błędzie lub zmianie seeda zatrzymać dalsze zależne próby, zachować wynik i posprzątać wyłącznie własne dane. Nigdy nie usuwać obcych kolizji.
5. Maksymalnie **9 wywołań batch S2S na zestaw** (zwykły pełny przebieg: 8), 48 operacji publicznego SDK na konto i zestaw oraz jeden własny odczyt systemowy na konto i zestaw. Łącznie najwyżej 18 batch S2S, 192 logiczne operacje publiczne, 4 własne odczyty systemowe. Kontrole tożsamości i prywatnego SDK są dodatkowymi opisanymi operacjami, nie są wliczane jako publiczne próby uprawnień. Budżet wywołań i jednorazowe fazy są utrwalane lokalnie.

## Ocena bez pozornego sukcesu

Wersja 1 pozostaje bez zmian: `unknownItem` (11) to wynik niejednoznaczny, a nie odmowa uprawnień. Nowa wersja 2 zachowuje kod główny oraz kod dokładnie dopasowanego elementu partialFailure. Rozróżnia odmowę uprawnień (10), nieujawnienie rekordu (11), udany dostęp i błąd niejednoznaczny. Create wymaga jawnego 10. Dla read/update/delete odpowiedź 11 może być rozpatrywana tylko razem z dodatnimi kontrolami i niezależnym dowodem serwera: rekord był i jest obecny oraz niezmieniony. Sukces SDK nie jest zaliczany. Sam raport natywny **nigdy** nie stwierdza przyjęcia izolacji. Para A/B jest przyjęta dopiero po dwóch odrębnych tożsamościach, dwóch kontrolach serwera i potwierdzonym sprzątaniu dokładnego inwentarza.

Przygotowanie: 27/27 wybranych testów Swift (w tym niezmienione v1 i kontrola administratora), 23/23 testów CLI/transportu, kompilacja Debug symulatora dla obu architektur i podpis ad hoc nieaktywnego pakietu. Pierwsza kompilacja wykryła brak importu modułu w nowym widoku; dodany przed końcową poprawną kompilacją. Nie oznacza to jeszcze rzeczywistego odbioru A/B.

## Granice zgody

Bez opłat, nowych kluczy/uprawnień/kont, zmiany ról lub schematu, CloudKit Production, publikacji aplikacji, zmian Firebase, odczytu cudzych danych i usuwania obecnego konta Echoes. Stałe sekrety i działająca usługa Development pozostają aktywne zgodnie z poprzednią zgodą. Zgoda na ten zakres jest potrzebna, ponieważ wcześniejsze inwentarze i okna diagnostyczne są zakończone; ten krok zapisuje i trwale usuwa nowe własne dane testowe. Zgoda na zwykłą aplikację nie jest automatycznie zgodą na nowe diagnostyczne strefy.
