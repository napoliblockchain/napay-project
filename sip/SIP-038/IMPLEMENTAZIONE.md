# SIP-038 - Implementazione per micro-step

## A - Cifratura offline (in corso, 2026-11-26)

Riutilizzare GnuPG, gia usato per il backup manuale chain, ma con destinatario
asimmetrico: sul server solo chiave pubblica e fingerprint intera attesa.
Script interno eseguibile nel futuro container strumenti; nel primo collaudo
si usa GnuPG locale con chiavi usa-e-getta, senza installazioni sull'host.
Nessuna nuova dipendenza richiesta alle VPS in questo passo.

Ingressi: chiave pubblica, fingerprint, backup locale completo, directory
privata di uscita. Percorsi assoluti canonici, fuori dal repository; proprietario
corrente e permessi privati per dati/uscita; niente symlink o file speciali.
Rifiutare chiavi private, bundle con piu chiavi primarie, fingerprint errata,
file vuoto o destinazione gia presente. Keyring temporaneo separato dal profilo
utente. Nessuna ricerca di chiavi in rete. Pubblicare il file cifrato solo a
completamento, senza sovrascrivere. Backup originale sempre conservato.

Prove: decifratura in keyring separato con confronto byte per byte; keyring
con sola chiave pubblica non decifra; manomissione rifiutata; casi negativi
percorsi/permessi/chiavi e assenza di output completo su errore.
Questo NON e una prova di ripristino MySQL o di upload S3.

## B - Trasporto S3 e contenitore strumenti

Scegliere/verificare client e immagine versionata, fornire controlli preliminari
senza rete e upload dei soli cifrati. Config da file privato; HTTPS verificato,
nessun secret in argomenti/log, retry limitati, nessun delete remoto.
Bucket, endpoint e permessi effettivi da confermare prima di chiamate reali.
Retenzione remota non implementata senza decisione utente.

## C - Collegamento backup e timer

Riutilizzare backup-daily.sh: dump locali restano validi se upload fallisce,
ma il servizio segnala errore. Lock e idempotenza per evitare sovrapposizioni.
Backup coerente della chain/chiavi in passo dedicato; mai tar live del DB Besu
senza procedura consistente e finestra autorizzata.

## D - Ripristino e attivazione

Download da S3, decifratura con chiave custodita fuori VPS, ripristino MySQL e
chain su risorse usa-e-getta e confronto dati. Poi guida di attivazione, solo
con autorizzazione utente; nessun deploy incluso nel codice.

Fonti GnuPG:
- https://www.gnupg.org/documentation/manuals/gnupg/GPG-Input-and-Output.html
- https://www.gnupg.org/documentation/manuals/gnupg/GPG-Esoteric-Options.html

## Esito A (2026-11-26)

Implementati docker/backup-offsite/encrypt.sh e tests/backup-offsite.sh.
Eseguiti 19 controlli offline: recupero identico byte per byte, file 0600,
chiave pubblica incapace di decifrare, rifiuto sovrascrittura e corruzione,
fingerprint corta/errata, chiave privata, backup leggibile da altri,
directory pubblica, symlink diretto/antenato, path relativo, backup vuoto o
parziale, chiave malformata, bundle multiplo, errore GPG simulato e concorrenza.
Chiavi/dati esclusivamente usa-e-getta; nessuna chiamata di rete o DB.
Lint bash superato. ShellCheck non disponibile nell'ambiente locale.

La verifica di integrita OpenPGP non e una firma del produttore. Non pubblicare
plaintext di un recupero prima del successo finale GPG. Questi controlli non
provano disponibilita S3, ripristino MySQL/Besu o robustezza del futuro container.
Nessun timer, dato utente, backup reale o stack condiviso modificato.

## Contratto B - contenitore e invio (2026-11-26)

Client scelto: rclone ufficiale 1.76.0, digest fissato; base Alpine 3.23 con
digest fissato. GnuPG/Bash/coreutils dal repository firmato Alpine. Container
non root, filesystem readonly, tmpfs privato e sorgente montata readonly.
Nessun socket Docker o porta pubblicata. Cifratura con network=none; upload
in processo separato, senza chiave privata e senza dump in chiaro montato.

