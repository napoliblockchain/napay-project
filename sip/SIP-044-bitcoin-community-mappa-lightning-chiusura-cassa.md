# SIP-044 - Comunita Bitcoin: mappa, Lightning, chiusura cassa e cartelli

- Stato: OPEN
- Area: Merchant / POS / Bitcoin / Comunita
- Repo: napay-project, napay, pos; poawallet non richiesto per le nuove funzioni
- Branch target: nuovi branch dedicati dai main/master aggiornati, prima del codice
- Segnalato: 2026-11-26
- Dipendenze: SIP-021/022/023/030/033; SIP-038 per backup del futuro nodo

## Contesto

Richiesta utente dopo analisi documentale di Bitmentor: integrare una mappa
pubblica dei negozi, incassi Lightning tramite infrastruttura BTCPay, chiusura
della giornata con export CSV e cartelli personalizzati. Adattare idee alla
piattaforma esistente, senza migrare a Django, sostituire BTCPay o copiare codice.

Ulteriore indirizzo utente: rivalutare sostenibilita del TTS e del wallet
storico; possibile preferenza per Bitcoin. Questo SIP propone Bitcoin-first:
nessuna nuova funzione deve richiedere TTS, chain Besu o account Napay Wallet.
Non autorizza spegnimento di servizi, cancellazione di dati o conversione fondi.

Valore da verificare sul campo: accettazione semplice per il commerciante,
costi comprensibili, riconciliazione ed esportazione; per la comunita, trovare
negozi realmente operativi e pagare senza obbligo di iscrizione a Napay.
Nessun rendimento promesso, cashback finanziato da emissioni o obbligo di detenere
un token. Eventuali sconti commerciali volontari possono essere espressi in EUR
senza introdurre nuova moneta; fuori dal primo incremento di questo SIP.

## Verifica repository

Ispezione statica del 2026-11-26, non collaudo funzionale:

- SIP-033 D3 escludeva Lightning: oggi il perimetro BTC concordato e on-chain.
  Questo SIP propone un'estensione esplicita; non riscrive retroattivamente D3.
- napay/controllers/PosPaymentsController.php::actionExport() esporta gia
  incassi TTS/BTC con filtri, scope merchant e protezione dalle formule CSV.
  Estendere quel percorso, non creare un secondo storico indipendente.
- napay/components/btcpay/StoreSettingsPayload.php imposta default BTC-CHAIN
  e regole anche per BTC-LightningNetwork: verificare insieme bootstrap,
  aggiornamento store e worker prima di abilitare Lightning, evitando reset
  della configurazione da parte del provisioning successivo.
- pos/v2/controllers/PaymentController.php contiene gia lo storico pagamenti.
- SIP-022 mantiene Napay master, account BTCPay tecnico per merchant e chiavi P3.
  Il merchant continua a operare esclusivamente da Napay/POS.

Prima dell'implementazione verificare nuovamente branch effettivamente integrati,
versione BTCPay, contratti API e permessi minimi con prove di contratto.

## Proposta

### A. Mappa e scheda pubblica dei negozi

- Pubblicazione volontaria del singolo negozio, distinta dall'attivazione merchant
  e dal consenso marketing; pubblicazione revocabile senza disabilitare incassi.
- Mappa con alternativa elenco accessibile, filtri zona/categoria e metodi
  accettati: BTC on-chain e Lightning solo quando configurati e verificati.
- Scheda con nome, indirizzo commerciale, posizione confermata dal merchant,
  orari, contatti pubblici scelti e indicazioni per raggiungere il negozio.
- Nessuna esposizione di email di login, indirizzi privati, saldi, vendite,
  operatori, ID BTCPay, xpub, chiavi o dati del socio non necessari alla scheda.
- Nessuna pubblicazione automatica degli importati v1; opt-in e anteprima.
  Stato non verificato o sospeso non deve apparire come accettazione operativa.
- Provider cartografico/geocoding ancora da scegliere: licenze, attribuzione,
  privacy, quote e costi prima di aggiungere SDK o inviare indirizzi a terzi.
  Non assumere che un tile server pubblico sia utilizzabile senza limiti.

### B. Incassi Lightning tramite BTCPay

BTCPay orchestra pagamenti; il motore Lightning e un nodo compatibile collegato,
per esempio LND o Core Lightning. Non chiamare BTCPay stesso "nodo Lightning".
Motore e topologia non sono scelti da questo SIP.

- Abilitazione per negozio dopo verifica del backend e della capacita di incasso;
  nessun accesso obbligatorio alla UI BTCPay per merchant o operatore.
