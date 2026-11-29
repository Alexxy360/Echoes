# Cykl konta Development — trwa rzeczywista próba doby

Stan 28 listopada 2026, Europe/Warsaw: **prawdziwe logowanie na iPhonie zaliczone; odnowienie po 24 h i usunięcie konta jeszcze niewykonane**. [Dowody bez sekretów i identyfikatora konta](evidence/runtime-lifecycle-development-executed.json). [Poprzednie przygotowanie i odmowy kontroli](WYNIK_PRZYGOTOWANIA_CYKLU_KONTA.md) pozostają historią.

Po jednoznacznej odpowiedzi właściciela „Potwierdzam transfer 5 sekretów do echoes-lifecycle-development” wykonano ten sam bezpośredni krok aktywacji, z dodatkową kontrolą dokładnej zgody i payloadu. Cloudflare otrzymał wyłącznie pięć wskazanych sekretów: APPLE_SIGNIN_PRIVATE_KEY, CLOUDKIT_PRIVATE_KEY, REFRESH_KEYS_JSON, RENEWAL_KEYS_JSON i REQUEST_BUDGET_KEY. To pierwszy transfer klucza CloudKit w tym workflow; wcześniejsze odrzucone procesy niczego nie przekazały. Nie omijano odmowy innym kanałem.

Usługa `echoes-lifecycle-development` używa rzeczywistego pakietu Runtime z `14129b1`, SHA index `03ccd172…`, oraz swojego namespace `bd06dae982424319823d1a2cad3f56b2`. Włączono tylko GATEWAY, PUBLIC_RECORDS i ACCOUNT_DELETION. Mapa, czat, moderacja, zdjęcia, preview i logi pozostają wyłączone. Workers Free; pozostałych usług nie zmieniono. Etykieta Cloudflare „Production” nie oznacza CloudKit Production — dostawca danych jest przypięty do Development.

Pierwszy rzeczywisty challenge zwrócił 503/PUBLIC_REGISTRY_UNVERIFIED i nie wystawił wyzwania. Odczyt Data Studio w dokładnym nowym namespace i nazwanym obiekcie potwierdził: 0 kont, 0 treści, brak confirmed i pending. Z tych metadanych przygotowano jeden create-only checkpoint próby. Lokalny istniejący klient wykonał dokładnie 3 żądania CloudKit Development: NOT_FOUND, create, exact lookup; potwierdzono wartości i change tag. Checkpoint nadal istnieje i wymaga końcowego warunkowego sprzątania. Studio wybrano przez stałą nazwę obiektu; nie uzyskano osobnego numerycznego ID instancji i nie wymyślamy go w dowodach.

Debug podpisano istniejącym certyfikatem/profilem jednego iPhone’a 15 Pro. Instalacja i uruchomienie powiodły się bez odinstalowania i kasowania danych. Początkowy ekran tylko logowania ukrywa pozostałe funkcje; używa tego samego pełnego GatewayDevelopmentRuntime, bez atrap serwerowego usuwania. Właściciel sam potwierdził Apple/FaceID i podał „zalogowano”. Stały marker UUID z natywnej aplikacji zgadza się z dokładnym nowym kontem w SQLite. Odczytano tylko metadane tego konta: generation=0, Apple revision=1, reauth_required=0, brak lease, proof_sequence=0, 0 treści; łącznie w namespace jest jedno konto. Identyfikator i szczegółowe wyniki pozostają prywatnie poza Git. Nie odczytywano profilu iCloud, tokenów ani ciphertext.

Apple verified_at odpowiada **28 listopada 20:00:46,203** czasu polskiego. Próbę odnowienia bez interaktywnego logowania wolno rozpocząć po **29 listopada 20:00:46,203**; roboczy termin to **20:01**. Proces Echoes zatrzymano i potwierdzono jego nieobecność o 20:02:54,899. Nie wylogowywano konta, nie zmieniano zegara, verified_at, SQL ani interwału. Telefon może być normalnie używany; do wznowienia próby nie otwierać Echoes i nie cofać zgody Apple.

Pierwotny start okna pozostaje 28 listopada 19:29:40. Ostateczna konkretna zgoda podała koniec z dokładnością do minuty, dlatego **skrócono** dopuszczalny deadline o 40 s: **30 listopada 01:29:00** czasu polskiego / 00:29:00 UTC. To samo ustawiono w backendzie i podpisanym plist. Nie resetowano ani nie wydłużano okna. Upływ deadline blokuje operacje; sam nie usuwa aktywnych bindingów.

Jedyny tymczasowy token wdrożenia unieważniono w panelu po uploadzie. Sprawdzenie API dało 401; jego lokalną wartość usunięto, bez tworzenia zamiennika. Dalszy odczyt metadanych i końcowe wyłączenie zostaną wykonane przez zatwierdzony panel, nie przez ten wycofany token.