Configurazione KEY=value strettamente allowlist (mai source): S3_ENDPOINT,
S3_BUCKET, S3_PREFIX, S3_REGION, S3_ACCESS_KEY_ID, S3_SECRET_ACCESS_KEY.
Endpoint HTTPS sul dominio contabostorage.com; bucket gia creato e privato.
CA aggiuntiva facoltativa da file, mai disabilitare la verifica TLS.
Preflight --check controlla solo input e involucro OpenPGP, senza rete.
Invio copyto con --immutable e checksum, key remota contenente SHA256 del
cifrato; niente delete, sync, creazione bucket o retention implicita.
Retry limitati (3/2), timeout connessione 5s, operazioni 30s, durata massima5m.
Config rclone generata in directory temporanea 0700 con file0600; ambiente
client ripulito, output SDK non inoltrato per evitare URL firmati/credenziali.
Controllo involucro non certifica integrita/recuperabilita senza chiave privata.

Rclone puo richiedere lettura metadati oltre alla scrittura; non promettere
permessi write-only prima della prova delle policy reali Contabo. Endpoint,
bucket, credenziali e retention reale ancora non forniti: niente accesso live.

Fonti:
- https://rclone.org/commands/rclone_copyto/
- https://rclone.org/flags/
- https://contabo.freshdesk.com/en/support/solutions/articles/103000411092-object-storage-s3-compatibility-protocols-and-connection-settings

## Allineamento branch (2026-11-26)

Branch rinominato feature/backup-offsite. Fetch origin/main eseguito:
main=f0f2e7e, ancora privo dei tre commit documentali 4944ddb,817e509,72e47f6.
Il branch conserva base72e47f6 e le modifiche locali; fast-forward non possibile,
nessun merge/rebase/commit forzato. Da riconciliare prima della PR, preservando
SIP-037..040 e aggiornamento archiviazioni che mancano ancora su main remoto.

## Esito B (2026-11-26)

Implementati Dockerfile/.dockerignore, tools.sh, upload.sh e helper condiviso
private-inputs.sh (estratto dalla cifratura, regressione invariata). Config di
esempio senza segreti, README aggiornato. Suite effettivamente eseguite:

- 19 verifiche cifratura;
- 20 controlli contratto trasporto offline con client simulato;
- 10 verifiche reali su S3 TLS usa-e-getta: cifratura nonroot senza rete,
  preflight senza rete, upload, retry, CA/hostname/autenticazione rifiutati,
  download/decifratura identica, collisione remota rifiutata, nessuna porta host.

Suite offline eseguite anche nel container Alpine/GnuPG2.4.9/rclone1.76.0;
corrette incompatibilita regex musl e riconoscimento pacchetto OpenPGP AEAD.
Per i soli test mock la tmpfs consente exec; e2e/runtime usa tmpfs noexec.
Container e rete e2e rimossi, immagine test conservata. Nessun secret reale,
bucket Contabo, database o VPS usato. Non e un ripristino MySQL o Besu.

Non completati: packaging manifest duraturo, integrazione timer/backup locali,
policy e credenziali reali Contabo, retention approvata, ripristino DB/chain,
review indipendente e attivazione produzione. Nessun commit/push/deploy.

## C0 - Manifest e set cifrati persistenti (2026-11-26)

Prima del timer: seal-set compone 1-16 backup completi in directory privata.
Identificativo derivato da fingerprint destinatario, nomi e SHA256 sorgenti;
manifest.sha256 elenca soltanto i cifrati e le loro impronte, non i contenuti.
Pubblicazione atomica della directory dopo cifratura e verifica completa.
Retry dello stesso set riusa byte cifrati identici (OpenPGP altrimenti e casuale).
Un set esistente corrotto non viene rimpiazzato silenziosamente. Input cambiati
durante la preparazione, nomi duplicati, path esterni nel manifest e symlink
rifiutati. Nessun invio, cancellazione o timeout di retention implicito.
Verifica checksum e guard di consistenza, non firma del produttore; il timer
e il recupero database restano passi separati.

Esito C0: 13 controlli su host e container, compresi recupero esatto, retry,
ordine input, manifest alterato, corruzione, permessi, duplicati, symlink,
fallimento cifratura e pubblicazione concorrente. Regressioni A/B rieseguite
(19+20+10). Manifest locale: upload del manifest remoto e integrazione del job
restano da fare; nessun timer attivo o dato reale modificato.

## Contratto C1 - invio set completo (2026-12-02)

