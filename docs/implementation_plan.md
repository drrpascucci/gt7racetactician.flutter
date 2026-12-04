# Piano di implementazione — strategia consumi e soste

Documento di continuità fra sessioni. Descrive **perché** il modello è stato
rifatto, **quali decisioni** sono state prese, **cosa è stato fatto** e **cosa
resta**. Aggiornato: 2026-08-02.

---

## Come aprire una nuova chat

Incolla questo:

> Progetto GT7 Race Tactician (Flutter, telemetria UDP di Gran Turismo 7).
> Leggi `CLAUDE.md` e `docs/implementation_plan.md` prima di toccare qualsiasi
> cosa, poi dimmi cosa hai capito e aspetta istruzioni.

---

## Regole non negoziabili

1. **L'aspetto dell'app non deve cambiare.** Impaginazione, numero e posizione
   dei widget, font, colori ed etichette sono il risultato di settimane di
   lavoro e non si toccano.

   Attenzione alla distinzione: **il vincolo è sul risultato visivo, non sul
   codice dei widget.** Aggiornare getter, parametri e logica di lettura dei
   dati dentro un widget è legittimo e anzi necessario quando cambia il modello
   di calcolo. Ciò che non deve cambiare è quello che il pilota vede.

   Il modo giusto di garantirlo è un test che fissa l'output visibile — vedi
   `test/fuel_stop_box_test.dart`, che verifica testo, colori e dimensioni del
   font in ogni stato. Non basta lasciare il file intatto.
2. **La distanza è l'unica verità.** Consumi, autonomia, stint e giro della
   sosta si calcolano in metri; la conversione in numeri di giro avviene solo
   in uscita, per il pilota. Non reintrodurre medie per giro.
3. **`RaceOdometer` è la sola sorgente della distanza.** Niente contatori di
   metri duplicati nel controller o nei widget.
4. **`gt7_domain` resta Dart puro**, senza dipendenze da Flutter o telemetria.
5. **Lingua:** l'utente scrive in italiano, il codice e i commenti in inglese.

---

## Il problema di partenza

Il modello calcolava il consumo per giro:

```
avgConsumptionPerLap = (carburante all'ultimo rifornimento - attuale) / giri dal rifornimento
```

Questo assume che la sosta avvenga negli ultimi metri del giro. **Non è vero.**
In `samplelogs/high_speedring_2.gt7log` l'auto taglia il traguardo e rifornisce
**21 metri dentro il giro 8**: il modello attribuiva un giro intero di consumo a
21 metri, e da lì saltavano autonomia, stint e giro della sosta.

---

## Decisioni prese

| Domanda | Scelta | Motivo |
| --- | --- | --- |
| Struttura | Classi dedicate nel dominio | Testabili in isolamento invece di una god-class |
| Finestra mobile | 5 giri, configurabile da costruttore | Riflette il meteo che cambia senza essere nervosa |
| API pubblica | Riscrittura libera | Poi corretta in corsa: i widget vanno lasciati intatti |

La terza decisione è stata **rivista dall'utente**: l'adattamento dei widget è
stato annullato e i nomi vecchi (`predictedPitWindowStart/End`) sono rimasti
come getter alimentati dal nuovo calcolo.

---

## Architettura risultante

```
Gt7TelemetryPacket ──► RaceTelemetryProcessor    (lib/app/telemetry/)
                            │
        ┌───────────────────┼────────────────────┐
        │ delta metri       │ rilevamento box    │ lap history
        ▼                   ▼                    ▼
                    Race  (packages/gt7_domain)
                      │
      ┌───────────────┼─────────────────┐
      ▼               ▼                 ▼
RaceOdometer  FuelConsumptionModel  StintPlanner
                      │
                      ▼
              RaceViewState ──► widget (invariati)
```

`RaceTelemetryProcessor` è l'unico punto in cui un pacchetto diventa dominio.
`AppRuntimeController` fa solo connessione, ciclo di vita, logging e stato.

### Formule

```
fuelPerMeter = (carburante a inizio finestra - attuale) / metri percorsi
rangeMeters  = carburante attuale / fuelPerMeter
giro sosta   = giri completati + floor((metri nel giro + rangeMeters) / lunghezza giro)
```

Dettagli e casi limite in `docs/fuel_strategy.md`.

---

## Step eseguiti

1. **Esplorazione** della pipeline esistente e dei punti in cui la distanza era
   duplicata (controller, dominio, `RaceLap`).
