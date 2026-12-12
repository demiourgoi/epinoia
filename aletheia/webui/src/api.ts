export type ChangeKind = "created" | "deleted" | "modified";

export interface FileView {
  path: string;
  kind: ChangeKind;
  changed: boolean;
}

export interface ReviewFile extends FileView {
  baseline: string | null;
  current: string | null;
  diff: string;
}

export interface ReviewPayload {
  url: string;
  files: ReviewFile[];
}

export type Paths = { paths: string[] };

async function jsonOrThrow<T>(response: Response): Promise<T> {
  if (!response.ok) {
    const body = (await response.json().catch(() => ({}))) as { error?: string };
    throw new Error(body.error ?? `HTTP ${response.status}`);
  }
  return (await response.json()) as T;
}

/** Every call carries the root session id: one server serves all sessions. */
function scoped(session: string, path: string): string {
  const query = `session=${encodeURIComponent(session)}`;
  return path.includes("?") ? `${path}&${query}` : `${path}?${query}`;
}

export function fetchReview(session: string): Promise<ReviewPayload> {
  return fetch(scoped(session, "/api/review")).then((r) => jsonOrThrow<ReviewPayload>(r));
}

export function removeFromBaseline(session: string, paths: string[]): Promise<Record<string, unknown>> {
  return request(scoped(session, "/api/baseline/files"), "DELETE", { paths });
}

export function rollback(session: string, paths: string[]): Promise<Record<string, unknown>> {
  return request(scoped(session, "/api/rollback"), "POST", { paths });
}

export function saveContent(
  session: string,
  path: string,
  content: string,
): Promise<Record<string, unknown>> {
  return request(scoped(session, "/api/content"), "POST", { path, content });
}

async function request(url: string, method: string, body: object): Promise<Record<string, unknown>> {
  const response = await fetch(url, {
    method,
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  return jsonOrThrow<Record<string, unknown>>(response);
}