Comando upload-set: config privata, chiave pubblica/fingerprint, set gia
sigillato, directory privata di stato e CA opzionale. Riusa i tre strumenti
esistenti; nessun parsing alternativo delle credenziali o secondo client S3.

Prima di rete: verifica del set e di TUTTI gli archivi con upload --check;
cifratura del manifest con chiave pubblica verificata, metadati locali di
integrita e contesto persistente, pubblicati atomicamente. Contesto legato a
hash del manifest, fingerprint e hash della config (mai valori in chiaro).
Retry conserva stesso manifest cifrato; corruzione del contesto e un errore,
non motivo per ricrearlo silenziosamente. Ruotare credenziali/config o chiave
crea un nuovo contesto; gli oggetti dati restano content-addressed.

Lock non bloccante sulla directory di stato esistente: serializza anche set
diversi che usano quella coda, evitando file lock manomettibili. --check e
senza rete ma prepara/valida il manifest cifrato locale; non scrive ricevute.
State e set sono privati e fuori repo, il set resta readonly per lo script.

Invio di tutti gli archivi, nuova verifica del set, manifest cifrato ULTIMO,
poi ricevuta locale atomica. Qualunque errore restituisce exit nonzero e
mantiene originali, set e contesto. Nessun rollback/cancellazione remota.
Una ricevuta precedente registra successo storico, non disponibilita attuale:
anche i retry completi riconfermano tutti gli upload con upload.sh.

Manifest contiene nomi/hash dei cifrati; upload.sh pubblica ogni oggetto come
SHA256-basename. Anche manifest usa tale regola. La ricevuta privata contiene
hash del manifest cifrato, hash del manifest locale e numero archivi; non
contiene segreti o URL firmati. Non e una firma ne una prova di restore DB.
Timeout/retry restano quelli per-oggetto di B; set massimo16 file, manifest
aggiuntivo. Nessuna retention, timer o nuova operazione S3 automatica.

Test: preflight senza rete, manifest decifrabile, ordine di invio, errore a
meta set/manifest senza ricevuta nuova, retry su byte identici, ricevuta
corrotta, archivi/manifest/stato/key/permessi invalidi prima della rete,
lock concorrente e tutti gli input conservati. Regressioni A/B/C0 obbligatorie.

## Esito C1 - 2026-12-02

Implementati upload-set.sh, dispatcher e packaging (.dockerignore incluso),
README e test dedicati; estesa la fixture TLS gia esistente, senza secondo
client S3 o parser credenziali. Context e manifest cifrato persistenti,
lock non bloccante sulla coda, ricevuta atomica dopo tutti i file e manifest.
Metadati cache con dimensioni limitate; errori/corruzione non mascherati.

Eseguiti sul codice finale nel container non-root: cifratura19, trasporto
mock20, set13, upload-set22 =74 controlli offline; E2E S3 HTTPS14, incluso
upload set completo, download/decifratura manifest e retry identico.
C1 dedicata eseguita anche sull'host (22). Bash syntax, diff check e indice
SIP43 verdi; ShellCheck non disponibile. Immagine locale test
napay/backup-offsite:c1-test costruita, non pubblicata o certificata per rilascio.

Una prima esecuzione dei mock nel container era fallita: tmpfs Docker con
noexec implicito ignorava il mock GPG eseguibile. Riprodotta la causa con
fixture minima, rieseguiti i soli mock con exec esplicito; runtime/E2E
conservano noexec. Nessun controllo applicativo indebolito.

C1 pronto per review. Nessun commit/push/deploy di questa tranche, nessun
accesso Contabo o dato reale; nessun timer, cancellazione o retention.
Resta C2: integrazione job/timer opt-in, percorso di recupero/catalogo remoto,
restore MySQL/Besu isolato, policy/credenziali reali e attivazione autorizzata.
Questi test non sono un ripristino di database o un test delle policy Contabo.

## Contratto D1 - prova ripristino MySQL isolata (2026-12-02)

Estendere la fixture S3 TLS esistente con opzione esplicita, senza cambiare
il percorso base o duplicare uploader/parser. Due MySQL della stessa famiglia
8.4 gia usata dal progetto, nessuna porta host/rete esterna e volumi unici
usa-e-getta. Credenziali casuali solo da file privati. Riutilizzare helper
napay/docker/mysql-tools.sh in readonly; nessun indirizzo DB in ingresso.

