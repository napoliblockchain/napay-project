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

## Contratto E1 - catalogo locale e runbook (2026-12-02)

Prima del codice: nuovo catalog-state legge soltanto lo stato C1, riusando
private-inputs.sh e lo stesso lock inode directory (condiviso per lettori,
esclusivo gia usato da upload-set). Nessuna configurazione S3, chiave GPG,
rete o decifratura necessaria. Non modifica lo stato e non avvia restore.
Output TSV atomico: header, contesto, hash manifest plaintext/cifrato, numero
archivi se ricevuta presente e stato prepared/historical_complete. Hash e
ricevuta validati, limiti4096 contesti e64KiB per busta; niente output parziale
se un contesto e corrotto. Staging .preparing.* non pubblicato resta escluso.

historical_complete significa solo ricevuta locale coerente, NON presenza
remota, origine autenticata, data certa o idoneita al restore. Rotazioni
config producono righe distinte che possono condividere source_sha256.
Nessuna data dedotta da mtime, nessuna cancellazione, ricerca checkout o
comando SQL. Catalogo remoto senza stato locale resta fuori E1.
Test: vuoto/preparato/completo, contesti ripetuti stesso set, metadati/busta/
ricevuta corrotti, permessi, symlink, lock, staging e assenza output parziale.
Runbook separa recupero su macchina fidata da upload senza chiave privata,
richiede destinazione vuota, evidenze e approvazione prima di switch live.

### Esito E1 (2026-12-02)

Catalogo implementato con19 controlli offline PASS su host e19 PASS ripetuti
in container UID1000, rete none, root readonly e tmpfs noexec. Dispatcher
catalog-state verificato nella nuova immagine locale
napay/backup-offsite:e1-test (sha256:5855edbbad729b1b540868115120c6430f857bbedc567b0cd94533a551b5ba45).
Regressione uploader23 PASS, incluso catalogo di contesti reali C1 sintetici
(completo e preparato dopo rotazione). TLS standard sulla nuova immagine14
PASS. Bash, diff e indice SIP43 verificati; ShellCheck assente. I conteggi
host/container sono ripetizioni, non scenari indipendenti.

Runbook in RECUPERO.md collegato dal SIP principale e README; corrette note
README obsolete che indicavano ancora manifest durevole/drill come mancanti.
Nessuna modifica semantica a upload-set, cifratura o trasporto. C1/D1/D2
committati su richiesta utente in daf38a3; delta E1 ancora non committato,
richiesta review separata a CLA. Nessun push, integrazione main o modifica
VPS/Contabo. Catalogo remoto/download produzione e job opt-in restano aperti.

## Contratto E2 - download manifest cifrato per hash (2026-12-02)

Prima del codice: fetch-manifest config-file SHA256 output-directory [CA],
con --check offline. Solo oggetto `<sha256>-manifest.sha256.gpg` nel prefix
configurato; non listing, selezione latest o download arbitrario. SHA da
ricevuta/evidenza indipendente, non da oggetto remoto non fidato. Directory
privata esterna repo, target inesistente anche come symlink; pubblicazione
atomica senza sovrascrittura solo dopo hash, limite64KiB e controllo busta
OpenPGP tramite upload --check. Non certifica integrita decifrata o origine.

Estrarre parser config e costruzione client gia presenti in upload.sh in
s3-client.sh, riusati senza allargare allowlist o cambiare opzioni upload.
Rclone con ambiente pulito, HTTPS/CA verificata, timeout/retry finiti, cat
limitato e budget trasferimento; stderr SDK mai rilanciato. Temp/output
contengono solo cifrato; niente recovery key o decrypt. --check non crea
staging o file. Errori lasciano destinazione finale assente, cleanup solo
staging proprio. Test mock e TLS reale includono corruzione, duplicati,
permessi/link, TLS/credenziali, offline e assenza plaintext/segreti.

### Verifiche E2 e limiti

Download mock14 PASS su host e14 PASS ripetuti in container UID1000,
readonly/networknone; solo il client mock shell richiede tmpfs exec, non
il runtime TLS che resta noexec. Trasporto esistente20 PASS, uploader23 PASS,
catalogo19 PASS dopo l'estrazione parser. Prima prova del nuovo helper fermata
da errore locale nella formattazione dell'estrazione: corretto prima di
costruire l'immagine, poi tutte le suite citate rieseguite.

TLS finale22 PASS: comprende14 scenari precedenti e8 aggiuntivi E2, fra cui
preflight offline, scarico cifrato senza recovery key, rifiuto overwrite,
certificato/hostname/credenziali errati, remoto alterato e manifest >64KiB
anche con hash atteso corrispondente. Fallimenti senza pubblicazione o staging
residuo; client SDK non riportato nei log. Immagine locale e2-test, non
pubblicata. Log `/tmp/napay-e2-tls-final.log` e
`/tmp/napay-e2-fetch-container.log`; regressioni drill separate sotto.

