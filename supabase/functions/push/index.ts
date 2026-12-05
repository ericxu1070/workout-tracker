import { handle } from "./push.ts";

Deno.serve((req) =>
  handle(req, {
    secret: Deno.env.get("PUSH_SECRET"),
    supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
    serviceKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    serviceAccount: Deno.env.get("FCM_SERVICE_ACCOUNT"),
    fcmUrl: Deno.env.get("FCM_URL") ?? "https://fcm.googleapis.com",
  })
);
