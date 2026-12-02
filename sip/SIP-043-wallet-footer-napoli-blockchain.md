# SIP-043 - Footer wallet: Napoli Blockchain, senza release pubblica

- Stato: OPEN
- Area: Wallet / Brand / UI.
- Repo: poawallet (nome tecnico storico del repository, non marchio pubblico).
- Branch documentale: docs/wallet-footer-branding da origin/main orchestratore.
- Dipendenze: SIP-014/018/032; nessuna dipendenza da nuove funzioni newsletter.

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto

Il footer mostrato dall'utente riporta attribuzione a info@poawallet.net e
"Release n. test" con data. Il nome Poawallet non e piu il riferimento pubblico
voluto: il progetto va attribuito a Napoli Blockchain.

Verifica sorgente su origin/develop b5ae4e7 del wallet:
- components/Logo.php::footer() genera attribuzione da params.adminName/website;
- aggiunge una riga release dai primi sette caratteri di ../version.txt;
- se il file manca, usa "test" e data corrente: non e una release effettiva;
- il metodo e usato da views/layouts/auth.php e views/layouts/wizard.php.

## Proposta

- Footer pubblico con testo "Napoli Blockchain", senza info@poawallet.net,
  attribuzione Poawallet o contatti tecnici del vecchio marchio.
- Rimuovere l'intera riga pubblica release, compresi numero/hash, parola test
  e data; niente br o spazio vuoto lasciato dalla seconda riga.
- Riutilizzare il metodo footer centralizzato per auth e wizard. Verificare
  eventuali altri punti che mostrano la stessa attribuzione, senza aggiungere
  un footer alle pagine che oggi non lo hanno.
- Default testo semplice. Nessun link al vecchio dominio: eventuale link
  all'associazione deve essere esplicitamente concordato, non ereditato da website.
- Disaccoppiare attribuzione UI da mittente/supporto SMTP. Non modificare
  email operative, credenziali o impostazioni posta per correggere il brand.
- Conservare versione tecnica, tag/build, invalidazione cache e snackbar
  nuova versione: si rimuove solo l'esposizione nel footer, non il meccanismo
  di aggiornamento o i metadati utili a deploy/diagnostica.
- Font, contrasto e spaziatura coerenti con stile attuale, desktop/mobile.

## Criteri di accettazione

- Login, registrazione/reset che usano auth e procedura wizard mostrano
  "Napoli Blockchain"; nessun riferimento pubblico a Poawallet nel footer.
- Footer privo di release/hash/test/data con e senza version.txt.
- Nessun link poawallet.net o email del vecchio progetto nel markup footer.
- Nessuna modifica a titolo commerciale Napay, logo, accessi o autorizzazioni.
- Aggiornamenti service worker e relative informazioni tecniche continuano a
  funzionare; nessun cambio delle condizioni di custodia seed o dei pagamenti.
- Test rendering del metodo e dei layout, encoding e vista desktop/mobile;
  verifica locale prima di eventuale rilascio autorizzato.

## Impatto

components/Logo.php e test; layout auth/wizard solo se necessario per eliminare
spazi residui. Nessuna migration, nuova libreria, API o cambio configurazione
SMTP. Codice inglese, stringhe UI con sistema i18n esistente dove applicabile.

## Note implementative

Nuovo branch applicativo da main aggiornato prima del codice; non continuare
sul vecchio feature/v2-yii2-php83-docker. DEP aggiorna i manuali solo dopo che
la modifica e realmente disponibile. Nessun commit/push/deploy autorizzato
dalla sola scrittura del documento.

## Verifica repository

Analisi statica del footer e dei due layout, 2026-11-26. Funzione presente anche
nel develop wallet; nessuna modifica al codice o configurazione, nessun test
funzionale eseguito per questa proposta. Nome del repository poawallet conservato.

## Riconciliazione con develop - 2026-11-26

Footer wallet Napoli Blockchain e rimozione release richiesti e documentati; Logo::footer in develop mostra ancora attribuzione legacy e release. Nessun codice modificato.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.
