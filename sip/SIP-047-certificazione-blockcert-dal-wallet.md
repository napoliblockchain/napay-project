# SIP-047 - Certificare un documento con BlockCert da Napay Wallet

- Stato: IN_PROGRESS
- Area: Wallet / Certificazione
- Repo: `poawallet` (lavoro principale), `blockcert-worker` (passo B1)
- Branch target: `feat/sip047-*` da `main` di `napoliblockchain/poawallet`
- Segnalato: 2026-12-10
- Dipendenze: firma nel browser del wallet (in produzione dal 2026-12-09); SIP-015 di BlockCert (scheda gemella)

## Contesto

BlockCert (`blockcert.napoliblockchain.it`) certifica l'esistenza di un documento salvando sulla chain 2118
la sua impronta SHA-256. Oggi per certificare serve MetaMask. I soci usano già Napay Wallet, sulla stessa
chain: installare un secondo wallet è un ostacolo, soprattutto da telefono.

Dal 2026-12-09 il wallet tiene chiave e seed solo nel browser e firma gli invii lì: il server prepara la
transazione, il browser la controlla e la firma, il server riceve solo la firma, ricompone la transazione,
verifica chi l'ha firmata e la invia. I wallet usano il percorso BIP44: stesso seed, stesso indirizzo di
MetaMask, quindi stesso account BlockCert.

La scheda gemella in BlockCert è la SIP-015 ("Certificare da Napay Wallet, senza MetaMask"): obiettivo,
criteri di accettazione e lavoro lato BlockCert sono lì. Questa scheda descrive il lavoro nel wallet.

## Proposta

Una pagina "Certifica un documento" nel wallet:

1. l'utente sceglie il file; l'impronta si calcola nel browser e il file non lascia il dispositivo;
2. inserisce il titolo, controlla titolo e impronta e conferma con il PIN;
3. il wallet firma e invia la certificazione e la registra in BlockCert, sull'account del suo indirizzo;
4. l'utente vede lo stato e il link alla verifica pubblica.

**Architettura.** Il server del wallet è il client di BlockCert; il browser non chiama BlockCert. Le chiamate
dal browser sarebbero tra siti diversi: il cookie di sessione di BlockCert non verrebbe inviato e la
Content-Security-Policy del wallet le blocca. Il browser fa solo ciò che richiede la chiave.

**Flusso.**

- Accesso a BlockCert: il server chiede il messaggio di accesso (Sign-In with Ethereum). Il browser lo firma
  solo se riguarda il dominio BlockCert configurato, l'indirizzo dell'utente e la chain 2118, con scadenza
  vicina. La sessione BlockCert resta sul server, legata all'utente del wallet; non arriva mai al browser.
- Richiesta: il server crea la richiesta in BlockCert con titolo, tipo documento e impronta.
- Transazione: BlockCert restituisce la chiamata `certify`. Il server aggiunge numero progressivo e gas e la
  tiene in cache, legata all'utente, a uso singolo, come per gli invii. Il browser controlla contratto
  (quello configurato nel wallet, non quello della risposta), valore zero, rete e dati uguali a `certify`
  con l'impronta calcolata sul dispositivo; solo allora firma.
- Invio: il server ricompone la transazione, verifica il firmatario, la invia al nodo e comunica l'hash a
  BlockCert. Se BlockCert non risponde, l'hash resta salvato nel wallet e l'invio a BlockCert si ripete.
- Avanzamento: il wallet chiede lo stato a BlockCert e mostra il link alla verifica pubblica.

## Criteri di accettazione

- Un socio con il solo Napay Wallet certifica un documento da iPhone, Android e computer.
- Il file non lascia il dispositivo: al server arrivano solo titolo e impronta.
- La certificazione compare in BlockCert e supera la verifica pubblica, come quelle fatte con MetaMask.
- Il wallet firma solo dopo il PIN e solo verso il contratto configurato, con valore zero e l'impronta
  calcolata sul dispositivo. Una risposta alterata di BlockCert o del server non può fargli firmare altro,
  per esempio un invio di TTS.
- Il messaggio di accesso viene firmato solo se riguarda BlockCert, l'indirizzo dell'utente e la chain 2118.
- Le nuove azioni del wallet sono POST con token CSRF; una pagina di un altro sito non può avviarle.
- Certificazioni e invii di TTS dallo stesso indirizzo non si bloccano a vicenda.
- Se BlockCert non risponde dopo l'invio, la transazione non si perde e si registra in seguito.
- Sessione BlockCert, credenziale del servizio, chiavi e firme non finiscono nei log né nel browser.
- Test automatici su stack usa-e-getta; nessun test contro i servizi di produzione.

## Impatto

- **poawallet:** pagina e voce di menu, componente client di BlockCert (solo server), azioni per accesso,
  richiesta, preparazione e invio della transazione, stato; estensione della libreria di firma del browser
  (messaggio di accesso e controllo di `certify`); tabella delle certificazioni dell'utente (migration);
  configurazione; traduzioni it-IT; test.