E2 richiede hash noto: non e inventario remoto, scelta latest o recupero di
archivi generici. Non monta chiave privata, non decifra o importa. Policy
read-only Contabo e confinamento di rete/redirect ancora da validare: la sola
allowlist endpoint del parser non dimostra egress confinato in produzione.
Nessun servizio/rete reale modificato, push/commit/attivazione eseguiti.

### Regressioni finali E2

Drill MySQL30 PASS e Besu36 PASS sulla stessa immagine e2-test:
sha256:6e42395a609dfca95523125fbbd5cb4c14b1aaef2b0d0627f1f8f8d018d051a5.
Sono rispettivamente i precedenti22/28 controlli piu8 scenari TLS E2 comuni,
non nuovi scenari DB/chain. Besu conferma ancora storico/TTS, avanzamento e
nuova tx sintetica con stessa immagine e senza doppio validatore attivo.
Log `/tmp/napay-e2-mysql.log` e `/tmp/napay-e2-besu.log`.
Nessun container/volume etichettato dei drill residuo. Sintassi Bash, diff e
indice43 SIP verdi; ShellCheck non disponibile. Main pulito e invariato.
E1+E2 restano delta non committato dopo daf38a3, consegnato per review CLA;
prossimi gate: recupero offline validato del manifest, download membri con
limiti espliciti, inventario remoto e job opt-in. Non sono gia implementati.

### Review indipendente E1+E2 (2026-12-02)

CLA approva tutto il delta dopo daf38a3, inclusi file non tracciati, senza
rilievi bloccanti. Confermati parser/client invariati nell'estrazione da
upload, download solo per hash noto, limiti/hash/busta/pubblicazione no-replace,
catalogo locale con lock condiviso e significato storico delle ricevute.
Reviewer dichiara riesecuzione catalogo, fetch, trasporto, uploader, cifratura
e TLS22, sintassi/diff corretti. MySQL/Besu non rieseguiti da CLA in questo
giro: le regressioni30/36 sopra sono evidenza COD, non doppia esecuzione.

Accettato limite ancora aperto: confinamento egress/redirect da applicare e
collaudare prima di attivare il job produzione. Approvazione tecnica non
attiva servizi e non autorizza da sola commit/push/merge. E1+E2 restano non
committati; prossimo passo recovery offline verificata e scarico membri.

## Contratto E3a - verifica offline manifest plaintext (2026-12-02)

Prima del codice: verify-manifest file SHA256-plaintext-atteso. File privato
canonico esterno al repo, snapshot temporaneo limitato64KiB, SHA da evidenza
indipendente (source_sha256 della ricevuta), non dal solo file non fidato.
Riusa grammatica seal-set/fixture:1-16 righe SHA hex64, due spazi, basename
ASCII alfanumerico iniziale e suffisso.gpg, nessun duplicato. Ricostruzione
canonica e confronto byte-per-byte respingono NUL/CRLF o newline mancante.
Output TSV solo dopo verifica completa: hash, nome e object basename.
Nessun file destinazione/stato, chiave privata, rete, GPG o import. Non verifica
presenza remota, busta membri o firma del produttore; non decifra manifest.
Test positivi/negativi e compatibilita manifest realmente prodotto da C1.

### Esito E3a

21 controlli offline PASS su host e21 ripetuti in container UID1000,
readonly/noexec/networknone. Testano hash atteso,16/17 voci, duplicati,
traversal/nomi non sicuri, NUL/CRLF/separatore/newline finale, dimensioni,
permessi/symlink, nessun report parziale e sorgente invariato. Uploader24
PASS include nuova compatibilita con manifest effettivamente sigillato C1.
TLS23 PASS include validazione offline del manifest scaricato e decifrato,
con source_sha256 dalla ricevuta locale. I22 scenari TLS precedenti ripetuti,
non23 scenari nuovi. MySQL/Besu non rieseguiti per questo delta solo parser.

Immagine locale napay/backup-offsite:e3a-test:
sha256:f770b3c03ce8aa634ac28cf05c91fc94780560191f512a1f7f4feaae5f480582.
Log /tmp/napay-e3a-{unit-final,container-final,upload,tls}.log.
Bash/diff/indice43 SIP corretti; ShellCheck assente. Primo comando di modifica
non eseguito per timeout della revisione automatica permessi; applicazione
successiva in passaggi ridotti riuscita, senza indebolire i controlli.

E3a pronto per review separata. Delta E1/E2/E3a non committato dopo daf38a3;
nessun push/merge/main/VPS/Contabo modificato. E3a NON decifra e NON scarica
archivi: recovery GPG guidata e download membri restano lavoro successivo.

## Contratto E3b - scarico membro cifrato (2026-12-02)

Prima del codice: fetch-member [--check] config manifest-plaintext
SHA256-plaintext-atteso membro max-byte output-directory [CA]. Riusa E3a
prima di qualsiasi rete, selezione da report validato senza rileggere input;
no membro assente/percorso arbitrario. Limite byte positivo canonico esplicito,
max100GiB, durata massima30m e timeout inattivita30s. Limiti scelti dall'operatore,
non dimensioni provate del backup: C1 non registra dimensioni nel manifest.