2. **Analisi dei log reali** con due script scritti apposta
   (`packages/gt7_telemetry/tool/`): hanno confermato il rifornimento a 21 m dal
   traguardo e che prima del via GT7 riporta `currentLap = 0` per 70–150 m.
3. **`RaceOdometer`** — metri totali, metri nel giro, `trackLength` derivato dal
   primo giro pulito osservato per intero.
4. **`FuelConsumptionModel`** — litri/metro su finestra mobile, con reset al
   rifornimento e conservazione del tasso pre-sosta durante il rifornimento.
5. **`StintPlanner`** — giro della sosta, finestra, stint e litri consigliati,
   calcolati in metri e convertiti in giri in uscita.
6. **`Race` riscritto** come orchestratore, con cache del piano.
7. **Frequenza di ricalcolo ridotta** — vedi sezione dedicata.
7. **`RaceTelemetryProcessor`** estratto dal controller, testabile senza Flutter.
8. **Test**: dominio riscritto, replay sui log reali, scenari sintetici di
   rilevamento box, controller.
9. **Documentazione**: `CLAUDE.md`, `docs/fuel_strategy.md`, questo file.
10. **Ripristino dei widget** allo stato del commit, su richiesta dell'utente.

---

## Frequenza di ricalcolo della strategia

Il piano si ricostruisce **una volta ogni 40 metri percorsi**
(`Race.planRefreshMeters`), cioè circa una volta al secondo a 150 km/h e ogni
mezzo secondo in velocità. Prima era una volta per pacchetto UDP, 60 volte al
secondo: su un giro di 3 km si passa da ~4300 ricalcoli a ~75.

Il trigger è la **distanza, non l'orologio**: resta deterministico e quindi
verificabile replicando un log, senza dipendere dal tempo di esecuzione.

Oltre alla soglia, la cache viene invalidata **subito** su eventi che spostano
davvero la risposta:

* **nuovo giro** — cambia il giro su cui il pilota deve agire;
* **inizio e fine rifornimento** — ma *non* durante, così i litri suggeriti
  restano fermi mentre il pilota li legge, invece di scendere man mano che il
  serbatoio si riempie;
* **cambio dei parametri gara** (`raceType`, `raceLaps`, `raceTimeMs`,
  `tankCapacity`), che sono setter e reagiscono solo a un valore diverso: il
  runtime li riscrive a ogni pacchetto con lo stesso valore, e senza quel
  controllo la soglia non servirebbe a niente.

Errore massimo introdotto: il giro della sosta può essere in ritardo di 40 m,
meno dell'1% di un giro.

`Race.planComputations` conta le ricostruzioni, così la frequenza si verifica
con un test invece di darla per buona
(`test/race_telemetry_processor_test.dart`, gruppo *strategy refresh rate*).

## Bug corretti lungo la strada

1. **`trackLength` restava 0** — lo snapshot era finito nel ramo "giro iniziato",
   dove la distanza percorsa è ancora ~0.
2. **`avgLapTimeMs` ignorava la finestra** — calcolava il divisore da `lapCount`
   e poi lo scartava, usando `laps.length` (che includeva il lap-0 sentinella e
   il giro incompleto).
3. **Il rilevamento box non vedeva il rifornimento** — richiedeva carburante
   costante su 5 pacchetti, ma durante il rifornimento il livello sale.
4. **Tempi sul giro da `timeOfDayMs`** — è l'orologio di gioco, accelerabile
   fino a 24×. Ora si usa `packetId`, che avanza a 60 Hz fissi.
5. **Lap-0 sentinella** — falsava tutte le medie; rimosso.

---

## Stato dei test

| File | Esito |
| --- | --- |
| `packages/gt7_domain/test/race_domain_test.dart` | 24 verdi |
| `test/race_telemetry_processor_test.dart` | 14 verdi |
| `test/fuel_stop_box_test.dart` | 7 verdi — blindano l'aspetto del box |
| `test/app_runtime_test.dart` | 6 verdi |
| `test/race_telemetry_replay_test.dart` | 4 verdi |
| `test/runtime_shell_test.dart` | **8 rossi, preesistenti** |

Gli 8 rossi cercano etichette UI (`Search PS`, `Last laps`, `FL`, `Strategy`)
rimosse da rinomine precedenti a questo lavoro. Verificato su worktree pulito
dell'ultimo commit: fallivano già identici. **Non correlati alla strategia.**

`flutter analyze`: nessun errore. I 3 warning residui erano già nel commit.

---

## Barra di avanzamento gara (2026-11-27)