- **blockcert-worker:** passo B1 della SIP-015 (servizio fidato con limite per indirizzo).
- **napay-project:** variabili del wallet nel compose e in `deploy-wallet.sh` (controllo dei valori).
- **Contratto e chain:** nessuna modifica.
- **Dati v1:** nessuno da importare, la v1 non aveva certificazioni.

## Note implementative

- **Configurazione:** indirizzo di BlockCert, indirizzo del contratto di registro sulla chain 2118, file
  privato con la credenziale del servizio (fuori dai repository, come gli altri segreti del wallet).
  Il contratto configurato nel wallet è il riferimento per i controlli del browser.
- **Numero progressivo:** un solo punto assegna il numero alle transazioni dell'utente, invii e
  certificazioni. Proposta: una sola operazione firmata alla volta per utente, finché non è inviata o
  scaduta (5 minuti).
- **Gas:** stima con il nodo; sulla rete zerogas il gas si ricarica come per gli invii.
- **Tabella delle certificazioni (solo per lavorare, decisione 3):** utente, id della richiesta BlockCert,
  titolo, impronta, hash della transazione, stato, date. Il titolo può contenere dati personali: vale la conservazione della SIP-039.
- **Limite di accessi di BlockCert:** 20 accessi al minuto per IP. Tutte le chiamate del wallet escono
  dallo stesso IP: senza il passo B1 i soci condividerebbero il limite.
- **Content-Security-Policy:** nessuna eccezione nuova. L'impronta si calcola con le funzioni crittografiche
  del browser; nessuna chiamata dal browser a BlockCert.
- **Test:** contratto di registro sulla chain usa-e-getta e un finto BlockCert per le risposte, comprese
  quelle alterate; prova completa a mano con BlockCert locale (`blockcert.local`).

### Passi, uno alla volta, ognuno con test e review prima del successivo

| Passo | Repo | Cosa |
| --- | --- | --- |
| B1 | blockcert-worker | Servizio fidato: credenziale del wallet, limite per indirizzo |
| W1 | poawallet | Configurazione, client BlockCert sul server, accesso con messaggio firmato nel browser, sessione lato server |
| W2 | poawallet | Pagina "Certifica un documento": impronta nel browser, richiesta, transazione controllata e firmata, invio, registrazione in BlockCert |
| W3 | poawallet | Stato, nuova registrazione in BlockCert se fallita, link alla verifica pubblica e alle certificazioni su BlockCert |
| W4 | poawallet | "Le mie certificazioni", stato definitivo salvato nel wallet, attestato PDF delle certificazioni confermate |

B1 va in produzione prima di W1. W1-W3 si rilasciano insieme. Seconda fase (attestato PDF dal wallet,
accesso al sito BlockCert da computer con QR) dopo il primo rilascio.

### Decisioni utente - 2026-12-10

1. Il server del wallet è il client di BlockCert; il browser non chiama BlockCert.
2. Solo il tipo "Generic" nel primo rilascio.
3. Nel wallet solo il link alle certificazioni su BlockCert, nessuno storico da consultare. La tabella del
   wallet resta, ma solo per lavorare: operazione in corso, nuovo tentativo di registrazione, stato
   dell'ultima certificazione.
4. Una sola operazione firmata alla volta per utente, tra invii di TTS e certificazioni.
5. Attestato PDF e accesso da computer con QR dopo il primo rilascio.

Si parte dal passo B1 (BlockCert).

### Passo B1 - 2026-12-10

