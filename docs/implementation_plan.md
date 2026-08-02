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

## Cosa resta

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
