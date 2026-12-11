const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: unknown) {
  return Response.json(body, { status, headers: cors });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: cors });
  }
  if (request.method !== "POST") return reply(405, { message: "Метод не поддерживается." });
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = request.headers.get("authorization");
  if (!url || !serviceKey) return reply(500, { message: "Сервис учётных записей не настроен." });
  if (!authorization?.startsWith("Bearer ")) return reply(401, { message: "Войдите в систему." });

  const staffHeaders = { apikey: serviceKey, authorization: `Bearer ${serviceKey}` };
  try {
    const identity = await fetch(`${url}/auth/v1/user`, {
      headers: { apikey: serviceKey, authorization },
    });
    if (!identity.ok) return reply(401, { message: "Войдите в систему." });
    const actor = await identity.json();
    const res = await fetch(`${url}/rest/v1/members?id=eq.${actor.id}&select=role`, {
      headers: { apikey: serviceKey, authorization },
    });
    if (!res.ok) return reply(500, { message: "Не удалось проверить роль." });
    const [member] = await res.json();
    if (member?.role !== "admin") return reply(403, { message: "Действие доступно администратору." });

    const input = await request.json().catch(() => null);
    if (!input || typeof input !== "object") return reply(422, { message: "Укажите данные пользователя." });
    if (input.action === "create") {
      const email = String(input.email ?? "").trim();
      const name = String(input.name ?? "").trim();
      const password = typeof input.password === "string" ? input.password : "";
      const errors: Record<string, string> = {};
      if (!/^\S+@\S+\.\S+$/.test(email)) errors.email = "Укажите корректный email.";
      if (name.length < 2 || name.length > 120) errors.name = "Введите от 2 до 120 символов.";
      if (password.length < 8) errors.password = "Введите минимум 8 символов.";
      if (Object.keys(errors).length) return reply(422, { message: "Проверьте поля.", errors });
      const result = await fetch(`${url}/auth/v1/admin/users`, {
        method: "POST",
        headers: { ...staffHeaders, "content-type": "application/json" },
        body: JSON.stringify({ email, password, email_confirm: true, user_metadata: { name } }),
      });
      if (result.ok) return reply(201, { ok: true });
      const problem = await result.json().catch(() => ({}));
      if (problem.error_code === "email_exists") {
        return reply(422, { message: "Адрес занят.", errors: { email: "Такой адрес уже зарегистрирован." } });
      }
      return reply(400, { message: "Не удалось создать пользователя." });
    }

    if (input.action === "delete") {
      const id = String(input.id ?? "");
      if (!/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(id)) {
        return reply(422, { message: "Некорректный идентификатор пользователя." });
      }
      if (id === actor.id) return reply(409, { message: "Свой аккаунт удалить нельзя." });
      const result = await fetch(`${url}/auth/v1/admin/users/${id}`, {
        method: "DELETE", headers: staffHeaders,
      });
      if (result.ok) return reply(200, { ok: true });
      return reply(result.status === 404 ? 404 : 400, { message: "Не удалось удалить пользователя." });
    }
    return reply(422, { message: "Неизвестная операция." });
  } catch {
    return reply(500, { message: "Сервис учётных записей недоступен." });
  }
});