DB sorgente sintetico: migration, valori binari/UTF8, decimali, FK, view,
trigger, routine ed evento con scheduler OFF. Dump vero, gzip, cifratura,
set e upload C1; poi download del manifest cifrato e del membro referenziato,
verifica checksum, decifratura in temporaneo privato pubblicato solo dopo
successo GPG/gzip. Import solo su target vuoto mediante helper esistente.
Verificare dati e oggetti, integrita FK/trigger e persistenza dopo restart
del solo target. Cifrato danneggiato non pubblica plaintext e non importa;
secondo import su target non vuoto rifiutato senza mutare i dati.

Runner solo test, dipende dall'immagine C1 locale verificata e dal percorso
dell'helper Napay nel clone applicativo. Cleanup soltanto container/volumi/rete
con nomi unici del test. Nessun recupero di dump reali, Contabo o Besu implicito.
Non e un comando generico da usare sul DB produzione; autenticita/provenienza
backup, inventario remoto senza stato locale e recovery chain restano separati.

## Esito D1 - 2026-12-02

Aggiunti runner tests/backup-offsite-mysql-restore.sh e helper fixture
mysql.sh, con hook esplicito BACKUP_TEST_MYSQL_RESTORE=1 nella stessa
fixture TLS. Nessuna modifica a mysql-tools.sh Napay o codice uploader C1.
Dipendenze: immagine C1 locale, mysql8.4 gia presente e helper Napay readonly.

Due esecuzioni del drill riuscite; sull'ultima: 22 verifiche, di cui8 MySQL
aggiuntive ai14 controlli TLS/set esistenti. Confrontati valori binari/UTF8,
decimali, migration e oggetti, comprese definizioni routine/trigger/evento.
Verificati FK, esecuzione trigger/procedura, cifrato alterato senza plaintext
pubblicato/SQL importato, rifiuto restore su target non vuoto e persistenza
al restart del target. Source/target con rete none, porte host assenti,
scheduler eventi OFF, credenziali casuali via file; cleanup risorse effimere.

Rieseguito percorso TLS normale senza MySQL:14 PASS. Sintassi Bash, diff e
indice SIP verificati; ShellCheck non disponibile. Questa e una prova di
ripristino LOGICO reale MySQL con schema/dati sintetici, non verifica del
dataset completo Napay o delle procedure/account DB di produzione. Non e
recovery Besu, prova delle policy Contabo o comando generico restore live.

C1+D1 ancora da review/commit, nessun push/deploy, timer o bucket reale.
Prossimo gate: recovery Besu su fixture separata e download/catalogo/runbook
operativi; successivamente job opt-in e attivazione autorizzata.

## Contratto D2 - recovery Besu isolata (2026-12-02)

Fixture opt-in separata dal drill MySQL, sulla stessa infrastruttura S3 TLS
riusata. Besu26.9.0 e strumenti init/deploy locali gia presenti, senza pull.
Chain ID di test diverso2118, genesis/validator/faucet creati da zero. Nessuna
porta host e nessuna rete produzione; immagini source/target identiche per ID.

Deploy TTS e trasferimento sintetico, registrazione riferimento storico e
stato contratto. Rifiutare snapshot di source running, poi stop con timeout
e controllo non-SIGKILL/non-OOM; archivio fisico include DB/config/key/faucet.
Cifrare con chiave recovery usa-e-getta, set C1 e invio a S3 TLS interno.
Recuperare il membro dal manifest scaricato, verificarne hash e integrita,
decifrare in temporaneo privato pubblicato solo dopo successo GPG/gzip.

Restore soltanto in directory nuova e vuota, rifiuto traversal/link/device
prima di estrarre e senza applicare owner dell'archivio. Source deve restare
fermo prima di avviare target con la medesima chiave: mai clonare un validatore
attivo su due istanze. Confrontare file sensibili senza stamparli, genesis
hash, blocco e transazione precedenti, bytecode e saldi TTS; poi verificare
nuovi blocchi e una nuova transazione sulla sola chain sintetica.

Test negativi: source attivo, target non vuoto, archivio con traversal/link,
cifrato corrotto senza pubblicazione. Cleanup solo risorse uniche etichettate.
Non e un backup a caldo o recovery della chain reale, ne una promozione di
replica o procedura generica da applicare alla VPS senza review/finestra.
Riferimento ufficiale: https://docs.besu-eth.org/private-networks/how-to/backup

### Packaging fixture D2