In `blockcert-worker` (SIP-015, PR #1 unita): credenziale del wallet `NAPAY_WALLET_SERVICE_TOKEN`, limite degli
accessi per indirizzo. In produzione dal 2026-12-10 (segreto caricato, Worker versione 487fd0eb): credenziale del wallet accettata, credenziale errata rifiutata, accesso con MetaMask invariato.

### Passo W1 - 2026-12-10

- `poawallet`, branch `feat/sip047-w1-blockcert-login`: configurazione (`BlockCertConfig`, spenta senza URL,
  errore se a metà), client di BlockCert sul server (credenziale Bearer, lingua dell'utente, errori senza
  dettagli), sessione BlockCert solo sul server (cifrata, legata a utente e indirizzo), azioni
  `certify/login-message` e `certify/login` (POST, CSRF; sempre l'indirizzo registrato; solo il messaggio
  emesso, un tentativo). Nel browser `WalletKeys.checkSignIn` (dominio, indirizzo, URI, chain, versione,
  scadenza entro 15 minuti, nessun campo in più) e `signMessage`. Nessuna pagina ancora: arriva con W2.
- `napay-project`, branch `feat/sip047-w1-blockcert-config`: variabili `WALLET_BLOCKCERT_URL`,
  `WALLET_BLOCKCERT_REGISTRY_ADDRESS`, segreto `WALLET_BLOCKCERT_TOKEN_FILE` (spento = `/dev/null`);
  `deploy-wallet.sh --check` rifiuta configurazioni a metà.
- Test: `tests/security/blockcert.php` (50, BlockCert finto), `wallet-keys.cjs` (48),
  `tests/deploy-wallet-blockcert.sh` (12); suite offline del wallet verde.
- Uniti: `poawallet` PR #65 in `develop` (non in `main` fino a W3), `napay-project` PR #13 e #14.

### Passo W2 - 2026-12-10

- `poawallet`, branch `feat/sip047-w2-certify`:
  - pagina "Certifica un documento" (voce nel menu "Altro" solo con BlockCert configurato): il file resta sul
    dispositivo, il browser calcola l'impronta SHA-256; titolo salvato in BlockCert, non sulla chain; link alle
    certificazioni su BlockCert. Script nel bundle `web/bundles/certify`, opzioni in un attributo della pagina,
    nessun codice inline;
  - `certify/request`: richiesta in BlockCert (tipo "Generic"), transazione `certify` di BlockCert controllata
    tutta sul server (mittente = indirizzo registrato, destinatario = registro configurato nel wallet, valore
    zero, dati = `certify` dell'impronta, chain), gas stimato dal nodo più un margine, con un tetto. Sessione
    BlockCert assente o scaduta: il browser accede (W1) e riprova. Documento già sulla chain: BlockCert lo
    collega, niente da firmare;
  - nel browser `WalletKeys.checkCertify` (stessi controlli, impronta calcolata dal file) prima della firma;
  - `certify/submit`: solo la firma; transazione ricomposta, firmatario verificato con ecrecover, invio, hash
    registrato in BlockCert. Se BlockCert non risponde l'hash resta nel wallet per il nuovo tentativo (W3);
  - una sola operazione firmata alla volta per utente (decisione 4): invii e certificazioni condividono lo
    stesso posto; una nuova preparazione fa decadere quella precedente;
  - tabella `certification` (migrazione nuova): solo stato di lavoro, nessun dato da importare dalla v1.
- Test: `tests/security/blockcert.php` (106, BlockCert e chain finti), `wallet-keys.cjs` (58), suite chain
  usa-e-getta con una `certify` vera firmata, verificata, minata e registrata (`erc20-integration` 70,
  `ui/layout` 117 con controlli CSP della pagina); suite offline verde.

### Decisioni utente - 2026-12-10 (dopo il rilascio W1-W3)

- Pagina con tutte le certificazioni fatte dal wallet e download dell'attestato PDF: cambiano le decisioni 3
  (storico nel wallet, non solo il link a BlockCert) e 5 (attestato subito; l'accesso da computer con QR resta
  dopo). Passo W4.

### Passo W3 - 2026-12-10

- `poawallet`, branch `feat/sip047-w3-status` (sopra W2): scheda "Ultima certificazione" nella pagina (titolo,
  data, impronta, transazione, stato nel wallet, link alla verifica pubblica su BlockCert); `certify/retry`
  registra di nuovo in BlockCert l'hash già inviato quando BlockCert non rispondeva; `certify/check` legge lo
  stato della richiesta (in attesa della transazione, in attesa di conferma, certificato, non riuscita). Solo
  sull'ultima certificazione dell'utente, POST con CSRF; il PIN serve solo se BlockCert chiede un nuovo accesso.
- Test: `tests/security/blockcert.php` 130, `ui/layout` 124 (scheda, pulsanti, link di verifica, CSP); suite
  offline e chain verdi.
- Prima di `main`: prova completa nel browser con BlockCert vero, poi variabili `WALLET_BLOCKCERT_*` su VPS A.

### Passo W4 - 2026-12-10

- Difetto trovato in produzione: "Controlla lo stato" leggeva lo stato da BlockCert ma non lo salvava; ricaricando
  la pagina tornava "Registrata in BlockCert". Ora "confermata" e "non riuscita" restano salvate nel wallet.
- `poawallet`, branch `feat/sip047-w4-certifications`: pagina `certify/list` "Le mie certificazioni" (dalla più
  recente, 10 per pagina), link dalla pagina "Certifica un documento"; stessa scheda per l'ultima certificazione
  e per l'elenco; stato, nuovo tentativo e controllo su qualunque certificazione dell'utente.
- Attestato: `certify/attestation` (POST con CSRF) prende da BlockCert dati e testi tradotti
  (`GET /certifications/:id/attestation`, solo certificazioni confermate e ricontrollate sul contratto). Il
  server del wallet accetta solo i campi attesi e li confronta con la certificazione salvata: stessa transazione,
  stessa impronta, wallet dell'utente, registro configurato, verifica pubblica sul BlockCert configurato.
- Il PDF si costruisce nel browser con lo stesso modulo dell'attestato di BlockCert e le stesse librerie
  (pdf-lib 1.17.1, uqr 0.1.3, licenza MIT), servite dal bundle del wallet e caricate solo al primo download.
- Nessuna migrazione: la colonna `status` accetta i due stati nuovi. Cache del service worker 029.
- Test: `tests/security/blockcert.php` 153, `attestation-pdf.cjs` 7 (PDF costruito con le librerie del
  bundle), `ui/layout` (elenco, ordine, pulsanti per stato, moduli same-origin, CSP).

## Verifica repository

- Da compilare a lavoro concluso.
