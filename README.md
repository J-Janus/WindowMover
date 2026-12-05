# Okna macOS

## Aplikacja WindowMover

WindowMover to natywna aplikacja z listą okien, wyborem monitora i ustawianiem pozycji X/Y. Budowanie nie wymaga projektu Xcode ani bibliotek zewnętrznych:

Interfejs ma wygląd terminala: ciemne grafitowe tło, czcionkę monospace, zielone akcenty i wyróżnienie wybranego wiersza. Motyw jest stały, niezależnie od jasnego lub ciemnego wyglądu systemu; ostrzeżenia są bursztynowe, a błędy czerwone.

Pod tabelą okien znajduje się druga tabela **Aplikacje do uruchomienia** z aplikacjami i zapisanymi skryptami. Kliknij **Dodaj aplikację…**, aby wybrać jeden lub kilka plików `.app`, albo **Dodaj skrypt…**, aby wpisać nazwę i polecenie lub wielowierszowy skrypt. Zaznacz wpis i kliknij **Otwórz** lub naciśnij Enter. Lista jest zapamiętywana między uruchomieniami; istniejące wpisy aplikacji są zachowywane przy przejściu na nowy format. **Usuń z listy** usuwa tylko wpis, bez kasowania plików z dysku. Uruchamianie aplikacji i zwykłych poleceń nie wymaga uprawnienia Dostępność.

Przykładowy skrypt o nazwie „VS Code — projekt” otwierający wybrany folder (zastąp ścieżkę własną):

```sh
open -a "Visual Studio Code" "/x/y/z"
```

Możesz wpisać bezpośrednio `code "/Users/jakubjanus/Desktop/addon_wow"`. Nie otaczaj całego polecenia cudzysłowami ani nie poprzedzaj go `bash`; cudzysłowami obejmuj pojedyncze ścieżki. Polecenie `bash "/ścieżka/skrypt.sh"` służy wyłącznie do uruchomienia pliku skryptu. Polecenia wykonują się przez `/bin/zsh -c`, z katalogiem domowym jako katalogiem roboczym. PATH aplikacji jest uzupełniany o `/usr/local/bin`, `/opt/homebrew/bin` i standardowe katalogi systemowe, z zachowaniem pierwszeństwa odziedziczonego PATH. Skrypty działają bez otwierania Terminala i bez blokowania interfejsu. Można używać wielu wierszy. Dopóki dany skrypt działa, jego ponowne uruchomienie jest blokowane; pozostałe wpisy pozostają dostępne. Kod zakończenia i końcówka diagnostyki błędu pojawiają się w komunikacie aplikacji.

Trzecia tabela **Konfiguracje** znajduje się obok tabeli 2. **Dodaj konfigurację…** otwiera edytor z nazwą i pozycjami. Każda pozycja wybiera aplikację lub skrypt z tabeli 2, monitor według aktualnej pozycji na liście oraz tryb **Normalne (70%)** lub **Maksymalizowane**. Normalne okno jest centrowane i zajmuje 70% szerokości oraz wysokości obszaru roboczego; maksymalizowane wypełnia obszar bez Docka i paska menu. Dla skryptu wskaż aplikację docelową przyciskiem „Aplikacja okna…”. Gdy aplikacja ma kilka okien, uzupełnij „Tytuł zawiera” (np. `addon_wow` dla folderu VS Code). Zwykły przycisk „Dodaj pozycję” dodaje pusty wiersz. Dopiero w jego polu „Wybierz aplikację / skrypt…” wybierasz jeden z aktualnych wpisów z „Aplikacje do uruchomienia”. Każdy nowy wiersz wymaga wybrania wpisu przed zapisaniem konfiguracji. W istniejącym wierszu można też zmienić wpis. Wpisy o tych samych nazwach pozostają oddzielnymi pozycjami. Zapisane konfiguracje można edytować i usuwać również wtedy, gdy ich okna są otwarte. Zmiana monitora lub trybu okna zachowuje jego przypisanie; zmiana aplikacji, polecenia lub dopasowania tytułu odłącza poprzednie przypisanie. Usunięcie pozycji lub definicji konfiguracji pozostawia jej okna otwarte. Edycja i usuwanie są blokowane tylko podczas uruchamiania lub zamykania konfiguracji.

