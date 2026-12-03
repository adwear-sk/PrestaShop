// The stack's own maildev (REST API), so every mail in it came from this run.
const base = process.env.E2E_MAILDEV_URL ?? 'http://maildev:1080';

export type Mail = {
  id: string;
  subject: string;
  to: { address: string; name?: string }[];
  html?: string;
  text?: string;
  attachments?: { fileName: string; contentType: string }[];
};

export async function mails(): Promise<Mail[]> {
  const res = await fetch(`${base}/email`);
  if (!res.ok) throw new Error(`maildev /email: HTTP ${res.status}`);
  return (await res.json()) as Mail[];
}

export async function clearMails(): Promise<void> {
  const res = await fetch(`${base}/email/all`, { method: 'DELETE' });
  if (!res.ok) throw new Error(`maildev DELETE /email/all: HTTP ${res.status}`);
}

export const sentTo = (address: string) => (m: Mail) => m.to.some((t) => t.address.toLowerCase() === address.toLowerCase());

/** Polls until at least `count` mails match; returns them. */
export async function waitForMails(match: (m: Mail) => boolean, count: number, timeoutMs = 20_000): Promise<Mail[]> {
  const until = Date.now() + timeoutMs;
  let hits: Mail[] = [];
  while (Date.now() < until) {
    hits = (await mails()).filter(match);
    if (hits.length >= count) return hits;
    await new Promise((r) => setTimeout(r, 500));
  }
  throw new Error(`expected ${count} matching mails within ${timeoutMs} ms, got: ${hits.map((m) => m.subject).join(' | ') || 'none'}`);
}