- Riutilizzare creazione richiesta, esclusivita POS, autorizzazioni negozio,
  idempotenza e riconciliazione di SIP-033; registrare metodo effettivamente pagato.
- Creare fattura con importo/prezzo, scadenza e QR Lightning; fonte autorevole
  BTCPay verificato server-side. Redirect, QR mostrato o evento browser non
  provano pagamento. Webhook autenticati, duplicati e ordine invertito gestiti.
- Mai doppio incasso logico: se una fattura ammette piu metodi, riconciliare
  stesso pagamento ed eventuali sovrapagamenti; non creare tentativi duplicati
  dopo timeout senza prima controllare l'esito remoto.
- Memorizzare quantita BTC in satoshi o millisatoshi secondo contratto verificato,
  mai float; conservare cambio e prezzo originari senza ricalcolo dello storico.
- Nodo offline, liquidita insufficiente o fattura scaduta danno esito chiaro;
  eventuale alternativa on-chain richiede scelta esplicita, non cambio silenzioso.
- Prima solo regtest e pagamenti sintetici; attivazione reale separata e autorizzata.

#### Custodia: decisione bloccante prima di fondi reali

La documentazione BTCPay avverte: condividendo il nodo interno con altri merchant,
i fondi arrivano al wallet del gestore del nodo. Store separati non significano
wallet Lightning separati. Nessun accredito automatico al wallet on-chain del
merchant per il solo fatto di configurare lo store.

Opzioni da confrontare con prova tecnica:

1. Backend Lightning dedicato/controllato da ciascun merchant: separazione dei
   fondi, ma maggiore complessita operativa. UI sempre Napay; credenziali minime
   protette server-side e destinazioni validate contro SSRF.
2. Nodo comune gestito dall'associazione: richiede contabilita delle spettanze,
   regole di prelievo/regolamento, riconciliazione e gestione degli ammanchi.
   Non e non-custodial per il merchant. Nessuna approvazione implicita.
3. Backend esterno compatibile: verificare custodia, affidabilita, costi e API;
   nessun fornitore selezionato o provisioning autorizzato in questo SIP.

Prima di scegliere: approvazione utente e valutazione professionale applicabile
su responsabilita, custodia e operativita dell'associazione. Natura non lucrativa
non basta, da sola, a risolvere tali questioni. Nessun parere legale formulato qui.

#### Ricavi del nodo: distinti dagli incassi

Un nodo puo applicare commissioni di routing quando inoltra pagamenti attraverso
i propri canali; ricevere un pagamento destinato al proprio store non produce
automaticamente ricavo di routing. BTCPay non remunera il solo hosting.
La specifica BOLT #7 descrive componente base e proporzionale delle routing fee.

Valutazione economica separata: ricavi effettivi meno costi di apertura/chiusura,
ribilanciamento, liquidita, infrastruttura e gestione. Capitale nei canali e
rischio operativo restano a carico del gestore. Nessuna garanzia di traffico,
pareggio o profitto; non presentare il routing come finanziamento certo.

Eventuali commissioni di servizio Napay sarebbero una scelta commerciale distinta,
non routing fee: nessun prelievo o maggiorazione automatica e autorizzato.

### C. Chiusura della giornata e CSV

- Prima tranche: riepilogo giornaliero per negozio/POS, con fuso orario esplicito
  Europe/Rome e intervallo [inizio, fine), corretto anche nei cambi ora legale.
- Separare conteggi e importi per asset/metodo/stato: non sommare EUR, BTC e TTS
  come stessa valuta. Mostrare prezzo fiat storico distinto dall'importo ricevuto.
- Merchant vede i propri negozi; admin secondo policy; operatore solo terminale
  e permessi assegnati. Nessun nuovo accesso globale implicito all'operatore.
- Estendere export esistente con Lightning e filtri coerenti; distinguere CSV
  dello storico corrente da CSV di una chiusura congelata.
- Seconda tranche: chiusura esplicita, persistente e idempotente per ambito e
  periodo, con autore, timestamp, cutoff e snapshot/versione dei dati inclusi.
  Due richieste concorrenti non generano due chiusure equivalenti.
- Pagamenti ancora pendenti sono separati; accrediti tardivi, rimborsi o reorg
  successivi producono rettifiche tracciate, non riscritture silenziose.
- Chiusura e rendiconto operativo, non documento fiscale, scontrino o trasferimento
  di fondi; non chiude forzatamente fatture pendenti o canali Lightning.
- Export autorizzato server-side, limiti espliciti, nessun troncamento silenzioso,
  audit del download, escaping CSV e protezione formula injection anche con
  whitespace/caratteri di controllo iniziali. Nessun secret o dato non necessario.

### D. Cartelli personalizzati

