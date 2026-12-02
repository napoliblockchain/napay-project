# SIP-029 - Wallet realtime: indicizzatore della chain e push (Go)

- Stato: IN_PROGRESS
- Area: Wallet / Blockchain / Notifiche
- Repo: `poawallet` (servizio in `poawallet/realtime`), `napay-project` (compose, launcher)
- Branch target: `feature/v2-yii2-php83-docker` (poawallet)

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto
Il wallet legge i dati con tre cicli dal browser: `blockchain/ethtx` ogni 6 s,
`blockchain/check-latest` ogni 10 s, `backend/notify` ogni 5 s. Il primo chiede a
PHP di trasformare in transazioni dell'utente le righe della tabella `ethtxs`, che
dovrebbe riempire un demone systemd (`daemons/EthereumTransactions.php`) non
presente nello stack Docker: nella sandbox `ethtxs` e `ethtxs_status` sono vuote,
i pagamenti in arrivo non compaiono in Transazioni e lo stato di
sincronizzazione resta sconosciuto (pallino grigio). Esiste in parallelo
`ws-notify` (Node, WebSocket + Redis) per le notifiche, con porta sull'host.

## Decisioni
- Un solo servizio Docker `wallet-realtime`, scritto in **Go** con `go-ethereum`
  (libreria ufficiale della chain): un eseguibile, immagine minima, nessuna catena
  di pacchetti npm, concorrenza adatta a molte connessioni push.
- Lettura della chain sul server (indicizzatore), aggiornamenti al browser in
  **push SSE** (Server-Sent Events) al posto dei tre cicli.
- Napay resta indipendente: verifica i pagamenti da sé (vedi integrazione futura).

## Architettura
### Indicizzatore (passo 1)
- Chain e RPC solo da configurazione (`CHAIN_RPC_URL`, `CHAIN_ID`): mai URL RPC
  presi dal database, che sono scelti dagli utenti (rischio SSRF). Chain id
  verificato a ogni giro.
- Contratti: token scelti dagli utenti (`nodes` → `smart_contract`) su quella
  chain, raggruppati per indirizzo.
- Eventi `Transfer` letti con `eth_getLogs` per intervalli di blocchi, con un
  cursore per contratto (`chain_index_cursors`) aggiornato nella stessa
  transazione dei dati: ripresa senza perdite né doppioni dopo riavvii o errori.
  Conferme configurabili (QBFT ha finalità immediata: 0 in sviluppo).
- Per i wallet registrati (`mp_wallets`): riga nuova in `transactions` per i
  trasferimenti in arrivo; invio fatto dal wallet (riga già creata da PHP con lo
  stesso hash) portato a `complete`; nessun doppione sull'hash (lock della riga).
- Notifiche in `mp_notifications` / `mp_notifications_readers` con gli stessi
  testi di PHP (`NotificationService`); le notifiche web push restano a un passo
  successivo.
- Invii rimasti in attesa ma falliti sulla chain (ricevuta con stato 0): `failed`.
- Utente MySQL dedicato con i soli permessi necessari (lettura di wallet, nodi,
  contratti, reti; scrittura di transazioni, notifiche e cursori); password da
  file (secret Docker), mai nei log; nessuna chiave privata nel servizio.

### Push SSE (passo 2)
- `wallet.local/events` instradato dal gateway al servizio.
- Accesso con cookie firmato (HMAC) a breve scadenza emesso da PHP alla pagina:
  HttpOnly, Secure, SameSite=Strict, Path=/events; nessun token nell'URL.
- Eventi: nuova transazione, saldo, notifiche non lette, stato della rete
  (blocco della chain, ritardo dell'indicizzatore); segnale periodico di vita.
- Browser: `EventSource` con riconnessione automatica; la riga della transazione
  resta generata e codificata da PHP. Pallino: verde se connesso e indicizzatore
  al passo, giallo se in ritardo, rosso se la connessione cade.
- Limite di connessioni per utente; un'istanza (Redis solo se più istanze).

### Pulizia (passo 3)
- Rimossi: i tre web worker del browser, gli endpoint PHP `blockchain/ethtx` e
  `blockchain/check-latest`, `ws-notify`, il demone `EthereumTransactions.php`
  e la tabella `ethtxs` se non più usata.

## Integrazione futura con Napay (SIP-027)
- L'indicizzatore potrà avvisare Napay quando vede un `Transfer` verso
  l'indirizzo di un merchant ("trasferimento verso X nel blocco N, transazione
  H"), tramite un endpoint interno autenticato.
- **Napay non si fida dell'avviso**: lo usa solo come segnale per verificare
  subito quel pagamento sulla chain con le regole della fase 3 (destinatario,
  importo, riferimento, scadenza). L'avviso non cambia mai uno stato da solo.
- Il POS mostrerebbe "Pagato" all'istante; il controllo periodico attuale resta
  come ripiego se l'avviso non arriva.

## Criteri di accettazione
- Nessun trasferimento perso o duplicato dopo riavvio, errore RPC o DB.
- Nessun URL RPC dal database; nessun segreto nei log; container non root.
- Test: unitari Go (lettura eventi, idempotenza) e integrazione su MySQL e Besu
  usa-e-getta con trasferimenti reali, prima di ogni passo in sandbox.

## Stato
- 2026-11-15: decisioni prese; passo 1 in sviluppo.
- 2026-11-15: passo 1 attivo in sandbox (indicizzatore, notifiche nel DB, unico
  scrittore dei dati dalla chain).
- 2026-11-16: passo 2a (SSE) sviluppato:
  - `/events` nel servizio Go, cookie `wallet_rt` emesso da `POST /realtime/ticket`
    (10 minuti, massimo accettato 15), cancellato al logout;
  - eventi `status`, `tx` (solo id: riga e saldo riletti da `transactions/row`,
    con controllo di proprietà), `notify`, `expired`;
  - limiti: 5 connessioni per utente, 2000 in tutto; browser lento chiuso;
  - pallino verde/giallo/rosso; senza flusso notifiche ogni 30 secondi;
  - chiave condivisa in `napay-local-data/wallet-realtime/push-key` (secret
    Docker per wallet-web e wallet-realtime), gateway `/events` senza buffer.
- Passo 2b (da fare): notifiche web push inviate dal servizio Go.

## Riconciliazione con develop - 2026-11-26

Go indexer e SSE wallet presenti in develop; web push2b e pulizia completa sorgenti/processi legacy restano da attestare/completare.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.
