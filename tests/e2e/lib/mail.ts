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

/** Polls until a mail matches; returns it or throws with the subjects seen. */
export async function waitForMail(match: (m: Mail) => boolean, timeoutMs = 20_000): Promise<Mail> {
  const until = Date.now() + timeoutMs;
  let seen: Mail[] = [];
  while (Date.now() < until) {
    seen = await mails();
    const hit = seen.find(match);
    if (hit) return hit;
    await new Promise((r) => setTimeout(r, 500));
  }
  throw new Error(`no matching mail within ${timeoutMs} ms; got: ${seen.map((m) => m.subject).join(' | ') || 'none'}`);
}

export const sentTo = (address: string) => (m: Mail) => m.to.some((t) => t.address.toLowerCase() === address.toLowerCase());
