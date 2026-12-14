# Napay — progetto v2

Repository di orchestrazione di Napay v2, la piattaforma di pagamenti in criptovaluta di Napoli Blockchain.

Contiene la composizione Docker dei servizi, il gateway, gli script di avvio, deploy e backup, i worker e i test di integrazione.
Le applicazioni hanno ciascuna il proprio repository:

- [napay](https://github.com/napoliblockchain/napay): backoffice per commercianti e soci
- [poawallet](https://github.com/napoliblockchain/poawallet): wallet PWA
- [pos](https://github.com/napoliblockchain/pos): punto vendita

## Avvio in locale

Le applicazioni vanno clonate dentro questa cartella, ognuna nella sua sottocartella (`napay/`, `poawallet/`, `pos/`).

```bash
cp .env.example .env
bash start-localhost.sh --check   # verifica i prerequisiti
bash start-localhost.sh
```

Lo stack risponde su `https://wallet.local` e `https://napay.local`. `stop-localhost.sh` ferma i servizi.