Przykład konfiguracji „Praca”: Spotify → Monitor 2 → Maksymalizowane; skrypt `code "/Users/jakubjanus/Desktop/addon_wow"` → aplikacja docelowa Visual Studio Code → Monitor 1 → Normalne (70%) → tytuł zawiera `addon_wow`.

**Uruchom** lub Enter w tabeli 3 otwiera pozycje i ustawia ich okna. Uprawnienie Dostępność jest wymagane. Przed uruchomieniem sprawdzane są wszystkie monitory i aplikacje; przy odłączeniu monitora w trakcie układania operacja zgłasza błąd. Aplikacja czeka do 10 sekund na jednoznaczne okno; przy kilku pasujących nie wybiera przypadkowego. Ponowne uruchomienie konfiguracji wykorzystuje jej nadal dostępne, wcześniej przypisane okna. Okna przypisane innej aktywnej konfiguracji są wykluczane z dopasowania. Definicje zawierają kopię poleceń, więc usunięcie wpisu z tabeli 2 nie usuwa konfiguracji.

**Zamknij konfigurację** prosi o potwierdzenie (domyślnie Tak) i zamyka tylko konkretne przypisane okna, bez kończenia całych aplikacji. Jeśli aplikacja pyta o zapis zmian, odpowiedz w jej oknie. Niepotwierdzone zamknięcia pozostają przypisane do późniejszego sprawdzenia. Po częściowo nieudanym uruchomieniu można zamknąć okna przypisane przed błędem. Definicje konfiguracji są zapamiętywane między uruchomieniami WindowMover, natomiast przypisania otwartych okien obowiązują tylko w bieżącym uruchomieniu; po restarcie nie są odtwarzane na podstawie potencjalnie nieaktualnych ID.

**Cmd+1…Cmd+9** przenosi zaznaczone okno na monitor według jego aktualnej pozycji w rozwijanej liście (pierwszy, drugi itd.), a nie według ID. Przykład: przy monitorach o ID 1 i 3 skrót Cmd+2 wybiera monitor o ID 3. Lista i przypisania skrótów są aktualizowane po zmianie ekranów oraz bezpośrednio przed użyciem skrótu; odpowiadające skróty widać przy nazwach monitorów. Skrót dla nieistniejącej pozycji wyświetla komunikat i nie przenosi okna. **Shift+R** odświeża listę okien. **1** przenosi fokus do tabeli okien, **2** do tabeli aplikacji do uruchomienia, a **3** do tabeli konfiguracji, bez Shifta. We wszystkich tabelach cyfry 1–5 nie uruchamiają wyszukiwania wierszy: 1–3 wybierają tabelę, a 4–5 są ignorowane. Podczas edycji pól tekstowych (np. X/Y) cyfry służą do wpisywania wartości. Pozostałe skróty działają w głównym oknie aplikacji, także z innych kontrolek. Gdy fokus jest w tabeli, **Spacja** przełącza kolejno między tabelami 1 → 2 → 3 → 1; strzałki wybierają wiersz. **Enter** w tabeli aplikacji uruchamia zaznaczoną aplikację, a w tabeli okien aktywuje aplikację właściciela i wysuwa wybrane okno. Jeśli okno jest zminimalizowane, najpierw je przywraca. Aktywowanie okna wymaga Dostępności; przełączanie pulpitu Spaces zależy od zachowania macOS i aplikacji docelowej. **Shift+Enter** w tabeli okien otwiera dodatkowe okno akcji dla zaznaczonego okna: **Fokus**, **Minimalizuj**, **Przywróć**, **Normalizuj**, **Maksymalizuj**. **Fokus** działa jak Enter w tabeli okien: zamyka panel akcji i aktywuje przypisane okno, w razie potrzeby przywracając je z Docka. Strzałki ↑/↓ wybierają dostępną akcję, Enter ją wykonuje, a Esc zamyka okno akcji i przywraca fokus tabeli okien wraz z zaznaczeniem tego samego okna oraz pozycją przewinięcia. Jeśli trwa operacja lub odświeżanie, powrót następuje po ich zakończeniu. Okno musi nadal być dostępne w bieżącym filtrze tabeli. Po pozostałych operacjach panel pozostaje otwarty, również po zamknięciu docelowego okna. Panel jest utrzymywany nad zwykłymi oknami aplikacji i po operacji odzyskuje fokus klawiatury, także po przywróceniu okna z Docka. Wyjątkiem jest **Fokus**, który zamyka panel przed aktywowaniem okna docelowego. Można wykonywać kolejne akcje lub używać Cmd+1…Cmd+9 do przenoszenia tego samego okna na monitor według aktualnej pozycji na liście. Wynik operacji jest widoczny bezpośrednio w oknie akcji. Podczas operacji i odświeżania kolejne polecenia są blokowane; Esc pozostaje dostępny. Można też kliknąć wybraną akcję. Nagłówek pokazuje aplikację, ID i tytuł docelowego okna; wybór operacji zachowuje to samo okno nawet w razie zmian listy. Niedostępne operacje są wyszarzone i pomijane przez strzałki. Tab zachowuje standardową nawigację między kontrolkami; w polach tekstowych spacja i Delete służą do edycji tekstu.

