// Test-only spike. This entrypoint must never be routed or deployed as an auth API.
import { compare } from 'bcryptjs';

export default {
  async fetch(request) {
    const headers = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' };
    const reply = (result: string, status = 200) => Response.json({ result }, { status, headers });
    if (request.method !== 'POST' || new URL(request.url).pathname !== '/compare') return reply('not_found', 404);
    try {
      const reader = request.body?.getReader();
      if (!reader) return reply('invalid', 400);
      const chunks: Uint8Array[] = [];
      let size = 0;
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        size += value.byteLength;
        if (size > 4096) { await reader.cancel(); return reply('invalid', 413); }
        chunks.push(value);
      }
      const bytes = new Uint8Array(size);
      let offset = 0;
      for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
      const input: unknown = JSON.parse(new TextDecoder('utf-8', { fatal: true, ignoreBOM: false }).decode(bytes));
      if (input === null || typeof input !== 'object' || Array.isArray(input)) return reply('invalid');
      const { password, hash } = input as Record<string, unknown>;
      if (typeof password !== 'string' || password === '' || typeof hash !== 'string') return reply('invalid');
      if (!/^\$2[abxy]\$\d{2}\$[./A-Za-z0-9]{53}$/.test(hash)) return reply('invalid');
      // Only the measured Yii cost/variants are in scope. Never reduce cost or relabel hashes.
      if (!/^\$2[ay]\$13\$/.test(hash) || password.includes('\0') || new TextEncoder().encode(password).length > 1024) {
        return reply('unsupported');
      }
      return reply(await compare(password, hash) ? 'match' : 'mismatch');
    } catch {
      return reply('invalid', 400);
    }
  },
} satisfies ExportedHandler;
