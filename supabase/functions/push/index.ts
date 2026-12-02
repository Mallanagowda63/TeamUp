// Sends push notifications through Firebase. Called only by the database (see push.sql).
// Secrets to set in Supabase: PUSH_SECRET and FIREBASE_SERVICE_ACCOUNT (the whole JSON file).
import { JWT } from 'npm:google-auth-library@^10';

Deno.serve(async (req) => {
  const secret = Deno.env.get('PUSH_SECRET');
  if (!secret || req.headers.get('x-push-secret') !== secret) {
    return new Response('Not allowed', { status: 401 });
  }

  const { tokens, title, body } = await req.json();
  const account = JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT')!);
  const google = new JWT({
    email: account.client_email,
    key: account.private_key,
    scopes: ['https://www.googleapis.com/auth/firebase.messaging'],
  });
  const { access_token } = await google.authorize();

  const results = await Promise.all(
    tokens.map(async (token: string) => {
      const res = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${access_token}` },
        body: JSON.stringify({
          message: { token, notification: { title, body }, android: { priority: 'high' } },
        }),
      });
      if (!res.ok) console.error('FCM error', res.status, await res.text());
      return res.status;
    }),
  );
  return Response.json(results);
});
