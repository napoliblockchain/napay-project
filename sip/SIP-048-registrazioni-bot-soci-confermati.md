# SIP-048 - Registrazioni dei bot, soci solo confermati, utenti più recenti

- Stato: OPEN
- Area: Account / Associazione
- Repo: `napay`
- Branch target: `feat/sip048-*` da `main` di `napoliblockchain/napay`
- Segnalato: 2026-12-10

## Contesto

Dopo il passaggio alla v2 (2026-11-24) sono comparsi utenti con nome e cognome di lettere casuali e indirizzi
di terzi (molti Gmail pieni di punti, il trucco dei bot per far sembrare nuova la stessa casella). Conteggio
in produzione del 2026-12-10, solo numeri:

- 67 utenti con email confermata (id 1-74): nessun nome casuale;
- 31 utenti mai confermati (id 75-105, registrati sulla v2): tutti con nome casuale, 16 con Gmail con i punti.

La registrazione non ha difese contro i bot. Ogni iscrizione manda la mail di attivazione: con Brevo attivo
dal 2026-11-25 sera quelle mail arrivano davvero a indirizzi di terzi, con rischio per la reputazione del
mittente. Gli account mai confermati compaiono anche in "Association members" come soci. La pagina Users
ordina per cognome: non si vedono gli ultimi iscritti. La tabella `users` non ha la data di registrazione;
l'id cresce a ogni iscrizione.

## Decisioni utente - 2026-12-10

1. Pulizia dei 31 account a mano, uno alla volta, dall'utente (pagina del socio, "Elimina").
2. Registrazione: campo nascosto anti-bot, tempo minimo di compilazione, limite sulle mail di attivazione.
   Nessun limite per IP.
3. Elenco soci: solo utenti con l'email confermata.
4. Pagina Users: ordinamento per iscrizione, più recenti e più vecchi.
5. Nessuna cancellazione automatica degli account mai confermati.

## Proposta

**Registrazione (decisione 2).**

- Campo nascosto nel modulo: invisibile alle persone (anche ai lettori di schermo), i bot lo compilano. Se
  compilato, nessun account e nessuna mail; la risposta è la stessa di una registrazione riuscita, così il
  bot non impara nulla.
- Tempo minimo: il modulo porta l'ora in cui è stato mostrato, firmata dal server. Se arriva prima di
  qualche secondo, o con l'ora alterata o troppo vecchia, nessun account e stessa risposta.
- Mail di attivazione: al massimo 3 reinvii al giorno per account, conteggio sul server, oltre ai limiti già
  presenti per email e per IP sul modulo di reinvio. La mail della registrazione non conta. Oltre il limite,
  stessa risposta generica di oggi, nessuna mail.
- Ogni rifiuto finisce nel registro attività, senza dati personali (solo il motivo).

**Elenco soci (decisione 3).** In "Association members" e nei suoi conteggi ed export solo utenti con l'email
confermata. Gli account non confermati restano visibili solo in Users.

**Pagina Users (decisione 4).** Ordinamento per iscrizione nei due sensi (id), con i più recenti come
scelta rapida; colonna e filtro "email confermata".

**Eliminazione da Users (richiesta utente 2026-12-10).** Oggi un account si elimina solo dalla pagina del socio
in "Association members": con la decisione 3 i non confermati non sarebbero più eliminabili. In Users, per
gli account con email non confermata, pulsante "Elimina" (POST con CSRF, conferma con il dialogo dell'app)
con le stesse regole e la stessa procedura dell'eliminazione del socio: stessa cascata, bloccata con
pagamenti di quote, merchant, operatore POS, profilo diverso da User o il proprio account.

## Criteri di accettazione

- Modulo con il campo nascosto compilato: nessun utente, nessuna mail, stessa pagina di conferma.
- Modulo inviato troppo presto o con l'ora alterata: nessun utente, nessuna mail, stessa pagina di conferma.
- Iscrizione normale di una persona: invariata.
- Reinvio dell'attivazione oltre il limite: nessuna mail, stessa risposta.
- "Association members": nessun utente con email non confermata, conteggi ed export compresi.
- Users: ordinamento per più recenti e più vecchi, filtro sull'email confermata.
- Users: un account non confermato si elimina dalla sua pagina; un account confermato, protetto o con
  pagamenti, merchant o POS no (nessun pulsante, e rifiuto anche se la richiesta arriva lo stesso).
- Test automatici per ogni punto; suite esistenti verdi.

## Impatto

- `napay`: registrazione (`SiteController`, modulo e vista), reinvio attivazione, ricerca soci, ricerca,
  vista ed eliminazione in Users (stessa regola di `MemberDeletion`), traduzioni.
- Nessuna migrazione dei dati v1; nessun cambiamento per gli utenti già confermati.

## Note implementative

- Pulizia (decisione 1): l'eliminazione dalla pagina del socio cancella l'account e, a cascata, profilo di
  socio, consensi, accessi e promemoria; lo storico dei consensi resta senza riferimento all'utente. È
  bloccata se l'utente ha pagamenti di quote, è merchant o operatore POS, o non ha il profilo User: per i
  bot non succede. Dopo il rilascio i non confermati si eliminano da Users.
- Le mail già partite verso indirizzi di terzi: controllare nel pannello Brevo rimbalzi e segnalazioni.
- Tempo minimo: variabile `SIGNUP_MIN_SECONDS` (predefinito 3, 0 lo spegne). In produzione non serve
  impostarla.
- Gli id nei link di Users sono cifrati per sessione: l'eliminazione accetta solo l'id del link mostrato
  all'amministratore.
- Correzione collaterale: in Users le credenziali (`authKey`, `accessToken`, `activationCode`) non sono più
  filtrabili dalla ricerca.
- Da chiarire con la decisione 5: esiste già una pulizia automatica (cron `membership/purge-unverified`,
  ogni notte) che elimina gli account del sito mai verificati da oltre 7 giorni. I 31 bot sono sopravvissuti:
  va verificato in produzione se il cron gira e se i bot rispondono ai suoi criteri.

## Verifica repository

- `napoliblockchain/napay`, branch `feat/sip048-registrazioni`, commit `f56202a7`.
- Test: nuovo `tests/application/pending-accounts.php` (27 controlli: elenco soci, ordinamento e filtro di
  Users, credenziali non filtrabili, eliminazione solo per l'amministratore, POST con CSRF, cascata).
  Registrazione 134 controlli (moduli scartati, tempo minimo), attivazione 98 (limite giornaliero).
- Suite verdi: runtime, member-signup, legal-documents, email-identity, membership-requests,
  membership-portal, membership-reminders, navigation, presentation, password-change.
- `presentation.php` falliva già su `main` (cercava il vecchio modulo di stato `users-form`): allineato ai
  pulsanti Disattiva/Attiva.