```sh
./build-app.sh
```

Otwórz `dist/WindowMover.app` z Findera. Opcjonalnie skopiuj aplikację do `/Applications` i uruchamiaj ją stamtąd. Po przebudowie zamknij poprzednią instancję przez **⌘Q** i otwórz nowy pakiet. Skrypt budowania zastępuje wyłącznie wygenerowany `dist/WindowMover.app`, po udanej kompilacji i weryfikacji podpisu.

1. W **Prywatność i ochrona → Dostępność** dodaj i włącz **WindowMover**. Pozycja **Edycja → Ustawienia Dostępności…** otwiera tę sekcję ustawień. Wróć do WindowMover, aby odświeżyć stan; jeśli system tego wymaga, uruchom aplikację ponownie.
2. Wybierz okno z listy. Domyślnie zaznaczony jest tylko filtr **Ukryj niedostępne**, a **Tylko na ekranie** jest wyłączony. Lista obejmuje więc również dostępne okna zminimalizowane i poza ekranem. Własne okna WindowMover są pomijane. „Odśwież” pobiera aktualny stan.
3. Aby zmienić monitor, wybierz ekran z listy **Monitor** i kliknij **Przenieś na monitor**. Nazwa i ID rozróżniają ekrany o takich samych nazwach. Okno jest centrowane w obszarze roboczym monitora, z pominięciem Docka i paska menu, bez zmiany rozmiaru. Jeśli jest większe od obszaru roboczego, lewy górny róg zostanie ustawiony przy jego krawędzi. Wybranie bieżącego monitora ponownie centruje okno.
4. Alternatywnie wpisz bezwzględne **X/Y** (wartości ułamkowe z kropką) i kliknij **Przesuń**. Pola są początkowo wypełnione obecną pozycją okna.
5. **Minimalizuj** chowa wybrane okno do Docka bez zmiany jego położenia i rozmiaru. Przy filtrze „Tylko na ekranie” okno zniknie z listy po odświeżeniu. Aby je przywrócić w WindowMover, wyłącz **Tylko na ekranie**, wybierz okno z kolumną „Zminimalizowane: tak” i kliknij **Przywróć**. Stan minimalizacji jest ponownie sprawdzany po operacji. Przywracanie nie zmienia pozycji, rozmiaru ani przypisania do monitora lub pulpitu Spaces; okno na innym pulpicie nie zostaje przeniesione na bieżący. Aplikacja ukryta przez ⌘H to inny stan, którego ten przycisk nie zmienia.
6. **Maksymalizuj** ustawia położenie i rozmiar okna na cały obszar roboczy **bieżącego monitora okna**, z pominięciem Docka i paska menu. Monitor jest ustalany z aktualnej pozycji okna, niezależnie od wyboru w polu „Monitor”. Przy oknie na kilku ekranach wybierany jest ekran z największą częścią okna. Przycisk nie włącza trybu pełnoekranowego. Poprzedni rozmiar i pozycja są zapamiętywane do użycia przez **Normalizuj**; ponowne kliknięcie **Maksymalizuj** nie nadpisuje pierwszego zapisu.

