// Runtime foundation only. Authentication, storage and legacy routing remain unavailable.
const headers = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store, max-age=0",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "no-referrer",
};

function json(request: Request, body: unknown, status: number, extra: Record<string, string> = {}): Response {
  return new Response(request.method === "HEAD" ? null : JSON.stringify(body), {
    status,
    headers: { ...headers, ...extra },
  });
}

const protectedRoutes: Readonly<Record<string, readonly string[]>> = {
  "/api/backoffice/v2/stores": ["GET"],
  "/api/backoffice/v2/sessions": ["POST", "DELETE"],
};

export default {
  fetch(request) {
    const path = new URL(request.url).pathname;
    if (path === "/healthz") {
      if (request.method !== "GET" && request.method !== "HEAD") {
        return json(request, { error: { code: "METHOD_NOT_ALLOWED" } }, 405, { Allow: "GET, HEAD" });
      }
      return json(request, { status: "ok", scope: "runtime-only" }, 200);
    }
    const methods = Object.hasOwn(protectedRoutes, path) ? protectedRoutes[path] : undefined;
    if (methods) {
      if (!methods.includes(request.method)) {
        return json(request, { error: { code: "METHOD_NOT_ALLOWED" } }, 405, { Allow: methods.join(", ") });
      }
      return json(request, { error: { code: "BACKOFFICE_NOT_READY" } }, 503);
    }
    return json(request, { error: { code: "NOT_FOUND" } }, 404);
  },
} satisfies ExportedHandler;
