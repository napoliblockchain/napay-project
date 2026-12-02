# SIP-015 - Policy archiviazione repository non core

- Stato: COMPLETED
- Area: Governance
- Repo: `bolt, tokenpay, poawallet, packages, store-wallet`
- Branch target: `feature/v2-yii2-php83-docker`
- Segnalato: 2026-04-21

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto
Per ridurre dispersione sviluppo, servono regole chiare su quali repo restano attivi e quali vanno in archive.

## Proposta
Policy operativa:
- `poawallet` = ACTIVE (repo base wallet)
- `tokenpay` = ARCHIVED (2026-10-23: estrazione moduli conclusa, vedi SIP-014; sostituito da `poawallet`)
- `bolt` = ARCHIVE_NOW (freeze immediato, solo riferimento storico)
- `packages` = DISMISSIONE (eliminare accoppiamento submodule filesystem; librerie versionate via composer/npm - vedi SIP-007)
- `store-wallet` = DA_VALUTARE (vedi sezione sotto)

Regole archive:
- nessun nuovo sviluppo funzionale su repo marcati archive
- solo fix di emergenza sicurezza, se indispensabili
- README del repo archiviato deve indicare “archived” e repo attivo sostitutivo

## Criteri di accettazione
- Esiste mappa stato repo wallet con ownership chiara.
- `bolt` non riceve nuove feature task.
- `tokenpay` usato solo come sorgente import moduli verso `poawallet`.

## Impatto
- Riduzione branch attivi e complessita decisionale.
- Maggiore velocita su roadmap wallet v2.

## Note implementative
Archive fisico (spostamento cartella o remote archiving) viene fatto solo dopo:
1. estrazione moduli utili da `tokenpay` conclusa,
2. smoke test wallet su `poawallet` verde.

`packages` dismesso dopo che ogni repo che lo consuma ha migrato le dipendenze a versionate (vedi SIP-007).

## Valutazione store-wallet vs poawallet

**Domanda aperta**: poawallet puo sostituire store-wallet o serve una versione dedicata merchant/business?

Scenari possibili:

### A - Wallet unico (poawallet rimpiazza store-wallet)

- Pro: una sola codebase, manutenzione centralizzata, feature wallet sempre allineate.
- Contro: serve supporto multi-tenant o multi-profilo dentro poawallet (es. ruolo merchant vs citizen).
- Quando ha senso: se store-wallet e solo un sottoinsieme di funzionalita di poawallet.

### B - Wallet separati (client vs business)

- Pro: UX e permessi separati per caso d'uso, release cycle indipendente.
- Contro: duplicazione codice, divergenza wallet, doppia manutenzione.
- Quando ha senso: se store-wallet ha logica business specifica (es. POS, split payment, riconciliazione) non riconducibile al wallet cittadino.

### C - poawallet con modulo merchant

- Pro: codebase unica, feature merchant come modulo opzionale (es. `/store` prefix route).
- Contro: richiede RBAC ben strutturato e layout/UX biforcata.
- Quando ha senso: se la differenza e solo di UI e permessi, non di dominio.

### Impatto da valutare prima di decidere

- Quali funzionalita ha store-wallet che poawallet non ha? (esaminare `store-wallet/` vs `poawallet/`)
- Il flow POS presuppone un wallet merchant separato o puo essere il wallet principale?
- Come napay (backoffice) aggancia il wallet del merchant? Via API? Via DB condiviso?

Decisione rimandata a dopo Step 1.4, quando poawallet e piu stabile. Aprire valutazione come SIP separata se l'analisi e complessa.

## Verifica repository
- `/var/www/napay-project/sip/SIP-013-selezione-base-wallet-eth-poa.md`
- `/var/www/napay-project/sip/SIP-014-piano-unificazione-poawallet-tokenpay.md`
- `/var/www/napay-project/bolt`
- `/var/www/napay-project/poawallet`
- `/var/www/napay-project/tokenpay`

## Esecuzione (2026-11-26)
- Archiviati su GitHub dall'utente: `tokenpay`, `bolt`, `napay2`, `ttsnodes`, `store-wallet`.
- `napay-docs` reso privato (conteneva chiavi della chain v1, dismessa).
- `ttstoken` lasciato pubblico. `packages`: da archiviare (nessun uso nella v2); i submodule
  puntano a repository personali `jambtc/*` e a `nigrosimone/CodiceFiscale` (di terzi).


## Riconciliazione con develop - 2026-11-26

Policy e archiviazione Bolt/Tokenpay/store-wallet confermate. Packages indicato da archiviare dopo verifica consumatori; non assegnare porting a repo archiviati.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.