Estrarre trasferimento cifrato E2 in fetch-cipher.sh, mantenendo E2 a64KiB/1m;
riusare limiti rclone, hash/busta, publish no-replace e cleanup. Output
<hash>-<membro>, privato; nessun plaintext/keyring/decrypt/import. --check
nessuna rete o modifica output. Nessuna resume automatica: errore conserva
output preesistenti e rimuove solo staging proprio. Nessuna pulizia remota.
Test selezione/hash/manifest/limiti/permessi, regressione E2 e TLS sintetico.

### Esito E3b

16 controlli PASS host e16 ripetuti in container UID1000 readonly/networknone;
solo i mock shell usano tmpfs exec. E2 regressione14 PASS dopo estrazione
helper; E3a21 PASS e uploader24 PASS. TLS28 PASS sulla nuova immagine:
23 precedenti piu5 E3b (preflight, vero membro selezionato, overwrite,
assente e limite byte insufficiente). Runtime TLS conserva tmpfs noexec.
Nessun dump originale/private key montato nel processo fetch-member, solo
config, manifest di metadati, CA e output cifrato. GPG resta solo controllo
struttura busta via preflight esistente, non decifratura.

Log /tmp/napay-e3b-{unit,container,e2-final,e3a-final,upload,tls}.log.
Bash/diff/indice43 SIP corretti; ShellCheck assente. DB/Besu non rieseguiti
per questo delta: validazione scarico cifrato, non modifica a import/recovery.
Readme/runbook aggiornati. E3a ed E3b richiedono review separata da E1/E2;
tutto il delta dopo daf38a3 resta non committato. Nessun main/push/VPS/Contabo
modificato. Recovery GPG guidata, job opt-in e gate live ancora da implementare.

## Contratto E3c - decifratura offline limitata (2026-12-02)

Prima del codice: recover-file private-key full-primary-fingerprint ciphertext
SHA256-ciphertext max-plaintext-bytes output-directory output-name [passphrase-file].
File chiave/cifrato/passphrase privati, canonici e fuori repo, output privato.
Una sola chiave primaria segreta (max16MiB), impronta completa indipendente.
Passphrase prima riga del file opzionale privato (max4KiB), FD riaperto per
operazione; senza file solo chiavi non protette, mai prompt/fallback interattivo.
Nessun segreto in argv/env/log. Runtime esclusivamente network none; keyring
fresco temporaneo, no config utente, dirmngr/autoretrieve/import online spenti.

Hash ciphertext prima e dopo recovery, limite plaintext esplicito1..100GiB
via max-output GPG, timeout30m. Richiedere exit0, singola decryption completa,
DECRYPTION_KEY pinned e DECRYPTION_INFO con MDC/AEAD. Output non vuoto entro
limite, publish atomico no-overwrite solo dopo tutti i gate. Errori eliminano
staging plaintext e keyring propri, senza toccare sorgenti. Nessuna garanzia
di cancellazione forense: recovery su macchina fidata e storage/tmpfs adeguati.

Il tool certifica decifratura/integrita GPG, non gzip/tar/SQL o provenienza.
Manifest passa poi E3a con hash plaintext indipendente; archivi passano gate
formato/DB/Besu, mai streaming GPG verso importer. Test chiave pubblica/wrong
key/passphrase, integrita, limiti, atomicita, keyring/agent cleanup e GPG2.4.

### Esito E3c

24 controlli offline PASS su host GPG2.2.27;25 PASS in container UID1000,
readonly/noexec/networknone con GPG2.4.9 (caso AEAD aggiuntivo). Verificati
byte gzip originali, protetta/non protetta, passphrase errata/mancante,
subkey pinned al primary, keyring ambientale non usato, bundle/public key
rifiutati, fingerprint/hash errati, cifrato troncato con hash noto, limiti
canonici e di espansione OpenPGP, permessi/link/output e cleanup.

TLS31 PASS:28 precedenti piu3 E3c (recovery manifest+E3a da ricevuta,
recovery membro gzip byte-identico, rifiuto cifrato danneggiato). Chiave
privata montata SOLO nei container recovery network none, mai client S3.
Nessun importer o estrazione archivio eseguito. DB/Besu non rieseguiti per
questo delta: confronto byte-per-byte, non prova dei gate applicativi reali.

Immagine locale napay/backup-offsite:e3c-test:
sha256:a688d8c19d2486b6d4d6bab6fe010b184acd9dfe36c8ee3d32e4c91bcf0366c6.
Log /tmp/napay-e3c-unit-final.log, /tmp/napay-e3c-container-confirmed.log,
/tmp/napay-e3c-tls.log. Bash/diff/indice43 SIP corretti; ShellCheck assente.
README/runbook aggiornati. Cleanup non equivale a cancellazione forense;
limite GPG non limita l'espansione futura di gzip/tar, da controllare a parte.

E3a/E3b/E3c pronti per review, delta ancora non committato dopo daf38a3.
Main/VPS/Contabo invariati, nessun job/timer/push. Successivi gate: formato e
restore operativi autorizzati, job opt-in, policy/provider/egress e attivazione.