Richiesta esplicita dell'utente, quindi eccezione concordata alla regola
sull'aspetto: una barra a tutta larghezza che rappresenta l'intera gara.

| Domanda | Scelta | Motivo |
| --- | --- | --- |
| Dove | Sotto la dashboard in landscape, a destra in portrait | Richiesta utente; il portrait è stato sbloccato (`main.dart`, manifest `fullUser`) |
| Quali soste | Tutte quelle previste | Richiesta utente |
| Posizione della sosta | Linea del traguardo dell'ultimo giro raggiungibile | È lì che il pilota entra davvero ai box |
| Litri mostrati | Carburante da avere **dopo** il rifornimento | Richiesta utente ("P 30L") |

Calcolo in `StintPlanner._planPitStops`: si avanza sosta per sosta; ogni
carico divide in parti uguali la distanza residua sui serbatoi che servono,
con il margine del 2%. Allineare ogni sosta alla linea del giro (invece che al
punto in cui il serbatoio si svuota) sposta correttamente le soste successive.

**Differenza voluta con `NEXT STOP`:** il box mostra in pit lane
`suggestedRefuelLitres` (litri da *aggiungere*, calcolati dal punto di secco),
la barra i litri *totali* dopo la sosta. Possono differire di qualche litro.

`StintPlan` ora riporta `traveledMeters`/`finishMeters` anche quando i consumi
non sono ancora noti, così la barra mostra la gara appena c'è la lunghezza
pista.

Test: `packages/gt7_domain/test/pit_stop_plan_test.dart`,
`test/race_progress_bar_test.dart`. Verificato sull'emulatore con
`high_speedring_2` riprodotto attraverso il relay.

## Prima prova in pista (2026-11-27, Le Mans, 7 giri)

Registrata in `recordings/session_20261127_113920.gt7log` via relay, nessun
pacchetto perso. Giri da 13,3–13,7 km, un rifornimento a fine giro 3
(36,2 → 88,9 L, a 43 m dal traguardo), arrivo 2° con 9,7 L.

* **Consumi, soste, barra:** corretti dal vivo. Dopo il giro 1 la barra
  mostrava `P 36L` a fine giro 5 (finestra L 2-5); dopo la sosta "STAY OUT".
* **Giri rimanenti sbagliati (corretto):** `RaceViewState.remainingLaps`
  usava `config.targetLaps` (10) invece dei giri di GT7 (7). Ora usa
  `raceLaps`, con fallback sulle impostazioni (`test/remaining_laps_test.dart`).
* **Temperature gomme illeggibili (corretto):** in modalità tablet su telefono
  i riquadri sono alti ~30 dp e il bordo fisso da 8 dp copriva i numeri (la
  barra ha tolto altezza). Il bordo ora scala con il riquadro (8 dp sui
  riquadri normali) e il valore si riduce invece di essere tagliato
  (`test/tyre_tile_test.dart`).
* **Contachilometri del box CURRENT LAP (corretto):** mostrava
  `totalDistanceMeters`, cioè tutta la sessione compreso il rodaggio prima del
  via. Ora mostra `lapDistanceMeters`, i metri del giro in corso
  (`test/portrait_dashboard_test.dart`).

## Seconda prova a Le Mans (2026-11-27)

7 giri, target 27'45", cambiata al 100%. Registrazione
`session_20261127_145446.gt7log`, 0 pacchetti persi. Consumo ~20 L/giro, una
sosta a inizio giro 5 (box arancione con 35 L da aggiungere), arrivo con 10 L.

* **NEXT STOP "L -1" (corretto):** quando il primo giro utile è già passato il
  planner riporta `earliestPitLap = -1`; il box lo stampava. Ora la finestra
  parte dal giro in corso ("L 4 - 5"), `test/fuel_stop_box_test.dart`. Regola:
  il box non mostra mai un numero segnaposto, senza dato scrive UPDATING.
* **Litri ai box = totale dopo il rifornimento:** il pilota si è fermato un
  giro prima del previsto per l'usura gomme (la telemetria non la riporta).
  Il box mostrava i litri *da aggiungere* (`suggestedRefuelLitres`, calcolati
  sulla sosta pianificata e in calo mentre il carburante entra). Ora mostra
  `StintPlan.refuelTargetLitres` come "58 L": litri da avere a fine
  rifornimento per una sosta fatta *dove si trova l'auto*, distanza al
  traguardo divisa sui pieni necessari + margine. Non dipende dal carburante a
  bordo, quindi resta fermo durante il rifornimento. Sul replay: 58 L contro
  57,8 L realmente consumati dal box alla bandiera.
