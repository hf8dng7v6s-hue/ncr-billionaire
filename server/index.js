import express from 'express';
import pg from 'pg';
import crypto from 'node:crypto';
import { promisify } from 'node:util';
import path from 'node:path';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const app = express();
const { Pool } = pg;
const pool = process.env.DATABASE_URL ? new Pool({ connectionString: process.env.DATABASE_URL, ssl: process.env.NODE_ENV === 'production' ? { rejectUnauthorized: false } : undefined }) : null;
const scrypt = promisify(crypto.scrypt);
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../dist');
const secret = process.env.SESSION_SECRET;
const cookieName = 'ncr_session';

app.post('/api/v1/payments/webhook', express.raw({ type: 'application/json', limit: '256kb' }), async (req, res) => {
  try {
    const expected = crypto.createHmac('sha256', process.env.RAZORPAY_WEBHOOK_SECRET || '').update(req.body).digest('hex');
    const received = req.get('x-razorpay-signature') || '';
    if (!process.env.RAZORPAY_WEBHOOK_SECRET || received.length !== expected.length || !crypto.timingSafeEqual(Buffer.from(received), Buffer.from(expected))) return res.sendStatus(400);
    const event = JSON.parse(req.body.toString());
    if (event.event === 'payment.captured') {
      const orderId = event.payload?.payment?.entity?.order_id;
      const paymentId = event.payload?.payment?.entity?.id;
      if (orderId && paymentId && pool) await markPaid(orderId, paymentId);
    }
    res.sendStatus(200);
  } catch { res.sendStatus(400); }
});
app.use(express.json({ limit: '32kb' }));
app.use((req, res, next) => {
  res.set('X-Content-Type-Options', 'nosniff'); res.set('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.set('X-Frame-Options', 'DENY'); res.set('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
  if (process.env.APP_ORIGIN && req.get('origin') && req.get('origin') !== process.env.APP_ORIGIN) return res.status(403).json({ error: 'Origin not allowed' });
  next();
});
app.get('/api/health', async (_req, res) => {
  if (!pool) return res.status(503).json({ status: 'unavailable', reason: 'database_not_configured' });
  try { await pool.query('SELECT 1'); res.json({ status: 'ok' }); }
  catch { res.status(503).json({ status: 'unavailable', reason: 'database_unavailable' }); }
});
app.use('/api', (req, res, next) => {
  if (!pool) return res.status(503).json({ error: 'Membership services are not configured. Add DATABASE_URL to enable accounts.' });
  if (!secret || secret.length < 32) return res.status(503).json({ error: 'Session service is not configured.' });
  next();
});
function token(user) {
  const payload = Buffer.from(JSON.stringify({ sub: user.id, exp: Date.now() + 7 * 86400000 })).toString('base64url');
  return `${payload}.${crypto.createHmac('sha256', secret).update(payload).digest('base64url')}`;
}
function readToken(req) {
  const raw = (req.headers.cookie || '').split(';').map(x => x.trim()).find(x => x.startsWith(`${cookieName}=`))?.slice(cookieName.length + 1);
  if (!raw) return null;
  const [payload, sig] = decodeURIComponent(raw).split('.');
  if (!payload || !sig) return null;
  const expected = crypto.createHmac('sha256', secret).update(payload).digest();
  let got; try { got = Buffer.from(sig, 'base64url'); } catch { return null; }
  if (got.length !== expected.length || !crypto.timingSafeEqual(got, expected)) return null;
  try { const data = JSON.parse(Buffer.from(payload, 'base64url').toString()); return data.exp > Date.now() ? data.sub : null; } catch { return null; }
}
async function auth(req, res, next) {
  try {
    const id = readToken(req); if (!id) return res.status(401).json({ error: 'Please sign in to continue.' });
    const { rows } = await pool.query('SELECT id,email,full_name,city,bio,directory_opt_in,role,created_at FROM users WHERE id=$1', [id]);
    if (!rows[0]) return res.status(401).json({ error: 'Session expired.' }); req.user = rows[0]; next();
  } catch (e) { next(e); }
}
function admin(req, res, next) { if (req.user.role !== 'admin') return res.status(403).json({ error: 'Administrator access required.' }); next(); }
function sessionCookie(res, value, maxAge = 604800000) { res.cookie(cookieName, value, { httpOnly: true, secure: process.env.NODE_ENV === 'production', sameSite: 'lax', maxAge, path: '/' }); }
const cleanUser = u => ({ id:u.id,email:u.email,name:u.full_name,city:u.city,bio:u.bio,directoryOptIn:u.directory_opt_in,role:u.role,createdAt:u.created_at });
app.post('/api/v1/auth/register', async (req, res, next) => {
  try {
    const name = String(req.body.name || '').trim(), email = String(req.body.email || '').trim().toLowerCase(), password = String(req.body.password || ''), city = String(req.body.city || '').trim();
    if (name.length < 2 || name.length > 100 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || password.length < 10 || password.length > 200 || city.length > 100) return res.status(400).json({ error: 'Enter a valid name, email, city, and password of at least 10 characters.' });
    const salt = crypto.randomBytes(16).toString('hex'); const hash = (await scrypt(password, salt, 64)).toString('hex');
    const { rows } = await pool.query('INSERT INTO users(email,password_hash,full_name,city) VALUES($1,$2,$3,$4) RETURNING id,email,full_name,city,bio,directory_opt_in,role,created_at', [email, `${salt}:${hash}`, name, city]);
    sessionCookie(res, token(rows[0])); res.status(201).json({ user: cleanUser(rows[0]) });
  } catch (e) { if (e.code === '23505') return res.status(409).json({ error: 'An account with this email already exists.' }); next(e); }
});
app.post('/api/v1/auth/login', async (req, res, next) => {
  try {
    const email = String(req.body.email || '').trim().toLowerCase(), password = String(req.body.password || '');
    const { rows } = await pool.query('SELECT * FROM users WHERE email=$1', [email]); const u = rows[0];
    const [salt, hash] = (u?.password_hash || ':').split(':'); const check = await scrypt(password, salt, 64);
    const storedHash = Buffer.from(hash || '0'.repeat(128), 'hex');
    if (!crypto.timingSafeEqual(check, storedHash) || !u) return res.status(401).json({ error: 'Email or password is incorrect.' });
    sessionCookie(res, token(u)); res.json({ user: cleanUser(u) });
  } catch (e) { next(e); }
});
app.post('/api/v1/auth/logout', (req,res) => { sessionCookie(res, '', 0); res.sendStatus(204); });
app.get('/api/v1/me', auth, async (req,res,next) => { try { const { rows }=await pool.query('SELECT id,tier,status,created_at FROM memberships WHERE user_id=$1 ORDER BY created_at DESC LIMIT 1',[req.user.id]); res.json({ user:cleanUser(req.user),membership:rows[0]||null }); } catch(e){next(e);} });
app.patch('/api/v1/me', auth, async (req,res,next) => {
  try { const city=String(req.body.city||'').trim(),bio=String(req.body.bio||'').trim(),optIn=Boolean(req.body.directoryOptIn); if(city.length>100||bio.length>500)return res.status(400).json({error:'Profile fields exceed allowed length.'});
    const {rows}=await pool.query('UPDATE users SET city=$2,bio=$3,directory_opt_in=$4 WHERE id=$1 RETURNING id,email,full_name,city,bio,directory_opt_in,role,created_at',[req.user.id,city,bio,optIn]);res.json({user:cleanUser(rows[0])});
  } catch(e){next(e);} });
app.get('/api/v1/directory', async (_req,res,next) => { try { const {rows}=await pool.query("SELECT full_name,city,bio FROM users u WHERE directory_opt_in=true AND EXISTS(SELECT 1 FROM memberships m WHERE m.user_id=u.id AND m.status='verified') ORDER BY full_name LIMIT 100");res.json({members:rows.map(x=>({name:x.full_name,city:x.city,bio:x.bio}))}); } catch(e){next(e);} });
app.post('/api/v1/memberships/order', auth, async (req,res,next) => {
  try { const tier=String(req.body.tier||'').toUpperCase(), amount=tier==='GOLD'?2500000:tier==='PLATINUM'?10000000:0; if(!amount)return res.status(400).json({error:'Choose a valid membership tier.'});
    if(!process.env.RAZORPAY_KEY_ID||!process.env.RAZORPAY_KEY_SECRET)return res.status(503).json({error:'Payments are not configured yet. No payment has been taken.'});
    const client=await pool.connect(); try { await client.query('BEGIN'); const m=(await client.query('INSERT INTO memberships(user_id,tier,amount_paise) VALUES($1,$2,$3) RETURNING id',[req.user.id,tier,amount])).rows[0];
      const r=await fetch('https://api.razorpay.com/v1/orders',{method:'POST',headers:{Authorization:`Basic ${Buffer.from(`${process.env.RAZORPAY_KEY_ID}:${process.env.RAZORPAY_KEY_SECRET}`).toString('base64')}`,'Content-Type':'application/json'},body:JSON.stringify({amount,currency:'INR',receipt:m.id,notes:{membership_id:m.id,user_id:req.user.id}})});
      const order=await r.json(); if(!r.ok)throw new Error('Razorpay order could not be created.'); await client.query('INSERT INTO payment_orders(membership_id,razorpay_order_id,amount_paise) VALUES($1,$2,$3)',[m.id,order.id,amount]); await client.query('COMMIT');res.status(201).json({keyId:process.env.RAZORPAY_KEY_ID,orderId:order.id,amount,currency:'INR',membershipId:m.id});
    } catch(e){await client.query('ROLLBACK');throw e;} finally{client.release();}
  } catch(e){next(e);} });
async function markPaid(orderId,paymentId){await pool.query("UPDATE memberships SET status='paid_pending_review',payment_id=$2 WHERE id=(SELECT membership_id FROM payment_orders WHERE razorpay_order_id=$1) AND status='pending_payment'",[orderId,paymentId]);await pool.query("UPDATE payment_orders SET status='paid' WHERE razorpay_order_id=$1",[orderId]);}
app.post('/api/v1/payments/verify', auth, async (req,res,next) => {
  try { const {razorpay_order_id:orderId,razorpay_payment_id:paymentId,razorpay_signature:signature}=req.body; const {rows}=await pool.query("SELECT m.id,m.user_id FROM payment_orders p JOIN memberships m ON m.id=p.membership_id WHERE p.razorpay_order_id=$1",[orderId]); if(!rows[0]||rows[0].user_id!==req.user.id)return res.status(404).json({error:'Order not found.'});
    const expected=crypto.createHmac('sha256',process.env.RAZORPAY_KEY_SECRET||'').update(`${orderId}|${paymentId}`).digest('hex'); const a=Buffer.from(String(signature||'')),b=Buffer.from(expected); if(!process.env.RAZORPAY_KEY_SECRET||a.length!==b.length||!crypto.timingSafeEqual(a,b))return res.status(400).json({error:'Payment signature could not be verified.'});
    await markPaid(orderId,paymentId);res.json({status:'paid_pending_review',message:'Payment verified. Membership review is still pending.'});
  }catch(e){next(e);} });
app.get('/api/v1/admin/memberships',auth,admin,async(_req,res,next)=>{try{const{rows}=await pool.query("SELECT m.id,m.tier,m.amount_paise,m.status,m.created_at,u.full_name,u.email,u.city FROM memberships m JOIN users u ON u.id=m.user_id ORDER BY m.created_at DESC LIMIT 200");res.json({memberships:rows});}catch(e){next(e);}});
app.post('/api/v1/admin/memberships/:id/review',auth,admin,async(req,res,next)=>{try{const status=req.body.status;if(!['verified','rejected'].includes(status))return res.status(400).json({error:'Review status must be verified or rejected.'});const{rowCount}=await pool.query("UPDATE memberships SET status=$2,reviewed_at=now() WHERE id=$1 AND status='paid_pending_review'",[req.params.id,status]);if(!rowCount)return res.status(409).json({error:'Only paid memberships awaiting review can be reviewed.'});res.json({status});}catch(e){next(e);}});
app.use(express.static(root)); app.get('*',(req,res)=>res.sendFile(path.join(root,'index.html')));
app.use((err,_req,res,_next)=>{console.error('API request failed:',err.message);res.status(500).json({error:'Request could not be completed. Please try again.'});});
const port=Number(process.env.PORT||4173);
if (pool) {
  try {
    await pool.query(await readFile(new URL('./schema.sql', import.meta.url), 'utf8'));
  } catch (error) {
    console.error('Database schema initialization failed:', error.message);
    process.exit(1);
  }
}
app.listen(port,'0.0.0.0',()=>console.log(`NCR BILLIONAIRE API listening on ${port}`));