**Zamknij** jest dostępne wyłącznie jako przycisk w głównym oknie i przez **Delete** (także Forward Delete) w tabeli okien. Wymaga potwierdzenia „Czy na pewno zamknąć to okno?”: **Tak** jest domyślne (Enter), a **Nie** lub Esc anuluje. Polecenie dotyczy dokładnego ID i PID zaznaczonego okna. Przycisk nie wymusza zakończenia procesu ani nie odpowiada na pytania aplikacji o zapis zmian. Limit odpowiedzi wynosi 2 sekundy; przy błędzie -25204 aplikacja sprawdza wynik bez ponownego wysyłania polecenia. Panel Shift+Enter nie zawiera akcji Zamknij.

**Normalizuj** (obok **Minimalizuj**, **Przywróć** i **Maksymalizuj**) przywraca zapamiętany rozmiar i pozycję sprzed maksymalizacji wykonanej w WindowMover. Zapis jest przechowywany tylko podczas bieżącego uruchomienia WindowMover i usuwany po potwierdzonym przywróceniu. Jeśli nie ma zapisu, przycisk wywołuje systemową funkcję zoom wybranego okna, czyli przełączanie powiększenia/przywrócenia rozmiaru obsługiwane przez aplikację. Nie jest to przywracanie z Docka; zminimalizowane okno najpierw przywróć przyciskiem **Przywróć**. Okno pełnoekranowe wymaga wcześniejszego wyjścia z tego trybu. Jeśli monitor zapamiętanej pozycji został odłączony, przywracanie jest wstrzymywane do ponownego podłączenia. Ograniczenia rozmiaru są raportowane, a zapis pozostaje dostępny do ponowienia próby.

Kolumna **Zminimalizowane** pokazuje `tak` albo `nie` na podstawie atrybutu Accessibility `AXMinimized`. Aby zobaczyć także zminimalizowane okna, wyłącz **Tylko na ekranie**. Stan jest pobierany przy odświeżaniu listy oraz po operacjach na oknie. `niedostępne` oznacza brak uprawnienia Dostępność, brak obsługi atrybutu, niejednoznaczne dopasowanie lub błąd odczytu. Okno poza ekranem lub na innym pulpicie nie jest automatycznie uznawane za zminimalizowane. macOS może nie udostępnić przez Accessibility części okien z innych pulpitów.

W menu **Edycja** znajdują się filtry **Tylko na ekranie** oraz domyślnie włączony **Ukryj niedostępne**. Znacznik przy pozycji oznacza aktywny filtr. Ukrywa wyłącznie wiersze z `niedostępne` w kolumnie **Zminimalizowane**, zachowując zarówno `tak`, jak i `nie`. Działa łącznie z filtrem obecności na ekranie, który jest początkowo wyłączony. Jeśli brak uprawnień lub odczytów ukryje wszystkie wiersze, można odznaczyć filtr, aby ponownie je wyświetlić. Przełączanie filtra nie wykonuje operacji na oknach.

Lista okien, stan minimalizacji, monitory i uprawnienia są automatycznie odświeżane przy uruchomieniu, po powrocie do WindowMover oraz po każdej operacji na oknie (także nieudanej). Zmiana filtrów najpierw aktualizuje widok, a następnie pobiera świeże dane. Żądania przychodzące podczas operacji lub odświeżania są kolejkowane i łączone w jedno dodatkowe odświeżenie. Komunikat wyniku operacji pozostaje widoczny po automatycznym odświeżeniu. Nie ma stałego odpytywania w tle.