- Template con brand Napay/Napoli Blockchain, nome/logo negozio, messaggio
  "Bitcoin accettato qui" e metodi realmente disponibili; anteprima e stampa.
- Primo incremento: pagina HTML/CSS stampabile con stampa PDF del browser;
  generatore PDF server-side solo se necessario e dopo analisi dipendenze.
- QR statico porta a scheda pubblica o ingresso pubblico stabile autorizzato,
  mai a sessione operatore, codice SIN, credenziale, xpub o fattura scaduta.
- QR per importo specifico rimane quello della fattura dinamica POS. Non generare
  Lightning invoice permanente; eventuale LNURL richiede contratto separato.
- Testi con lunghezza limitata e output encoded; logo tramite upload sicuro
  esistente, niente HTML/SVG arbitrario o download di URL controllati dal merchant.
- Download riservato al merchant proprietario/admin; scheda pubblica solo con
  opt-in. Versione di stampa, contrasto, area libera QR e scansione verificati.

## Ordine di implementazione proposto

1. Riepilogo giornaliero e miglioramento CSV sullo storico esistente, senza nodo.
2. Scheda pubblica opt-in, elenco/mappa e cartelli che rimandano alla scheda.
3. Chiusura persistente e rettifiche, dopo conferma della policy operativa.
4. Prova Lightning regtest: compatibilita BTCPay, permessi, custodia e liquidita.
5. Pilota reale limitato, solo dopo scelta custodiale, backup/ripristino e consenso.

Tranche 1-3 indipendenti dalla scelta del wallet TTS. Non bloccare rilascio base
Bitcoin on-chain per costruire prima un servizio Lightning multi-merchant.

## Criteri di accettazione

- Nuove funzioni utilizzabili senza TTS/Poawallet; BTC on-chain esistente invariato.
- Mappa anonima pubblica solo negozi esplicitamente autorizzati; revoca efficace
  anche su cache/feed e nessun dato privato nei payload.
- Merchant A non puo leggere/modificare/esportare schede o chiusure private di B;
  operatore e anonimo respinti sulle operazioni non consentite, anche da deep link.
- Test XSS, CSRF su mutazioni, IDOR, CSV injection, input anomalo e upload logo.
- Riepilogo/CSV coerenti con archivio e timezone; casi mezzanotte, DST, zero incassi,
  pendenti, pagamenti tardivi, rimborsi e chiusure concorrenti coperti.
- Lightning regtest: successo, scadenza, backend indisponibile, evento duplicato,
  timeout con esito ignoto e riconciliazione; contabilita senza duplicazioni.
- Nessuna attivazione Lightning da bootstrap su store non autorizzati; configurazione
  preservata ai successivi aggiornamenti; tenant e chiavi P3 restano separati.
- Nodo: test di ripristino specifico del motore scelto, seed e backup canali dove
  previsti; dump DB Napay/BTCPay da soli non dichiarati sufficienti.
- Cartelli leggibili e QR scansionabili desktop/mobile/stampa; nessun QR sensibile.

## Impatto e decisioni pendenti

Napay: schede pubbliche, autorizzazioni e report; POS: metodo Lightning e chiusura;
BTCPay: configurazione negozi e riconciliazione; orchestratore: eventuale nodo,
volumi persistenti, healthcheck, rete interna, backup e monitoraggio liquidita.
Nessuna porta nuova riservata: prima censimento SIP-016; API nodo non pubbliche.

Decisioni prima del relativo codice: provider mappa; granularita/permessi chiusura;
modello di custodia Lightning; motore e dimensionamento del nodo; policy costi.
Stato OPEN non significa approvazione di queste scelte o autorizzazione VPS.

Poawallet/TTS: eventuale dismissione richiede analisi separata di saldi, utenti,
seed, ricevute e integrazioni. SIP-028 resta proposta, non obbligo di investire
ancora nel token. Nessuno swap automatico TTS/BTC o cancellazione fondi/storico.

## Fonti e limiti

Consultate il 2026-11-26; ispirazione funzionale, non audit di Bitmentor:

- [Bitmentor README](https://github.com/mammadori/bitmentor#readme).
- [BTCPay: Lightning](https://docs.btcpayserver.org/LightningNetwork/).
- [BTCPay: FAQ e nodo condiviso](https://docs.btcpayserver.org/FAQ/LightningNetwork/).
- [BOLT #7: HTLC fees](https://github.com/lightning/bolts/blob/master/07-routing-gossip.md#htlc-fees).

Solo documentazione. Nessuna modifica applicativa, migrazione, attivazione nodo,
commissione, transazione, commit/push o deploy eseguito da questo SIP.
