// Probe only the synthetic chain created by the recovery drill.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { Contract, FetchRequest, JsonRpcProvider, Wallet, id, keccak256 } from 'ethers';

const chainId = 2118038;
const mode = process.env.PROBE_MODE;
const url = process.env.CHAIN_RPC_URL;
assert.ok(['seed', 'verify'].includes(mode));
assert.ok(['http://besu-source:8545', 'http://besu-restored:8545'].includes(url));
const request = new FetchRequest(url);
request.timeout = 5000;
const provider = new JsonRpcProvider(request, chainId, { staticNetwork: true, batchMaxCount: 1 });
provider.pollingInterval = 250;
const height = async () => Number(BigInt(await provider.send('eth_blockNumber', [])));
const pause = () => new Promise(resolve => setTimeout(resolve, 1000));
await provider.send('eth_chainId', []).then(value => assert.equal(BigInt(value), BigInt(chainId)));
const info = JSON.parse(readFileSync('/data/tts.json', 'utf8'));
const accounts = JSON.parse(readFileSync('/data/accounts.json', 'utf8'));
const signer = new Wallet(readFileSync('/data/key', 'utf8').trim(), provider);
assert.equal(signer.address.toLowerCase(), accounts.validator.toLowerCase());
const abi = [
  'function transfer(address,uint256) returns (bool)',
  'function balanceOf(address) view returns (uint256)',
  'function totalSupply() view returns (uint256)',
];
const token = new Contract(info.address, abi, signer);
const state = async () => ({
  code: keccak256(await provider.getCode(info.address)),
  supply: (await token.totalSupply()).toString(),
  sender: (await token.balanceOf(signer.address)).toString(),
  recipient: (await token.balanceOf('0x1111111111111111111111111111111111111111')).toString(),
});
if (mode === 'seed') {
  assert.notEqual(await provider.getCode(info.address), '0x');
  const tx = await token.transfer('0x1111111111111111111111111111111111111111', 123n, { type: 0, gasPrice: 0n });
  const receipt = await tx.wait(1, 30000);
  assert.equal(receipt.status, 1);
  const head = await height();
  const block = await provider.getBlock(head);
  const genesis = await provider.getBlock(0);
  const saved = { address: info.address, validator: signer.address, height: head, hash: block.hash,
    genesis: genesis.hash, tx: tx.hash, txBlock: receipt.blockNumber, txBlockHash: receipt.blockHash, state: await state() };
  writeFileSync('/evidence/expected.json', JSON.stringify(saved), { mode: 0o600 });
  console.log('PASS: synthetic TTS transfer mined and historical reference recorded');
} else {
  const saved = JSON.parse(readFileSync('/evidence/expected.json', 'utf8'));
  assert.equal(info.address, saved.address);
  assert.equal(signer.address, saved.validator);
  assert.equal((await provider.getBlock(0)).hash, saved.genesis);
  assert.equal((await provider.getBlock(saved.height)).hash, saved.hash);
  const receipt = await provider.getTransactionReceipt(saved.tx);
  assert.equal(receipt.status, 1);
  assert.equal(receipt.blockHash, saved.txBlockHash);
  const logs = await provider.getLogs({ address: info.address, fromBlock: saved.txBlock, toBlock: saved.txBlock,
    topics: [id('Transfer(address,address,uint256)')] });
  assert.ok(logs.some(log => log.transactionHash === saved.tx));
  assert.deepEqual(await state(), saved.state);
  console.log('PASS: restored genesis, historical block, receipt and TTS state match the source');
  const initial = Math.max(await height(), saved.height);
  let advanced = false;
  for (let attempt = 0; attempt < 30; attempt++) {
    await pause();
    if (await height() > initial) { advanced = true; break; }
  }
  assert.ok(advanced, 'restored validator did not produce new blocks');
  console.log('PASS: restored validator produces new blocks beyond the saved head');
  const tx = await token.transfer('0x1111111111111111111111111111111111111111', 1n, { type: 0, gasPrice: 0n });
  assert.equal((await tx.wait(1, 30000)).status, 1);
  const result = await provider.send('eth_call', [{ to: info.address, data: token.interface.encodeFunctionData('balanceOf', ['0x1111111111111111111111111111111111111111']) }, 'latest']);
  assert.equal(BigInt(result), BigInt(saved.state.recipient) + 1n);
  console.log('PASS: restored signing identity submits a new synthetic TTS transaction');
}
provider.destroy();