Po operacji na oknie odświeżenie jest opóźnione o **0,5 sekundy**, aby macOS zdążył zakończyć animację i zaktualizować listę okien. Oczekiwanie nie blokuje interfejsu, ale przyciski operacji pozostają wyłączone do zakończenia odświeżenia. Przy starcie, ręcznym odświeżeniu i zmianie filtrów dane są pobierane bez tej przerwy.

Chwilowe błędy komunikacji Accessibility `-25204` podczas odczytu stanu są ponawiane przed operacją, a po minimalizacji/przywróceniu stan jest sprawdzany przez około 1,5 sekundy. Samo polecenie zmiany stanu nie jest ponawiane. Jeśli po jego wysłaniu nie można potwierdzić wyniku, komunikat informuje o braku potwierdzenia, a lista nadal zostaje odświeżona. Pozostałe błędy, np. nieaktualny element Accessibility lub brak obsługi atrybutu, nie są ignorowane.

Operacje aplikacji wyszukują okno bezpośrednio w Accessibility na podstawie zapamiętanego PID oraz dokładnego ID. Przywracanie nie wymaga, aby Core Graphics nadal zwracał zminimalizowane okno. Przed zmianą stanu sprawdzany jest także PID znalezionego elementu Accessibility. Zamknięte lub niedostępne okno nadal powoduje błąd, bez wybierania innego okna aplikacji.

Minimalizacja i maksymalizacja wymagają Dostępności oraz obsługi odpowiednich atrybutów przez aplikację docelową. Okno pełnoekranowe wymaga wcześniejszego ręcznego wyjścia z tego trybu; przed maksymalizacją okno zminimalizowane należy przywrócić z Docka. Maksymalizacja okna poza wszystkimi monitorami jest odrzucana. Ograniczenia rozmiaru aplikacji mogą uniemożliwić pełne dopasowanie — wtedy komunikat pokazuje faktyczny rozmiar i pozycję. Przy błędzie w trakcie maksymalizacji pozycja lub rozmiar mogły już ulec zmianie; operacja nie wykonuje automatycznego cofania.

Podłączanie i odłączanie ekranów aktualizuje listę monitorów. Pozycja, rozmiar i właściciel okna są ponownie sprawdzane przed przeniesieniem; odłączony monitor lub zamknięte okno dają komunikat błędu. Okna zminimalizowane i pełnoekranowe nie są automatycznie przywracane. W trybie lustrzanym system może udostępniać jeden logiczny ekran zamiast osobnych celów dla fizycznych monitorów. Zmiana monitora nie wybiera konkretnego pulpitu Spaces.

Aplikacja działa we własnym procesie, bez uruchamiania Terminala lub `swift`. Zgoda Dostępności dotyczy WindowMover uruchamianego z Findera; skrypt CLI pozostaje niezależny i nadal wymaga uprawnień aplikacji, z której jest uruchamiany. Nagrywanie ekranu jest opcjonalne i służy dostępności tytułów okien; nie zastępuje Dostępności. Zgody nie są automatycznie przyznawane ani cofane.

Pakiet ma stały identyfikator `local.jakubjanus.windowmover` i lokalny podpis ad hoc. Po przebudowie macOS może wymagać usunięcia poprzedniego wpisu z Dostępności i dodania nowego pakietu. To aplikacja do użytku lokalnego, bez notaryzacji i App Sandbox. Budowana jest dla architektury bieżącego Maca: minimum macOS 10.15 na Intel lub 11.0 na Apple Silicon. Przesuwanie nadal korzysta z prywatnej funkcji `_AXUIElementGetWindow`, zależnej od wersji macOS.

