import 'dotenv/config';
import Fastify from 'fastify';
import pg from 'pg';
import admin from 'firebase-admin';

const db = new pg.Pool({ connectionString: process.env.DATABASE_URL });
admin.initializeApp({ credential: admin.credential.applicationDefault() });

const app = Fastify({ logger: true });

app.get('/health', async () => ({ ok: true }));

// Phone registers its push token on app start.
app.post('/v1/devices', {
  schema: {
    body: {
      type: 'object',
      required: ['token'],
      properties: {
        token: { type: 'string', minLength: 20, maxLength: 4096 },
        platform: { type: 'string', maxLength: 20 },
        userId: { type: 'string', maxLength: 128 },
      },
    },
  },
}, async (req) => {
  const { token, platform = 'android', userId = null } = req.body;
  await db.query(
    `INSERT INTO devices (token, platform, user_id) VALUES ($1, $2, $3)
     ON CONFLICT (token) DO UPDATE SET platform = EXCLUDED.platform,
       user_id = COALESCE(EXCLUDED.user_id, devices.user_id), last_seen = now()`,
    [token, platform, userId],
  );
  return { ok: true };
});

// Send a push. type: "popup" (card over the screen when the app is open) or "heads_up".
// Target one token, one user, or every device ("all": true).
app.post('/v1/push', {
  schema: {
    body: {
      type: 'object',
      required: ['title'],
      properties: {
        title: { type: 'string', maxLength: 120 },
        body: { type: 'string', maxLength: 1000 },
        type: { type: 'string', enum: ['popup', 'heads_up'] },
        token: { type: 'string' },
        userId: { type: 'string' },
        all: { type: 'boolean' },
      },
    },
  },
}, async (req, reply) => {
  if (!process.env.ADMIN_KEY || req.headers['x-admin-key'] !== process.env.ADMIN_KEY) {
    return reply.code(401).send({ error: 'unauthorized' });
  }
  const { title, body = '', type = 'popup', token, userId, all } = req.body;

  let tokens = [];
  if (token) tokens = [token];
  else if (userId) tokens = (await db.query('SELECT token FROM devices WHERE user_id = $1', [userId])).rows.map((r) => r.token);
  else if (all) tokens = (await db.query('SELECT token FROM devices')).rows.map((r) => r.token);
  if (tokens.length === 0) return reply.code(400).send({ error: 'no target devices' });

  let sent = 0;
  const dead = [];
  for (let i = 0; i < tokens.length; i += 500) {
    const batch = tokens.slice(i, i + 500);
    const res = await admin.messaging().sendEachForMulticast({
      tokens: batch,
      notification: { title, body },
      data: { type, title, body },
      android: { priority: 'high', notification: { channelId: 'nia_alerts' } },
      apns: { payload: { aps: { sound: 'default' } } },
    });
    sent += res.successCount;
    res.responses.forEach((r, idx) => {
      const code = r.error?.code;
      if (code === 'messaging/registration-token-not-registered' || code === 'messaging/invalid-registration-token') {
        dead.push(batch[idx]);
      }
    });
  }
  if (dead.length) await db.query('DELETE FROM devices WHERE token = ANY($1)', [dead]);
  return { ok: true, sent, removed: dead.length };
});

const port = Number(process.env.PORT || 8787);
app.listen({ port, host: '127.0.0.1' }).catch((err) => {
  app.log.error(err);
  process.exit(1);
});
