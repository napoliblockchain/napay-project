# SIP-038 - Catalogo e runbook di recupero

## Stato e confini

Procedura preparatoria, non autorizzazione di intervento produzione.
C1 upload e drill D1/D2 approvati da CLA; catalogo locale E1 e download manifest E2 approvati da CLA il 2026-12-02.
Nessun timer, catalogo remoto o comando generico restore live implementato.
Le fixture ripristinano solo dati sintetici e non devono ricevere directory,
chiavi, credenziali o endpoint di produzione.

## 1. Scegliere evidenze, non il backup apparentemente piu recente

Conservare separatamente dall'host sorgente: impronta pubblica del destinatario,
identificativo set, manifest plaintext SHA256, contesto upload, hash manifest
cifrato, bucket/prefix/endpoint approvati e versioni/image ID dei servizi.
Nessuna password o chiave privata in ticket, chat, shell history o repository.
La custodia offline della chiave privata e l'accesso di recupero allo storage
sono prerequisiti; perdere entrambe le evidenze e lo stato richiede inventario
remoto manuale supervisionato, non ricostruzione dei nomi per tentativi.

Catalogo locale offline:

```sh
bash docker/backup-offsite/catalog-state.sh /absolute/private/upload-state
```

Il percorso deve essere canonico, esterno al repo, senza symlink, proprietario
corrente e mode0700. La lettura non richiede chiave privata o config S3. TSV
su stdout solo dopo validazione completa: context, source_sha256,
manifest_sha256, archives, status. Redirigere eventuale report in directory
privata, con umask077; anche nomi/hash/numero archivi sono metadati riservati.

- prepared: cache manifest presente, nessuna ricevuta di completamento.
- historical_complete: ricevuta locale coerente, NON presenza remota attuale.
- archives=-: conteggio non attestato da una ricevuta, non zero archivi.
- Staging .preparing.* non pubblicato escluso; non cancellarlo automaticamente.
- Ordine lessicografico, NON cronologico; nessuna data dedotta da mtime.
- Contesti distinti con source_sha256 uguale possono derivare da rotazione
  config/credenziali. Non deduplicare cancellando manifest o ricevute.

Il catalogo controlla hash cache e formato ricevuta, non firma del produttore,
identita crittografica del contesto, integrita GPG decifrata o stato remoto.
Rifiuta input corrotto, symlink, file pubblici e lock uploader occupato.
Non aggirare il lock modificando/rinominando la directory di stato.

## 2. Autorizzare ambiente di recupero

Prima di download/decifratura: nominare operatore, target, finestra, obiettivo
RPO/RTO e piano ritorno. Usare macchina fidata con spazio sufficiente per
cifrati, plaintext e DB estratto. Volumi privati/cifrati e accesso ristretto.
La chiave privata NON va montata nel container uploader o in un processo con
accesso S3: separare download con credenziali read-only e recovery offline.
Niente TLS disabilitato, redirect arbitrari o egress verso endpoint non approvati.

Usare versioni/image ID registrati nel backup. Cambiare versione durante un
restore e una migrazione separata, non una scorciatoia di recupero.
Non fermare o modificare sorgenti/validatori reali senza autorizzazione distinta.

## 3. Recuperare manifest e membri

E2 approvato scarica il solo manifest cifrato; E3b in review aggiunge
il download di membri selezionati, non una CLI di restore completa. Non copiare le funzioni fixture come comando live. Un operatore
storage autorizzato deve recuperare esattamente il manifest identificato nelle
evidenze: `<manifest_sha256>-manifest.sha256.gpg` nel bucket/prefix concordato.
Registrare esito e dimensione, senza signed URL o credenziali nei log.

Verificare SHA256 del cifrato rispetto a evidenza indipendente. Decifrare solo
su macchina recovery: GPG puo emettere plaintext prima di rilevare un errore,
quindi scrivere in temporaneo privato e pubblicare soltanto con exit0 e
validazione formato. Non inviare direttamente `gpg --decrypt` a SQL/tar.

Validare manifest prima di usarlo per nomi/percorso: 1-16 righe, SHA256 hex64,
due spazi, basename ASCII ammesso, suffisso .gpg, niente duplicati/percorso.
Per ogni riga recuperare `<sha256>-<basename>` dallo stesso prefix; verificare
hash prima della decifratura. Hash e cifratura non dimostrano provenienza se
l'attaccante controlla anche le evidenze: non considerare il set firmato.

