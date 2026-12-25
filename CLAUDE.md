# GT7 Race Tactician — guida al progetto

App Flutter (Android-first) che legge la telemetria UDP di Gran Turismo 7 e
fornisce al pilota, in tempo reale, consumi, tempi medi e strategia di sosta.

> **Leggi anche `docs/implementation_plan.md`** prima di modificare la logica di
> gara: contiene le decisioni prese, gli step già fatti e cosa resta aperto.

## Regola sull'interfaccia

**L'aspetto dell'app non deve cambiare** senza una richiesta esplicita
dell'utente. Impaginazione, numero e posizione dei widget, font, colori ed
etichette sono frutto di settimane di messa a punto. (Eccezione già concordata:
la barra di avanzamento gara, vedi sotto.)

Il vincolo è sul **risultato visivo**, non sul codice: aggiornare getter,
parametri e logica di lettura dentro un widget è legittimo, e necessario quando
cambia il modello di calcolo. A non dover cambiare è ciò che il pilota vede.
Garantiscilo con un test sull'output (esempio: `test/fuel_stop_box_test.dart`),
non lasciando il file intatto.

## Struttura

Monorepo: app Flutter alla radice, logica riusabile in `packages/`.

| Percorso | Ruolo | Dipendenze |
| --- | --- | --- |
| `lib/` | Shell app, runtime controller, UI dashboard | tutti i package |
| `packages/gt7_telemetry` | Trasporto UDP, decrypt, parsing, filtro pacchetti | Dart puro |
| `packages/ps_discovery` | Discovery LAN e handshake PlayStation | Dart puro |
| `packages/gt7_domain` | Modello di gara, consumi, previsioni stint | **Dart puro, nessuna dipendenza** |
| `packages/gt7_design_system` | Tema, colori, widget primitivi | Flutter |

`gt7_domain` non conosce né Flutter né la telemetria: è testabile con `dart test`
puro e va tenuto così.

## Flusso dei dati

```
UDP :33740                     Gt7TelemetryClient
   │                                  │
   ▼                                  ▼
Gt7PacketCodec ──► Gt7TelemetryPacket ──► RaceTelemetryProcessor
 (decrypt+parse)                          (lib/app/telemetry/)
                                              │
                    ┌─────────────────────────┼──────────────────────────┐
                    │ delta metri             │ rilevamento box          │ lap history
                    ▼                         ▼                          ▼
                              Race  (packages/gt7_domain)
                                │
              ┌─────────────────┼──────────────────┐
              ▼                 ▼                  ▼
        RaceOdometer   FuelConsumptionModel   StintPlanner
       (metri, giro,      (litri/metro,        (giro del pit,
        trackLength)     finestra mobile)      stint, refuel)
                                │
                                ▼
                     RaceViewState ──► widget dashboard
```

`RaceTelemetryProcessor` è il solo punto in cui un `Gt7TelemetryPacket` viene
tradotto in aggiornamenti di dominio. Il controller (`AppRuntimeController`) si
occupa solo di connessione, ciclo di vita, logging e pubblicazione dello stato.

## Principi da rispettare

**La distanza è l'unica verità.** Consumi, autonomia, stint e giro della sosta
si calcolano in metri e si convertono in numeri di giro solo per la UI. Non
reintrodurre medie "per giro": la sosta ai box non avviene a fine giro (nei log
reali cade 21 m *dopo* il traguardo) e ogni modello per-giro sbaglia.

**`RaceOdometer` è la sola sorgente della distanza.** Non duplicare contatori di
metri nel controller o nei widget.

**La lunghezza pista non è nella telemetria.** Viene derivata dal primo giro
pulito osservato dall'inizio alla fine, scartando i giri con sosta. Un giro
osservato solo in parte misura sempre *più corto* del vero, mai più lungo: per
questo un giro pulito successivo più lungo del 5% sostituisce il riferimento.

**Il pilota legge numeri di giro.** La formula è
`giro sosta = giri completati + floor((metri nel giro + autonomia) / lunghezza giro)`.