## Następne działania w tym samym oknie

1. Po 29 listopada 20:01 uruchomić tę samą aplikację z zachowaną sesją, bez kolejnego logowania Apple. Potwierdzić gotowość klienta, to samo konto oraz wzrost verified_at/revision/proof_sequence; nie uznawać samych SELECT za odbiór.
2. Odsłonić istniejący ekran usuwania przez zmianę wyłącznie flag UI w podpisanym Debug (`EchoesGatewayAuthenticationTrial=false`, `EchoesGatewayLifecycleTrial=true`), zachowując konto/origin/deadline i pełny Runtime. Właściciel potwierdza usunięcie nowego konta i dowód Apple. Wymagać rzeczywistego zakończenia private cleanup/public erasure/serwerowego revoke; manual-required nie jest sukcesem.
3. Zatrzymać klienta, odłączyć trasę i pięć aktywnych sekretów, sprawdzić stan. Po potwierdzeniu pustego registry i braku pending IO usunąć warunkowo tylko checkpoint tej próby i sprawdzić NOT_FOUND. Nie resetować namespace ani usuwać cudzych/starych danych.

Klucz CloudKit daje dostawcy prawa właściciela całej publicznej bazy Development, także poza 3 km; prywatna baza iCloud nie jest udostępniona. SIWA nie ma podziału Development/Production. Kopie historyczne dostawcy mogą pozostać po odłączeniu bindingów. Ta próba ma puste registry treści, więc nie potwierdzi usuwania zdjęć i wiadomości. Wciąż wymagane zwykłe A/B i pozostałe bramki migracji; brak gotowości TestFlight. Nie zmieniono kodu produktu ani nie ponawiano niezmienionych testów lokalnych. Bez Production, zmian Firebase, GPS/Muzyki/zdjęć i opłat.

## Przygotowanie ekranu końcowego — 29 listopada

Dodano wyłącznie w Debug flagę `EchoesGatewayLifecycleTrial`: pokazuje logowanie i usunięcie konta, ukrywa mapę/czat/zgłoszenia/moderację i odmawia ich destynacji. Auth-only zachowuje pierwszeństwo i nadal ukrywa usuwanie. Pełny tryb Development bez tej flagi zachowuje funkcje; Runtime i backend niezmienione. Nieaktywny template ma lifecycle=true i provider enabled=false.

Debug Simulator, unsigned Debug urządzenia i unsigned Release skompilowane; Release bez kluczy Gateway. Zimny start bez env w iPhone17Pro/iOS26.1 pokazał obejrzany ekran „Logowanie nieaktywne”, proces zatrzymany. Nie jest to odbiór zalogowanego ekranu ani usuwania. Przegląd źródeł GPS/Muzyki potwierdził jawne włączenie; nie wykonywano packet/sensor capture. Nowa wersja nie została wgrana ani uruchomiona na fizycznym telefonie. Najpierw wznowić **dotychczasową** wersję po rzeczywistych24h; dopiero po potwierdzeniu odnowienia przygotowany wariant może odsłonić usuwanie, z tym samym kontem/origin/deadline. [Dowód](evidence/lifecycle-debug-navigation-preparation.json).


## Podpisany wariant usuwania gotowy lokalnie — 29 listopada

Aktualny Debug urządzenia z ograniczoną nawigacją lifecycle skompilowano (17,2 s) i jego osobną kopię podpisano dotychczasowym certyfikatem/profilem jednego iPhone’a. `codesign --verify --deep --strict` przeszedł; odczytane entitlements są dokładnie zgodne z zatwierdzonym plikiem, CloudKit pozostaje Development. Nie tworzono nowego profilu i nie nadpisano dawnej podpisanej kopii aplikacji.

Przygotowana kopia ma `AuthenticationTrial=false`, `LifecycleTrial=true`, ten sam origin i nieprzesunięty deadline `2026-11-30T00:29:00Z`. Jej ekran udostępnia sesję i usuwanie konta, zachowując ukrycie mapy/czatu/moderacji. Usunięto zbędny lokalny wyjątek HTTP. Podpisany pakiet i prywatny receipt pozostają poza Git; [dowód bez profilu/UDID](evidence/lifecycle-deletion-signed-preparation.json).

**Nie zainstalowano ani nie uruchomiono tego wariantu na telefonie.** Najpierw po 20:01 trzeba wznowić starą, obecnie zainstalowaną aplikację i odebrać rzeczywiste odnowienie: gotowość klienta, to samo konto i wzrost metadanych Apple/proof. Dopiero po tym wolno zastąpić wersję deweloperską przygotowaną kopią i odsłonić usuwanie. Sam poprawny podpis nie zalicza odnowienia, usuwania, zgód ani przechwytywania ruchu/czujników.