Immagine tools non presente: costruita localmente dal Dockerfile/lockfile
esistenti (nessuna dipendenza aggiornata). Prima prova fallita per JNA che
estraeva libreria in /tmp noexec: mantenuto noexec, estratte solo librerie
JNA/RocksDB gia nei JAR dell'immagine scelta, montate readonly come codice.
Sorgente e destinazione usano medesimo image ID e code mount readonly.
Nessun buffer di recupero reso eseguibile o nuova libreria scaricata.

Seconda prova fermata da opzioni GNU tar mutualmente incompatibili:
--keep-old-files e --no-overwrite-dir. Mantenuto --keep-old-files e guard
target vuoto, con test minimo separato che dimostra rifiuto sovrascrittura.
Prima prova completa successiva:28 PASS inclusi14 comuni TLS. Si ripete sul
probe finale con eth_call esplicita per evitare letture cache dopo la nuova tx.

Riferimenti nativi (codice dei fornitori):
- https://github.com/java-native-access/jna/blob/master/www/GettingStarted.md
- https://github.com/facebook/rocksdb/blob/v10.6.2/java/src/main/java/org/rocksdb/NativeLibraryLoader.java

### Esito finale D2 e regressioni

Esecuzione finale dopo la correzione della lettura post-transazione: Besu28
PASS, MySQL22 PASS e TLS standard14 PASS, su tre esecuzioni distinte. I
controlli comuni sono ripetuti: non sono64 scenari indipendenti. Log locali:
`/tmp/napay-backup-besu-drill-regression-20261202.log`,
`/tmp/napay-backup-mysql-after-shared-20261202.log`,
`/tmp/napay-backup-tls-after-besu-20261202.log`.

Besu ripristina storico, ricevuta/log, bytecode, supply e saldi TTS; produce
nuovi blocchi e firma una nuova transazione sintetica. Verificati rifiuto
snapshot caldo/identita duplicata, target non vuoto, traversal/link e
cifrato alterato. Sorgente e destinazione usano identico image ID; sorgente
fermo durante tutta la vita del target. Nessuna risorsa etichettata dei
drill Besu/MySQL rimasta dopo cleanup. Sintassi Bash/Node, diff e indice
SIP43 verificati; Node eseguito tramite immagine tools, non presente host.
ShellCheck assente. Main e VPS intatti.

Helper download/decifratura atomica condiviso fra D1/D2 in
`tests/fixtures/backup-offsite/recovery.sh`; regressione MySQL rieseguita
proprio per questa estrazione. Codice runtime C1 invariato dal drill.
C1+D1+D2 non committati, da review CLA. Rimangono catalogo/runbook recovery,
job opt-in e autorizzazione distinta per integrazione/attivazione reale.
Questa prova non certifica recovery del dataset reale, disponibilita Contabo,
retention o procedure di failover di un validatore produzione.

### Review indipendente CLA (2026-12-02)

C1+D1+D2 APPROVATI senza rilievi bloccanti. CLA dichiara riesecuzione
indipendente: upload-set23 PASS, MySQL22 PASS, Besu28 PASS, configurazione
explorer2 PASS, Bash e diff corretti, nessun container residuo. Sono evidenze
del reviewer, distinte dai conteggi delle esecuzioni COD sopra riportate.

Note non bloccanti recepite:
- N1: README gia indica NAPAY_MYSQL_TOOLS_FILE assoluto quando il worktree
  orchestratore non contiene il checkout Napay; mantenere override esplicito,
  senza cercare automaticamente helper in checkout vicini non selezionati.
- N2: rotazione credenziali/config S3 crea un nuovo contesto e un altro
  manifest cifrato per lo stesso set; comportamento previsto, non una nuova
  generazione dei dati. Il catalogo/runbook deve distinguere identita del set
  (manifest plaintext) e tentativi/contesti di pubblicazione; nessuna pulizia
  automatica dei precedenti manifest durante la rotazione.
- N3: ShellCheck assente; non dichiarato eseguito.

Precisazione alla nota explorer del reviewer: c3f264d e gia in main ed e stato
pushato; flag applicato dall'utente sulla VPS con riscontro documentato nel
coordinamento. Non ripetere deploy/ricreazione per questa review.
Approvazione tecnica non equivale a commit o attivazione live: lavoro resta
non committato fino a richiesta utente; niente timer, Contabo o VPS modificati.