Decifrare ciascun membro in temporaneo privato; verificare exit GPG e formato
compressione prima della pubblicazione atomica. Qualunque errore interrompe
il recupero, senza importare plaintext parziale o sostituire dati esistenti.

## 4. Gate MySQL

Target nuovo/vuoto, rete isolata, stesso image ID compatibile, scheduler eventi
OFF durante il collaudo. Nessun puntamento all'istanza applicativa in uso.
Riutilizzare helper Napay `docker/mysql-tools.sh restore` con il suo contratto
`--confirm-empty-target`, non import senza guard. Credenziali tramite file
privato, non argv/env/log. Un dump puo contenere routine/eventi/trigger:
trattarlo come codice sensibile, non contenuto innocuo.

Confrontare migration, righe e dati significativi, precisione decimali, FK,
view, trigger, routine ed eventi. Verificare persistenza al restart del target.
Per dataset reale servono ulteriori controlli tenant, ruoli e contabilita:
il drill sintetico non li certifica. Nessuno switch dell'app prima del via
libera e dell'evidenza del collaudo.

## 5. Gate Besu

Backup fisico ottenuto a nodo fermo e arresto pulito; nessuna garanzia per
copia DB attivo. Directory target nuova/vuota. Controllare nomi e tipi prima
di estrarre: solo file regolari/directory, no traversal/link/device; non
applicare owner dell'archivio e non sovrascrivere file esistenti.

Controllare genesis, chain ID, identita, metadata contratto e image ID da
riferimenti fidati. Non stampare node/faucet key. La fixture D2 include un
faucet sintetico: non e un requisito di custodia delle chiavi produzione.
MAI avviare due copie della stessa identita validatore. Nel recovery reale
servono verifica stato degli altri nodi, consenso/quorum e decisione esplicita
sull'isolamento del sorgente prima dell'avvio del target.

Verificare blocchi/hash storici, ricevute/log, bytecode e stato contratto,
poi avanzamento nuovi blocchi. Una transazione reale di prova richiede
approvazione distinta: la firma/transazione D2 e soltanto sintetica.

## 6. Chiusura e ritorno

Registrare set/contesto selezionato, hash, versioni, tempi, esiti e scostamenti;
nessun contenuto DB, chiave o credenziale. Conservare sorgente e backup fino
a chiusura del collaudo e autorizzazione di retention. In caso di errore:
nessuno switch DNS/app, nessun restore sopra il precedente, nessun clone
validatore attivo. Cleanup solo risorse recovery identificate e autorizzate.

Residui prima dell'uso operativo completo: inventario/download remoto a
privilegio read-only, evidenze di origine/set, prova policy Contabo, custodia
chiavi, recovery dei dataset reali in ambiente isolato e piano failover.
Job opt-in e attivazione live richiedono gate separati.

## Strumento E2: download del solo manifest cifrato

E2 aggiunge fetch-manifest al container tools, non una CLI di restore completa.
Review CLA completata il 2026-12-02; prima di uso live restano i gate
Contabo/egress gia indicati sopra.

```sh
fetch-manifest --check /inputs/recovery.env CIPHERTEXT_SHA256 /download /inputs/ca.crt
fetch-manifest /inputs/recovery.env CIPHERTEXT_SHA256 /download /inputs/ca.crt
```

Eseguire dentro container con config/CA readonly, output privato persistente,
nessuna chiave privata e credenziali read-only se supportate dal provider.
CA facoltativa, verifica TLS obbligatoria. Preflight con network none. Usare
hash da evidenza indipendente: il tool non inventaria bucket ne sceglie latest.
Accetta soltanto manifest cifrati <=64KiB, confronta SHA e struttura OpenPGP,
pubblica senza overwrite. Non garantisce integrita decifrata o provenienza.
Se il target esiste, fermarsi e verificarlo offline: non cancellarlo come
passaggio automatico per far ripartire il comando. Nessun plaintext/import.