* **Rilevamento box più robusto:** auto ferma ≥ 3 s (era 1,5: un'auto ferma in
  pista per ~1,8 s a metà giro 4 risultava ai box); sotto i 90 km/h lo stato
  box si lascia dopo 10 s invece di 0,5 (la frenata dal limitatore alla
  piazzola faceva comparire "BOX" per un istante).
* **Replay automatico:** `test/le_mans_next_stop_replay_test.dart` ripassa la
  registrazione (saltato se `recordings/` non c'è) e controlla: mai "-1",
  totale stabile durante il rifornimento e sufficiente fino al traguardo, una
  sola comparsa della lettura box.
* **Giri dal contatore GT7:** il planner usava i giri *osservati*; se l'app si
  collega a gara iniziata ne contava uno in meno (barra indietro di un giro,
  74 L invece di 56 nel replay da metà gara). Ora `Race.lapsBehindCar`.
* **Riserva di mezzo giro:** il margine del 2% lasciava 0,2 L al traguardo (e
  con stime su meno giri si restava a secco). Ogni totale di rifornimento
  (box e `P nnL` della barra) ora tiene `refuelReserveLaps = 0.5` giri in
  più: 67 L nel replay, ~9 L all'arrivo.
* **BOX THIS LAP soppresso in corsia box:** a Le Mans la corsia box taglia il
  traguardo, il "giro della sosta" iniziava con l'auto già ai box e l'avviso
  copriva i litri (`test/pit_alert_test.dart`).
* **Regola: nessun banner in corsia box.** Né BOX THIS LAP, né "N LAPS
  REMAINING", né il banner di cambio vista; quello già a schermo sparisce
  all'ingresso in corsia (`test/pit_alert_test.dart`).
* **Sosta un giro prima se si arriva quasi a secco:** se al traguardo del giro
  proposto resterebbe meno di mezzo giro di carburante
  (`StintPlanner.pitLineReserveLaps`), la sosta è proposta al giro prima; se
  è troppo vicino anche il traguardo del giro in corso, "BOX" subito. Nel
  replay propone fine giro 4, dove il pilota si è davvero fermato.
* **Niente sfarfallio:** dentro lo stesso giro (e stesso stint) il giro della
  sosta può solo anticipare (`Race._latchedPitLap`, passato al planner come
  `latestFirstStopLap`); a ogni nuovo giro o rifornimento si ricalcola libero.
  Il replay verifica che nessuna lettura ricompaia dopo essere sparita.
* **Barra coerente in corsia box:** con l'auto in corsia la prima sosta della
  barra è quella in corso (posizione attuale, stessi litri del riquadro),
  non più quella pianificata più avanti (`StintPlanner.plan(boxNow:)`).
  Verificato sull'emulatore col replay: "P 64L" sulla ruota e "64 L" nel box.

## Selettore di vista (2026-11-27)

Il tasto a icona per cambiare vista non si capiva: mostrava l'icona della vista
*di destinazione* e nominava le viste per dispositivo. Sostituito da
`ViewModeSelector`, un interruttore `[ LAPS | DELTA ]` con la vista attiva in
blu, centrato fra EXIT e SETTINGS. A ogni cambio (selettore; dal 2026-12-04 il
doppio tocco passa invece da asciutto a bagnato)
compare per 1,5 s il banner "LAPS VIEW"/"DELTA VIEW", che non sostituisce un
"BOX THIS LAP" mostrato da meno di 5 s. Nel codice i valori restano
`DashboardViewMode.tablet`/`smartphone` (= LAPS/DELTA). Pagine da sfogliare
scartate dall'utente. Test: `test/view_mode_selector_test.dart`.

Configurazione di prova sull'emulatore: Le Mans, 7 giri, tempo target 27'45",
IP PS 192.168.1.8.

## Prova dal vivo da smartphone (2026-12-04, senza log)

Osservazioni del pilota e interventi:

* **Schermo che si spegneva in gara:** `FLAG_KEEP_SCREEN_ON` in
  `MainActivity`, nessun plugin.
* **LED a 90% uguali al gioco (corretto):** la base dello short shift era il
  limitatore (`maxAlertRpm`) e il lampeggio restava sulla spia di GT7
  (`minAlertRpm`), qualunque fosse l'impostazione. Ora 100% = spia di GT7 e
  la percentuale la anticipa (`ShiftPoint`); a Le Mans 90% = 7200 giri invece
  di 8000.
* **BOX THIS LAP in corsia box (corretto):** la corsia veniva riconosciuta
  dopo il traguardo (limitatore tenuto meno di 2 s, poi auto ferma per 3 s),
  e il giro nuovo diventava il giro della sosta. L'avviso ora aspetta i
  90 km/h ed è annullato se nel giro compare la corsia
  (`test/pit_alert_test.dart`).
* **Consumi in alto (landscape DELTA):** barra gara a tutta larghezza sotto il
  contagiri, poi NEXT STOP | STOPS REMAINING, CURRENT LAP | FUEL LEVEL, delta;
  gomme a destra sotto la barra. Vista LAPS e portrait invariati
  (`test/dashboard_wet_and_delta_layout_test.dart`).
* **Asciutto/bagnato:** doppio tap ovunque, barra azzurra in WET, target +30%.
* **Report di fine gara:** `RaceReport`, schermata `RaceReportView`
  (`test/race_report_replay_test.dart` su Le Mans 30': tempi GOOD ±0,8%,
  consumi GOOD ±1,1%, cambiate EXCELLENT 84% entro ±2,5%).

Nei log la piazzola dei box è raggiunta prima che GT7 avanzi il contatore
giri: il giro d'ingresso risulta spesso "PIT" più che "IN LAP". Per il
report è indifferente (entrambi esclusi).

Script di analisi aggiunti in `packages/gt7_telemetry/tool/`:
`analyze_shifts.dart` (spia di cambiata e giri delle cambiate),
`analyze_pit_entry.dart` (velocità attorno ai cambi giro con rifornimento),
`analyze_end.dart` (contatori giri a fine gara).

Da validare in pista: soglie del report (`ReportThresholds`), filtro del gas
sulle cambiate, apertura automatica del report al traguardo.

## Cosa resta

### Portrait (fatto, 2026-11-27)

`PortraitDashboard` dispone gli stessi box due per riga, con le gomme a tutta
larghezza; in modalità tablet aggiunge la tabella giri sotto. Il landscape usa
ancora il codice di prima, intatto. `DeltaBox` ha ora un `FittedBox` su valore
ed etichetta: identico quando c'è spazio, si riduce invece di strabordare
(`test/portrait_dashboard_test.dart`).

Orientamento: manifest `fullUser` (non `fullSensor`), così il blocco rotazione
del telefono viene rispettato — su un supporto in auto il pilota deve poterlo
fissare.

Aperto: in modalità tablet su un **telefono** in portrait la tabella giri è
stretta e tronca le colonne ("A…", "1:09…"). Su un tablet vero ci sta.

### Da validare in pista

Il modello è verificato su log registrati, **mai su una sessione dal vivo**.

1. **Soglie del rilevamento box** (`PitDetectionSettings` in
   `race_telemetry_processor.dart`). Nei log disponibili le soste erano ad auto
   ferma con rifornimento. Da provare: sosta **senza** rifornimento e piste con
   pit lane lunga.
2. **Gara a tempo** — la stima dei giri residui dipende dalla media mobile; da
   osservare con meteo variabile.
3. **Litri consigliati** — margine di sicurezza fisso al 2%
   (`StintPlanner.safetyMarginRatio`), da tarare col serbatoio reale.

### Aperto, non urgente

* **8 test UI rossi** — riparabili solo riscrivendoli contro la dashboard
  attuale. Lavoro separato, da fare quando l'utente lo decide.
* **Finestra mobile non esposta in UI** — configurabile solo da costruttore
  (`consumptionWindowLaps`, `lapTimeWindowLaps`).
* **`samplelogs/high_speedring_2.gt7log`** (11 MB) è in staging: decidere se
  tenerlo nel repo.
* **`.git/worktrees/gt7-baseline`** — cartella residua di un worktree
  temporaneo, non rimossa per un lock di OneDrive. Innocua, sparisce con
  `git worktree prune` dopo un riavvio.
* **Lavoro non committato**: siamo su `main`, valutare un branch.

---

## Comandi

```powershell
flutter analyze
flutter test --concurrency=1
Push-Location packages\gt7_domain; dart test; Pop-Location
```

Analisi di un log (`dart run` dalla radice non funziona: il build hook di
`objective_c` fallisce su Windows):

```powershell
Push-Location packages\gt7_telemetry
dart run tool/analyze_log.dart ../../samplelogs/high_speedring_2.gt7log
dart run tool/analyze_start.dart ../../samplelogs/high_speedring_2.gt7log
Pop-Location
```