Obszar roboczy ekranu pochodzi z [NSScreen.visibleFrame](https://developer.apple.com/documentation/appkit/nsscreen/visibleframe) i jest przeliczany na wspólny układ współrzędnych Quartz.

## Polecenie windowmover (CLI)

Zbuduj CLI (bez otwierania aplikacji graficznej):

```sh
bash /Users/jakubjanus/Desktop/terminator/build-cli.sh
```

Wklej do `~/.zshrc` (zastępując wcześniejszy alias `windowmover`, jeśli istnieje):

```zsh
unalias windowmover 2>/dev/null
windowmover() {
    /Users/jakubjanus/Desktop/terminator/dist/windowmover "$@"
}
```

Następnie:

```sh
source ~/.zshrc
windowmover list --json
windowmover minimize 13843
windowmover restore 13843
windowmover move 13843 --x 100 --y 200
```

ID odczytaj z bieżącej listy okien. `list` obsługuje `--onscreen` oraz `--json`.
`minimize` i `restore` zmieniają wyłącznie stan wskazanego okna, bez zmiany jego położenia i rozmiaru.
Wymagają Dostępności dla terminala, z którego uruchamiasz CLI, oraz obsługi przez aplikację docelową.
Nie przenoszą okna między pulpitami Spaces ani nie wychodzą z trybu pełnoekranowego.
Przywracanie wyszukuje dokładne ID przez Accessibility także wtedy, gdy okno zniknęło z listy Core Graphics.

Operacje `minimize` i `restore` obsługują `--json`, zwracając obiekt
`{"windowId":13843,"command":"restore","success":true}`.
Kod zakończenia: `0` — potwierdzony sukces, `1` — błąd lub brak potwierdzenia stanu, `2` — błędne argumenty.
Brak potwierdzenia nie oznacza, że operacja nie została wykonana.
Diagnostyka trafia na stderr. Po zmianie źródeł ponownie wykonaj `bash build-cli.sh`.
CLI zachowuje starsze wywołania `windowmover --json` i `windowmover --move ID --x X --y Y`.

## Skrypt terminalowy

Polecenie `windowmover` można udostępnić w istniejącym katalogu PATH przez dowiązanie do skryptu:

```sh
chmod +x windows.swift
ln -s /Users/jakubjanus/Desktop/terminator/windows.swift /opt/homebrew/bin/windowmover
windowmover --help
windowmover --json
windowmover --move 13843 --x 100 --y 200
```

Dowiązanie korzysta z aktualnego źródła i wymaga zachowania projektu w tej lokalizacji. Polecenie udostępnia obecne opcje skryptu (`--json`, `--onscreen`, `--move`, `--x`, `--y`); nie jest interfejsem komunikacji z aplikacją `.app`. Operacje Accessibility wykonywane z Terminala wymagają jego własnego uprawnienia Dostępność.

Skrypt Swift wypisujący standardowe okna aplikacji w bieżącej sesji użytkownika. Korzysta z systemowych bibliotek Core Graphics, AppKit i Foundation; nie wymaga pakietów zewnętrznych. Wymaga macOS 10.15 lub nowszego i narzędzi Swift (np. Xcode Command Line Tools).

Uruchom w katalogu projektu:

```sh
swift windows.swift
swift windows.swift --json
swift windows.swift --onscreen
swift windows.swift --onscreen --json
swift windows.swift --help
```

Tabela zawiera ID okna, aplikację, PID, tytuł, położenie, rozmiar i informację „na ekranie”. Nazwy aplikacji i tytuły są skracane w tabeli; JSON zachowuje pełne wartości. Kolejność: nazwa aplikacji, następnie ID okna. Skrypt pobiera jeden stan i kończy działanie.

Flaga `--onscreen` ogranicza wynik do okien z `isOnScreen: true`. Działa zarówno z tabelą, jak i z `--json`.

Kolumny `MONITOR` i `ID MONITORA` wskazują ekran, z którym okno ma największy obszar przecięcia. Przy równym obszarze wybierany jest ekran o mniejszym ID. Położenie jest porównywane w tym samym układzie współrzędnych Quartz, także dla monitorów po lewej lub nad ekranem głównym. Dla okien poza wszystkimi ekranami lub o zerowym rozmiarze monitor jest niedostępny. Dla okien ukrytych lub na innym pulpicie jest to przypisanie według zgłoszonej pozycji, a nie potwierdzenie ich widoczności. W trybie lustrzanym przypisanie nie rozróżnia fizycznych ekranów pokazujących ten sam obraz.

JSON jest tablicą obiektów o polach:

| Pole | Znaczenie |
| --- | --- |
| `windowId` | Liczbowy identyfikator okna w systemie; nie jest trwałym identyfikatorem między uruchomieniami aplikacji. |
| `application` | Nazwa aplikacji będącej właścicielem okna. |
| `pid` | Identyfikator procesu. |
| `title` | Tytuł lub `null`, gdy system go nie udostępnia. |
| `bounds` | Obiekt z `x`, `y`, `width`, `height` w jednostkach globalnego układu współrzędnych macOS; nie muszą odpowiadać pikselom fizycznym. Współrzędne mogą być ujemne przy wielu monitorach. |
| `isOnScreen` | Systemowa informacja o obecności na ekranie. Nie określa zasłonięcia przez inne okna ani minimalizacji. |
| `monitor` | Obiekt `{ "id": 1, "name": "Nazwa ekranu" }` lub `null`, jeśli brak przecięcia z dostępnymi ekranami. ID pochodzi z macOS i nie jest trwałym identyfikatorem sprzętu. |

Pusta lista daje `[]` w JSON albo komunikat w tabeli. Diagnostyka trafia wyłącznie na stderr, więc można zapisać wynik:

```sh
swift windows.swift --json > windows.json
```

Kody zakończenia: `0` — sukces lub pomoc, `1` — błąd wykonania (także nieosiągnięcie zadanej pozycji), `2` — błędne argumenty.

## Ustawianie pozycji okna

Najpierw odczytaj ID okna z tabeli lub pola `windowId`. Następnie ustaw bezwzględną pozycję jego lewego górnego rogu:

```sh
swift windows.swift --move 15271 --x -300 --y 100
swift windows.swift --move 15271 --x -300 --y 100 --json
```

To ustawia X na `-300`, Y na `100`; nie dodaje tych wartości do obecnej pozycji. Układ jest wspólny dla wszystkich monitorów: X rośnie w prawo, Y w dół od lewego górnego rogu głównego ekranu. Wartości są w punktach, mogą być ujemne i ułamkowe (z kropką dziesiętną). Skrypt nie ogranicza pozycji do powierzchni monitorów, więc można umieścić okno poza ekranami. Aplikacja lub macOS mogą jednak wymusić inną pozycję.

Przesuwane jest wyłącznie wskazane okno, bez aktywowania aplikacji, zmiany rozmiaru ani przywracania okna z minimalizacji lub pełnego ekranu. Okna zminimalizowane i pełnoekranowe są odrzucane. Obie współrzędne są wymagane. `--onscreen` nie łączy się z `--move`. Powtórzone opcje, NaN, nieskończoność i niepoprawne ID są błędami.

Wymagane jest uprawnienie **Ustawienia systemowe → Prywatność i ochrona → Dostępność** dla aplikacji uruchamiającej skrypt, np. Terminala lub IDE. Włącz ją na liście (lub dodaj przyciskiem `+`), a następnie uruchom ją ponownie, jeśli system tego wymaga. Skrypt nie wywołuje automatycznej prośby o dostęp. Uprawnienie do nagrywania ekranu opisane poniżej jest oddzielne i nie zastępuje Dostępności.

Dokładne powiązanie `windowId` z Accessibility korzysta z **prywatnej funkcji macOS `_AXUIElementGetWindow`**, ładowanej dynamicznie. Może ona przestać działać po aktualizacji systemu. Przy braku funkcji, okna lub jednoznacznego dopasowania skrypt kończy operację błędem; nie próbuje przesuwać innego okna na podstawie podobnego tytułu czy pozycji. Aplikacja musi udostępniać okno i jego pozycję przez Accessibility.

Po ustawieniu pozycji skrypt sprawdza ją ponownie, czekając na zmianę do około jednej sekundy (poszczególne wywołania Accessibility także mają timeout). Odchylenie do jednego punktu na każdej osi jest uznawane za sukces. Nie wykonuje automatycznego cofania ruchu. Jeśli system ograniczy pozycję, wynik opisuje pozycję faktyczną, a kod zakończenia wynosi `1`.

Tryb tekstowy pokazuje ID oraz pozycję przed operacją i po niej. Tryb `--json` zwraca obiekt:

```json
{
  "windowId": 15271,
  "requestedPosition": { "x": -300, "y": 100 },
  "actualPosition": { "x": -300, "y": 100 },
  "success": true
}
```

Przy odczytanej, ale nieosiągniętej pozycji JSON zawiera `success: false` i `actualPosition`. Błąd uniemożliwiający wykonanie lub odczyt wyniku (np. brak Dostępności, zamknięte okno, timeout) daje komunikat na stderr i puste stdout.

## Dostęp do tytułów okien

Bez uprawnienia do nagrywania ekranu tytuły okien innych aplikacji mogą być niedostępne. Skrypt sprawdza uprawnienie i wypisuje ostrzeżenie, ale nie wywołuje prośby o dostęp, nie robi zrzutów i nie nagrywa ekranu.

1. Otwórz **Ustawienia systemowe → Prywatność i ochrona → Nagrywanie ekranu** (w zależności od wersji macOS: **Nagrywanie ekranu i dźwięku systemowego**).
2. Włącz dostęp dla aplikacji, z której uruchamiasz skrypt, np. Terminal, iTerm lub używane IDE. Jeśli jej nie ma, dodaj ją przyciskiem `+`.
3. Jeśli macOS tego wymaga, zamknij i ponownie uruchom tę aplikację, a potem uruchom skrypt.

Uprawnienie nie gwarantuje obecności tytułu: aplikacja może go nie ustawiać.

## Zakres i ograniczenia

Skrypt używa `CGWindowListCopyWindowInfo` z `.optionAll` i `.excludeDesktopElements`, a następnie wybiera warstwę `0`. Pomija inne warstwy, w tym elementy systemowe i część okien pomocniczych lub pływających. Nie filtruje po tytule. Domyślnie uwzględnia okna poza ekranem; `--onscreen` je pomija.

„Wszystkie” oznacza standardowe okna zwrócone przez API dla bieżącej sesji. Lista może obejmować okna na innych pulpitach, ukryte i zminimalizowane, ale nie gwarantuje wykrycia każdego z nich. Nie obejmuje innych zalogowanych użytkowników. Skrypt nie odczytuje zawartości okien; zmiana pozycji następuje wyłącznie z `--move`.

Dokumentacja Apple: [CGWindowListCopyWindowInfo](https://developer.apple.com/documentation/coregraphics/cgwindowlistcopywindowinfo(_:_:)), [optionAll](https://developer.apple.com/documentation/coregraphics/cgwindowlistoption/optionall).

Nazwy i identyfikatory monitorów pochodzą z [NSScreen](https://developer.apple.com/documentation/appkit/nsscreen/devicedescription).

## Testy

```sh
python3 tests/run.py
```

Testy kompilują skrypt i scenariusze Swift w katalogu tymczasowym. Sprawdzają argumenty, dokładne dopasowanie ID, brak symbolu prywatnego, ruch z opóźnieniem, ograniczenie pozycji, błędy Accessibility i JSON, używając atrap okien. Sprawdzają też walidację pól aplikacji, filtr, zachowanie zaznaczenia, zmianę właściciela okna oraz centrowanie na monitorach po lewej i nad ekranem głównym, obszar roboczy i zbyt duże okna. Nie przesuwają rzeczywistych okien ani nie wymagają Dostępności.

Scenariusze stanu okna dodatkowo sprawdzają minimalizację, oczekiwanie na animację, timeout, maksymalizację na aktualnym monitorze, okna na granicy ekranów, ograniczenia rozmiaru i odmowę operacji dla nieobsługiwanych atrybutów lub stanów.