Il client comune impone endpoint/config approvati, ma il confinamento egress
inclusi redirect richiede controllo di rete: non scambiare l'allowlist del
parametro endpoint per una prova di isolamento rete produzione.

## Gate E3a: validazione del manifest gia decifrato

Strumento E3a in review, senza automatismo di decifratura o import:

```sh
verify-manifest /inputs/manifest.sha256 EXPECTED_PLAINTEXT_SHA256
```

Argomenti al dispatcher container tools, rete none, input privato readonly.
Hash plaintext atteso da evidenza indipendente source_sha256: non passare
semplicemente l'hash appena calcolato sul file scaricato/non fidato.
Il file deve provenire da una decifratura GPG riuscita e pubblicata soltanto
dopo exit0. E3a verifica hash, snapshot <=64KiB, grammatica canonica e1-16
voci uniche, poi emette report TSV; nessuna uscita parziale su errore.
NUL/CRLF, percorsi arbitrari e newline finale assente sono respinti.

Proteggere il report (contiene metadati riservati); non eseguirlo come shell.
I nomi oggetto nel report sono basename sicuri, non URL da seguire. La loro
validita sintattica non prova disponibilita o autenticita remota. Download
membri (E3b), recovery GPG guidata e restore restano passaggi distinti;
E3b recupera soltanto cifrato.

## Gate E3b: recupero di un membro cifrato selezionato

E3b in review. Argomenti al dispatcher tools:

```sh
fetch-member --check /inputs/recovery.env /inputs/manifest.sha256 EXPECTED_PLAINTEXT_SHA256 data.sql.gz.gpg 1073741824 /download /inputs/ca.crt
fetch-member /inputs/recovery.env /inputs/manifest.sha256 EXPECTED_PLAINTEXT_SHA256 data.sql.gz.gpg 1073741824 /download /inputs/ca.crt
```

Il limite di esempio e1GiB, non una dimensione misurata dal manifest. Scegliere
limite esplicito in byte (1..100GiB), spazio target e finestra autorizzati.
Il manifest C1 non contiene dimensioni. Durata massima30m, timeout inattivita
30s. Fallimento non avvia resume e pulisce solo il proprio staging; prima
di ritentare verificare eventuali output gia esistenti, senza cancellarli
come procedura automatica.

Usare manifest gia decifrato offline, hash plaintext indipendente e recovery
config read-only; montare manifest/config/CA readonly, output privato writable,
nessuna chiave privata o dump plaintext. Preflight con network none. Scarico
reale solo con egress/TLS/policy approvati. Selezione limitata a una voce di
manifest E3a valido, output <sha256>-<membro>. Il comando controlla dimensione,
SHA e struttura busta prima di pubblicare senza overwrite. Non decifra,
non estrae e non importa: GPG guidato e gate DB/Besu restano distinti.

## Gate E3c: decifratura offline guidata

E3c in review. Su macchina recovery fidata, container network none e senza
config S3, argomenti al dispatcher:

```sh
recover-file /inputs/private.gpg FULL_PRIMARY_FINGERPRINT /inputs/cipher.gpg CIPHERTEXT_SHA256 65536 /recovered manifest.sha256 /inputs/passphrase
```

Esempio per manifest, limite64KiB. Per archivi scegliere limite byte esplicito
adeguato; max100GiB, non una misura dell'espansione futura gzip/tar. Chiave,
cifrato e passphrase readonly, output privato writable, keyring temporaneo
su tmpfs. Chiave privata/passphrase MAI su uploader produzione, S3, Git,
chat o .env. Impronta primaria e hash cifrato da evidenze indipendenti.

File passphrase opzionale solo per chiave non protetta; prima riga letta su
FD, nessun prompt e nessun segreto argv/env. Non conservarlo come config
permanente. Keyring isolato eliminato e agent terminato dopo la recovery;
nessuna garanzia di cancellazione forense da un disco non cifrato.

Output pubblicato solo dopo GPG exit0, singola decryption MDC/AEAD per chiave
pinned, limite plaintext e hash cifrato invariato. Il comando non certifica
formato gzip/tar/SQL, provenienza o idoneita a import. Eseguire poi E3a per
manifest; per archivi applicare gate formato/espansione/path e DB/Besu prima
di qualunque import. Non collegare output GPG direttamente al DB/tar.