**Condizioni variabili.** Consumi e tempi sul giro usano una finestra mobile
(default 5 giri) così che pioggia o pista che si asciuga si riflettano in fretta.

**`timeOfDayMs` è inaffidabile** (orologio di gioco accelerato). Per i tempi usa
`packetId`, che avanza a 60 Hz fissi. Vedi `docs/distance_calculation.md`.

## Rilevamento box

GT7 non dice se l'auto è ai box. Si inferisce, in ordine di affidabilità:

1. **carburante in aumento** — accade solo durante il rifornimento;
2. **auto ferma** dopo il via (~3 s sotto 1 km/h: un testacoda in pista ne dura ~2);
3. **velocità costante e bassa** (~2 s, 20–90 km/h) — limitatore pit lane.

Prima del via la partenza lanciata è anch'essa a velocità costante: il segnale 3
è quindi soppresso finché `currentLap < 1` e nei primi 500 m del giro 1.
Verificato sui log: prima del traguardo GT7 riporta `currentLap = 0` e l'auto
percorre 70–150 m a 112–156 km/h.

Sotto i 90 km/h lo stato box si abbandona solo dopo 10 s senza segnali (la
frenata dal limitatore alla piazzola interrompe il segnale 3), sopra dopo 0,5 s.

Ai box il riquadro NEXT STOP mostra i **litri totali da avere a fine
rifornimento** (`StintPlan.refuelTargetLitres`), calcolati dalla posizione
attuale: il pilota può fermarsi prima del giro previsto (usura gomme, che la
telemetria non riporta). Mai un numero segnaposto: senza dato scrive UPDATING.
In corsia box **nessun banner** (BOX THIS LAP, giri rimanenti, cambio vista).
Il rilevamento box arriva con secondi di ritardo (a Le Mans l'auto taglia il
traguardo a 60 km/h e si riconosce solo da ferma): i banner di inizio giro
aspettano quindi una velocità sopra i 90 km/h, e BOX THIS LAP non compare più
in un giro in cui la corsia box è stata vista (test dal vivo: compariva con
l'auto già in corsia).

La sosta proposta è l'ultimo giro il cui traguardo si raggiunge con almeno
mezzo giro di carburante; dentro un giro può solo anticipare, mai posticipare
(evita lo sfarfallio quando il carburante è al limite). Il blocco non vale in
corsia box e si azzera all'ingresso e all'uscita, altrimenti BOX resta a
schermo dopo la sosta.

La riserva (mezzo giro di default) si imposta in **Settings → Race →
Reserve** (`AppConfig.fuelReservePercent`, 10–100% di un giro). Vale sia al
traguardo del giro di sosta sia sui litri a fine rifornimento. A Le Mans una
riserva di un quarto di giro avrebbe permesso una sola sosta invece di due.

**Soste obbligatorie** (**Settings → Race → Mandatory stops**,
`AppConfig.mandatoryStops`, 0–10): se il carburante ne richiede meno, il piano
(`StintPlanner._mandatoryPlan`) divide in parti uguali la distanza dall'ultima
sosta al traguardo, una sosta per linea del giro più vicina, mai dopo quanto
consente il carburante né sull'ultimo giro; senza dati sulla mescola non c'è
altro criterio. Ogni sosta carica il carburante fino alla successiva più la
riserva. `Race.pitStopsMade` conta gli ingressi in corsia box dopo il via
(un rientro entro mezzo giro dall'uscita è la stessa sosta); in corsia quella
in corso è ancora da pianificare. Nelle gare a tempo le soste obbligatorie
tolgono il loro tempo.

**Soste scelte dal pilota** (**Settings → Race → Pit strategy**, AUTOMATIC o
MY LAPS; `AppConfig.pitStrategy`, `manualStopLaps`, in vigore
`activeStopLaps`): servono per mescole obbligatorie e usura gomme, che la
telemetria non riporta. `StintPlanner._manualPitStops` mette le soste a fine
dei giri scelti e sostituisce le soste obbligatorie; ogni sosta carica fino
alla successiva più la riserva. Il carburante ha l'ultima parola: se non
basta, la sosta viene anticipata; se cadrebbe prima di metà strada dalla
precedente è una sosta in più e quella scelta resta. La stessa regola di metà
strada decide se una sosta fatta in anticipo vale come quella programmata. Un
giro scelto e passato senza fermarsi decade. Finite le soste scelte, decide
il carburante. Si piazzano in `PitStopsDialog` (si apre con MY LAPS o
toccando l'anteprima in Settings), sulla stessa `RaceProgressBar` della gara
(`planning: true`: maniglie P1, P2…, sotto la linea i numeri dei giri, a
intervalli regolari se non ci stanno, sempre quelli delle soste) lunga quanto i giri
dichiarati in Settings. Partono a distanza regolare (tante quante le soste
obbligatorie, almeno una), ADD STOP ne aggiunge, si trascinano, REMOVE toglie
quella selezionata, EVEN SPACING le ridistribuisce. Regole in
`lib/app/config/stop_laps.dart`: mai due sullo stesso giro né sull'ultimo,
massimo 10, mai meno delle soste obbligatorie (REMOVE si ferma lì; se
aumentano, le mancanti si aggiungono). Finché sono regolari aggiungere o togliere ridistribuisce; dopo
uno spostamento la nuova va a metà dello stint più lungo. In Settings le
soste regolari seguono i giri dichiarati quando cambiano. Se i giri
dichiarati, o quelli mandati dal gioco, non bastano più per le soste scelte,
`fitStopLaps` ne tiene lo stesso numero a distanza regolare. Provato e
scartato: campo di testo con i giri separati da virgola. Funziona anche senza consumo (gare con consumo a zero: `P`
sulla barra, senza litri) e nel giro 1 su pista sconosciuta. L'elenco vuoto
vale come AUTOMATIC. L'impostazione resta per le gare successive.

**Consumo troppo alto** (solo con le soste scelte dal pilota): se il
carburante non arriva alla prossima sosta scelta, NEXT STOP mostra quel giro
in rosso (`StintPlan.plannedPitLap`) e accanto, in verde, l'ultimo giro
raggiungibile con la riserva (`nextPitLap`). A inizio giro il banner diventa
rosso con CONSUMPTION TOO HIGH e la voce dice `Consumption too high. Pit by
lap N`. Si aggiorna in tempo reale nei due versi: qui il blocco "solo in
anticipo" non vale, c'è solo un decimo di giro di isteresi. Sul giro verde
resta BOX.

**Consumo affidabile solo dopo circa un giro**
(`FuelConsumptionModel.measuredMeters`): la partenza a pieno gas consuma il
doppio (High Speed Ring: 5,8 L/km a 150 m, 3,0 a regime) e nel giro 1
spostava la sosta dal 12 al 7. Prima di allora il carburante non sposta le
soste scelte (salvo autonomia sotto i 2 giri) e niente viene bloccato.

**Buchi di telemetria** (STOP/START, app in background; oltre 1 s):
`Race.resumeAfterGap` riparte a misurare, altrimenti il carburante bruciato
su metri mai visti gonfia il consumo; il giro visto in parte non misura la
pista. Una gara ricominciata nel frattempo si riconosce da giro, giri
totali, auto, ultimo e miglior tempo, o serbatoio più pieno nel giro 1.

`test/race_scenarios_test.dart` guida gare intere nel controller vero con
`test/support/simulated_race.dart` (menu, griglia, STOP/START, pausa, soste,
riapertura): ogni modifica alla strategia va provata lì.

STOPS REMAINING è il numero di soste del piano (`StintPlan.pitStops`), cioè
le stesse disegnate sulla barra.

Dopo un rifornimento il consumo continua a usare quello misurato prima della
sosta, finché l'auto non ha percorso un giro con il nuovo carburante: i primi
metri in uscita dai box, da soli, facevano crollare l'autonomia di un terzo.

## Preparazione della gara (meno domande possibili)

Il pilota vuole partire: l'app ricava dalla telemetria tutto ciò che può.

- **Tipo di gara** (`RaceSetupDetector`, `lib/app/runtime/race_setup.dart`):
  GT7 manda `totalLaps` già in griglia (giro 0). Sopra 0 gara a giri con
  quei giri, 0 gara a tempo. Vale solo per la sessione in pista
  (`AppRuntimeController.raceType`, `RaceViewState.raceType`) e **non
  riscrive mai il tipo salvato in Settings**: menu, replay e griglie online
  mandano `0/0` (online per 18 s prima dei giri veri), e l'app riapriva con
  gara a tempo. Da fermi in griglia con `0/0` si aspettano 30 s. Da soli in
  pista (`totalCars` 1) vale la gara di Settings, senza domande.
- **Solo pacchetti in pista** (`Gt7TelemetryPacket.isOnTrack`, bit 0 di
  `flags`): gli altri non toccano il modello di gara. In pausa (`isPaused`,
  bit 1) l'auto è congelata: non è una sosta e il cronometro è fermo.
- **Minuti** (l'unica domanda): in una gara a tempo, una volta per sessione
  (di nuovo se il giro torna indietro), `RaceMinutesDialog` sulla dashboard
  chiede i minuti; tasti rapidi con l'ultimo valore in verde, più "Other".
  Mai nei replay. Chiuso senza risposta resta il valore precedente.
- **Short shift per auto**: `carCode` nel pacchetto; la mappa auto → %
  sta in `SharedPreferences` (`gt7_short_shift_by_car`). Un'auto nuova tiene
  l'ultimo valore; cambiarlo in Settings lo lega all'auto in pista, il cui
  nome compare sotto lo slider (`assets/data/cars.csv`, `ID,Name` con
  `ID` = `carCode`).
- **Pista** (facoltativa): **Settings → Race → Track**, elenco con ricerca
  da `assets/data/tracks.csv` (134 tracciati con ID e lunghezza, SUGO e le
  10 varianti di Autumn Ring comprese, con ID provvisori negativi). Fonti e
  licenze dei due elenchi in `assets/data/SOURCES.md`: gt7telemtrace (MIT)
  basato su ddm999/gt7info (MIT-0), che per le piste è fermo a maggio 2026.
  Controllo di aggiornamento: le ultime auto e piste uscite devono esserci.
  GT7 non manda l'ID della pista.
  La lunghezza ufficiale (`RaceOdometer.nominalTrackLength`) vale finché un
  giro pulito non dà quella misurata, così la strategia c'è già nel giro 1;
  si ignora se il giro in corso la supera del 5% (pista sbagliata). Le
  misurate vengono più corte dell'1–2% (High Speed Ring 4322 m contro 4345,
  Le Mans ~13,4 km contro 13.629). Il file di log si chiama
  `<pista>_<giri>L|<minuti>min_<data>.gt7log` (`sessionName`). Provati e
  scartati: riconoscimento automatico dalla linea del traguardo e download
  periodico dell'elenco (complessità senza guadagno di tempo per il pilota).

## Controllo della PlayStation

Un IP sbagliato va segnalato prima della gara. `checkPlaystation()` nel
controller interroga solo quell'indirizzo (`PlaystationDiscoveryService.probe`:
porta 9302 per PS5, 987 per PS4) quando si sceglie l'IP e, dopo START, se in 5 s
non arrivano dati (`firstPacketTimeout`). Se nessuno risponde, o la console è in
standby, `connectionWarning` apre `ConnectionWarningDialog` (CHANGE IP, RETRY,
CONTINUE); si chiude da solo appena la console risponde o arrivano dati. Nella
barra di stato compare "No PlayStation" e il tasto diventa STOP. Se la console
risponde ma GT7 è nei menu non si avvisa.

## Gare a tempo

La gara finisce al primo traguardo tagliato dopo lo scadere del tempo. Vedi
`docs/timed_race_test_plan.md`.

- **Orologio di gara:** `Race.raceClockMs` = tempi giro ufficiali del gioco
  (`lastLapTimeMs`) dei giri completati + tick di `packetId` del giro in corso.
  Verificato fotogramma per fotogramma sul timer a schermo di GT7: coincide al
  centesimo. Il timer parte con il cronometro del giro 1, fino a 2 s *dopo* il
  passaggio di `currentLap` a 1: non contare in tick dal cambio di giro. Non
  usare l'orologio del telefono.
- **Giro finale stimato:** si proietta dal tempo del giro in corso, dove il
  giro è senza sosta, e cade sempre su una linea.
- **Margine:** se il tempo scade entro 0,05 giri da una linea, si pianifica il
  giro dopo (`flagMarginLaps`).
- **Blocco anti-oscillazione:** dentro un giro la stima può solo crescere.
  Al giro nuovo può scendere solo oltre il doppio del margine.
- **Tempo delle soste:** ogni sosta futura toglie tempo (`pitStopTimeMs`):
  misurato sull'ultima sosta, altrimenti `pitLaneTime` della configurazione.
  A Le Mans una sosta con rifornimento costa circa 90 s, contro i 30 s di
  default.
- **Giro medio:** esclude i giri con sosta (`Race.pitLaps`).

## Comandi

```powershell
flutter pub get
flutter analyze
flutter test --concurrency=1
```

Test dei package (Dart puro, più rapidi):

```powershell
Push-Location packages\gt7_domain; dart test; Pop-Location
Push-Location packages\gt7_telemetry; dart test; Pop-Location
```

`--concurrency=1` evita conflitti di copia file sotto `build\test_cache` su
Windows.

### Attenzione: `dart run` dalla radice non funziona

Il build hook di `objective_c` (dipendenza transitiva) fallisce su Windows. Gli
script di analisi vanno eseguiti dalla cartella del package Dart puro:

```powershell
Push-Location packages\gt7_telemetry
dart run tool/analyze_log.dart ../../samplelogs/high_speedring_2.gt7log
dart run tool/analyze_start.dart ../../samplelogs/high_speedring_2.gt7log
Pop-Location
```

## Emulatore e registrazione delle sessioni

Il PC fa da ponte fra la PS e l'emulatore Android: `tool/relay.dart` manda
l'heartbeat alla console, salva ogni pacchetto in `recordings/*.gt7log`
(gitignored, stesso formato dei log di esempio) e lo inoltra all'emulatore.
**L'app non sa nulla del relay**: si collega alla PS come sempre e riceve i
pacchetti sulla sua porta 33740.

```
PS ──UDP──► PC :33740 (relay.dart) ──► 127.0.0.1:33750 ──adb emu redir──► emulatore :33740
                    │
                    └─► recordings/session_YYYYMMDD_HHMMSS.gt7log
```

Tutto in un comando (emulatore, redirect, install, avvio app, relay):

```powershell
.\scripts\emulator_relay.ps1 -PlaystationIp 192.168.1.17 -Install
```

Senza PS, `tool/fake_ps.dart` riproduce un log via UDP verso il relay
(lanciato con `--ps 127.0.0.1`): prova l'intera catena live.

```powershell
Push-Location packages\gt7_telemetry
dart run tool/relay.dart --ps 127.0.0.1
dart run tool/fake_ps.dart ../../samplelogs/high_speedring_2.gt7log --speed 4
Pop-Location
```

Controllo dell'app sull'emulatore (adb in `%LOCALAPPDATA%\Android\Sdk\platform-tools`):
`adb exec-out screencap -p > shot.png` per lo schermo, `adb exec-out uiautomator
dump /dev/tty` per testi e coordinate, `adb shell input tap x y` per i tocchi,
`adb shell settings put system accelerometer_rotation 0` seguito da
`adb shell settings put system user_rotation 0|1` per portrait/landscape (se
`adb shell service check window` risponde "not found" l'emulatore è in uno
stato rotto: `adb emu kill` e riavvio a freddo con `-no-snapshot`).
Package: `it.pasqc.gt7racetactician_app`.

Il relay mette in coda (max 600) i pacchetti che il sistema non accetta subito;
`fwdDropped` nella riga `STATUS` conta quelli scartati. Il canale `adb redir`
verso l'emulatore non regge ~360 pacchetti/s: **per i replay usa al massimo
2×**; a 2× e a 60 Hz reali (gara di Le Mans) resta a zero.

Il filtro sui `packetId` dell'app scarta i pacchetti con ID più basso
dell'ultimo visto: se un replay riparte da capo, riavvia l'app (o STOP/START)
prima di rilanciarlo, altrimenti la dashboard resta ferma.

## Distribuzione su Firebase App Tester

Le build per i test sul telefono si pubblicano su Firebase App Distribution
(progetto `gt7-race-tactician`) con `scripts/publish_apptester.ps1`: compila
l'APK release, lo carica con la Firebase CLI e lo assegna ai tester. L'app id
viene da `android/app/google-services.json`.

```powershell
.\scripts\publish_apptester.ps1 -Testers "<email>" -ReleaseNotes "..."
```

- `-SkipBuild` carica l'APK già in `build/app/outputs/flutter-apk/` senza
  ricompilare; `-Groups` assegna a gruppi di tester (oggi non ce ne sono: il
  tester è l'utente, per email).
- **Senza tester né gruppi la build arriva a nessuno** finché non la si
  assegna dalla console.
- **Pubblicare distribuisce la build: farlo solo su richiesta dell'utente.**
- Prima di una nuova build alzare il build number in `pubspec.yaml` (`+2`,
  `+3`…): con lo stesso numero sul telefono le release non si distinguono.
  Versione e build vanno allineati anche in `lib/main.dart` (`packageInfo`):
  sono quelli mostrati nella barra di stato.
- La release è firmata con la chiave debug (`android/app/build.gradle.kts`):
  un APK firmato altrove non si installa sopra.
- Requisiti, già installati su questo PC: Node.js LTS (winget) e
  `npm install -g firebase-tools`, con `firebase login` fatto una volta
  dall'utente (l'accesso non si può automatizzare). Una shell aperta prima
  dell'installazione non vede `firebase`: lo script ricarica il `PATH`.

## Asciutto / bagnato

Doppio tap ovunque sulla dashboard: passa da DRY a WET e viceversa (il cambio
vista è solo dal selettore LAPS | DELTA). Si parte sempre DRY a ogni avvio; un
dialog all'apertura lo ricorda. In WET la barra gara ha lo sfondo blu (`0xFF01579B`, con linea,
tacche e scritte schiarite per il contrasto) e i
tempi di riferimento crescono del 30% (`Race.wetTargetFactor`: 1'00" → 1'18").
Ogni giro tiene la condizione in cui è stato corso (`Race.wetLaps`: bagnato se
lo è stato anche solo in parte); il delta medio confronta la media mobile con
un target che mescola giri asciutti e bagnati nella stessa proporzione.

## Luci di cambiata

Due informazioni separate. I LED seguono **sempre il regime del motore**:
coprono dal 70% al 100% della spia di cambiata di GT7 (`minAlertRpm`) e
lampeggiano lì, qualunque sia lo short shift (`Gt7RpmLedBar.startThreshold`,
fisso a 0,70 nel codice, non è un'impostazione). I colori restano legati al
regime come quando la scala partiva dall'80%: la fascia 70–80% è verde, sopra
la sfumatura verde → giallo → rosso di prima. Lo short shift
(`ShiftPoint.targetRpm`, solo se sotto il 100%) si imposta fra **80% e
100%**: sotto l'80% allo short shift i LED sarebbero ancora spenti. È la
**zona di risparmio carburante**: sotto i LED una striscia azzurra
(`0xFF81D4FA`) fino allo short shift e una arancio (`Colors.orange`, lo
stesso di BOX) oltre, separate da 4 px proprio sul limite
(`Gt7RpmLedBar.stripGap`). Raggiunto lo short shift, la casella della marcia diventa arancio con
una freccia in su: è il segnale di cambiare. Il numero dei giri non c'è più:
al suo posto una casella marcia più grande e più LED (24 in DELTA, 36 in
LAPS). Provati e scartati: sfondo arancio pieno e bordi arancio sui LED.

Su Android la vista Flutter, quando prende il fuoco (apertura automatica del
report), poteva mostrare il riquadro di fuoco di sistema: un bordino lime
attorno a tutta l'app, visto sull'emulatore. `MainActivity` lo disattiva
(`defaultFocusHighlightEnabled = false`).

## Audio

`AppConfig.audioMode` (**Settings → Race → Audio**, default VOICE RADIO):
SILENT, BEEPS, VOICE RADIO. Sulla dashboard due tasti accanto a LAPS | DELTA
(`Icons.record_voice_over` e `Icons.volume_up`): accendono voce o beep, un
secondo tocco su quello attivo spegne l'audio.

`RaceAudioCoach` (`lib/app/audio/race_audio.dart`) tiene la logica, testata
senza altoparlante (`test/race_audio_test.dart`); `DeviceAudioOutput` suona.
Voce = TTS di sistema (`flutter_tts`, en-GB) fra due clic radio; beep =
WAV generati in `assets/audio/` (`audioplayers`). Sotto `flutter test` il
controller usa `SilentAudioOutput`.

- **Fine giro** (insieme al banner, stesse condizioni): `N laps remaining` o
  `N minutes remaining`, poi `Next pit at lap N` se c'è una sosta più avanti.
  Ultimo giro: `Final lap`. Solo voce: i beep non dicono numeri.
- **BOX THIS LAP**: voce o tre beep, con il banner.
- **Go! Go! Go!**: ai box, quando il carburante, salito durante il
  rifornimento, arriva a `refuelTargetLitres` (o al pieno se il target lo
  supera). La salita si misura dal minimo visto in corsia, non dall'ultima
  lettura: con rifornimenti lenti (~1 L/s) la chiamata non partiva mai.
- **Controllo della voce** (`lib/app/audio/voice_check.dart`): con la voce
  attiva, al primo avvio dopo il tour, a ogni avvio e quando si accende la
  voce (tasto o APPLY in Settings) si chiede alla sintesi vocale se ha un
  motore e una voce inglese installata (en-GB, altrimenti en-US). Se manca,
  un avviso spiega cosa installare: DOWNLOAD VOICE (pagina dati vocali del
  motore) o INSTALL ("Speech Services by Google" sul Play Store), oppure USE
  BEEPS. Le pagine si aprono da `MainActivity` (canale `gt7/tts`). Se il
  controllo stesso fallisce non si avvisa. Provato sull'emulatore
  disattivando `com.google.android.tts` (`adb shell pm disable-user`).
- **Short shift**: sempre un beep, anche in modalità voce (dire "shift up"
  a ogni marcia stanca). Un beep per marcia: si riarma sotto il 95% dello
  short shift.

## Tour iniziale

`AppTourScreen` (`lib/app/tour/app_tour.dart`): nove pagine a scorrimento
(benvenuto, connessione, impostazioni di gara, contagiri con una
`Gt7RpmLedBar` dimostrativa, barra gara, soste, audio, asciutto/bagnato e
viste, report), con SKIP, NEXT e DONE. Compare al **primo avvio**, dopo lo splash e
prima della connessione; si riapre dal tasto **?** nella barra di Settings.
Il "già visto" è in `SharedPreferences` (`gt7_tour_seen`, `AppTourStore`),
separato dalla configurazione di gara. Se cambia il funzionamento descritto
(LED, barra, soste, doppio tap) vanno aggiornati anche i testi del tour.

## Report di fine gara

`RaceReport` (in `gt7_domain`) valuta la costanza di tempi, consumi e punti di
cambiata. Escluse dai giudizi: giro 1 (partenza), giri con la corsia box
(`Race.pitLaps`) e il giro prima se la corsia è comparsa nel primo quarto del
giro dopo (in-lap), giri oltre il 3% più lenti della mediana (incidenti,
elencati a parte). Asciutto e bagnato si giudicano separatamente. Le cambiate
contano solo a gas ≥ 80% sui giri puliti, con banda ±2,5% sul punto di
cambiata. Soglie in `ReportThresholds`. Il report si congela al traguardo
(`Race.isFinished`: giri GT7 oltre `totalLaps`; a tempo, giri completati oltre
il tempo di gara), si apre da solo e si riapre da **Settings → Report**
(provvisorio a gara in corso). Verificato su `le_mans_30min_time_race`.

## Schermo acceso

`MainActivity` imposta `FLAG_KEEP_SCREEN_ON`: lo schermo resta acceso finché
l'app è in primo piano, senza plugin (il vecchio `wakelock` è deprecato).

## Portrait

In verticale la dashboard usa `PortraitDashboard` (box due per riga, gomme a
tutta larghezza) e la barra gara corre sul lato destro; il landscape resta il
layout principale e non passa da quel codice.

**Per ora il portrait è nascosto**: l'app resta in landscape
(`setPreferredOrientations` in `main.dart` senza `portraitUp`, manifest
`userLandscape`, che gira fra i due landscape rispettando il blocco
rotazione). Il codice del portrait resta; per riattivarlo rimettere
`portraitUp` e `fullUser`.

## Barra di avanzamento gara

`RaceProgressBar` (sotto la dashboard in landscape LAPS, subito sotto il
contagiri e a tutta larghezza in landscape DELTA, sul lato destro in portrait)
rappresenta l'intera gara: ruota = posizione dell'auto, `P nnL` = soste future
con i litri da avere **dopo** il rifornimento. I dati vengono da
`StintPlan.pitStops`, `traveledMeters` e `finishMeters`, tutti misurati dalla
linea di partenza del giro 1 (il rodaggio prima del via è escluso). Le soste
cadono sulla linea del traguardo dell'ultimo giro raggiungibile; prima della
lunghezza pista la barra mostra `RACE LENGTH AFTER LAP 1`.

## Log di esempio

`samplelogs/*.gt7log` sono catture UDP grezze (non decifrate) di sessioni reali.
Formato: timestamp `int64` big-endian in microsecondi, lunghezza `uint16`
big-endian, payload cifrato.

**Possono essere incompleti**: sessione iniziata a metà, troncata, o vuota
(`session_1782834387699472.gt7log` è a 0 byte). I test devono verificare
invarianti e plausibilità, mai valori esatti di fine gara.

| Log | Contenuto utile |
| --- | --- |
| `high_speedring_2` | 8 giri da 4322 m, **un rifornimento al giro 8 a 21 m dal traguardo** |
| `session_1782835674099836` | 11 giri da 5340 m, nessuna sosta |
| `session_1782834387699472` | vuoto — caso limite |
| `le_mans_30min_time_race` | gara a tempo di 30', 8 giri da ~13,4 km, soste a fine giro 3 e 5 (rifornimenti a ~3 L/s) |

## Stato dei test

`test/runtime_shell_test.dart` è stato riallineato alla dashboard attuale
(etichette maiuscole, impostazioni a schede, selettore LAPS | DELTA). **Tutta
la suite è verde.** `DashboardStatusBar` ora ha il testo elastico con ellissi:
nei test (font con glifi quadrati, più larghi del reale) a 720 dp strabordava.
Le sigle FL/FR/RL/RR delle gomme non esistono più (rimosso il parametro
`label` di `TyreTile`).

## Lingua

L'utente scrive in italiano; il codice, i commenti e i nomi sono in inglese.
