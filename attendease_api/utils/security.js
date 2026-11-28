// utils/security.js - password hashing and login tokens using only Node's crypto.
//
// Passwords: scrypt with a random 16-byte salt -> stored as "scrypt$<saltHex>$<hashHex>"
// Tokens:    JWT-compatible HS256 token "header.payload.signature" (base64url),
//            signed with TOKEN_SECRET, valid for 7 days.
const crypto = require('crypto');

const KEY_LENGTH = 64;
const TOKEN_LIFETIME_SECONDS = 7 * 24 * 60 * 60; // 7 days

// ---------- Passwords ----------

function scryptAsync(password, salt) {
  return new Promise((resolve, reject) => {
    crypto.scrypt(password, salt, KEY_LENGTH, (err, key) => (err ? reject(err) : resolve(key)));
  });
}

async function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const hash = await scryptAsync(password, salt);
  return `scrypt$${salt.toString('hex')}$${hash.toString('hex')}`;
}

async function verifyPassword(password, stored) {
  if (typeof stored !== 'string') return false;
  const parts = stored.split('$');
  if (parts.length !== 3 || parts[0] !== 'scrypt') return false;

  const salt = Buffer.from(parts[1], 'hex');
  const expected = Buffer.from(parts[2], 'hex');
  if (salt.length === 0 || expected.length !== KEY_LENGTH) return false;

  const actual = await scryptAsync(password, salt);
  return crypto.timingSafeEqual(actual, expected);
}

// ---------- Tokens ----------

function getSecret() {
  const secret = process.env.TOKEN_SECRET;
  if (!secret) {
    // No default secret on purpose: a guessable secret would let anyone forge tokens.
    throw new Error('TOKEN_SECRET is not set. Add it to .env (local) or the Vercel environment variables.');
  }
  return secret;
}

function base64url(text) {
  return Buffer.from(text).toString('base64url');
}

function sign(data, secret) {
  return crypto.createHmac('sha256', secret).update(data).digest('base64url');
}

// payload: { id, email, name } -> returns a token string
function signToken(payload) {
  const secret = getSecret();
  const now = Math.floor(Date.now() / 1000);
  const header = base64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = base64url(JSON.stringify({ ...payload, iat: now, exp: now + TOKEN_LIFETIME_SECONDS }));
  return `${header}.${body}.${sign(`${header}.${body}`, secret)}`;
}

// Returns the payload if the token is valid and not expired, otherwise null.
// (Throws only if TOKEN_SECRET is missing - that is a server problem -> 500.)
function verifyToken(token) {
  const secret = getSecret();
  if (typeof token !== 'string') return null;

  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [header, body, signature] = parts;

  const expected = Buffer.from(sign(`${header}.${body}`, secret));
  const given = Buffer.from(signature);
  // timingSafeEqual needs equal lengths, so check that first
  if (given.length !== expected.length || !crypto.timingSafeEqual(given, expected)) return null;

  let payload;
  try {
    payload = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
  } catch {
    return null;
  }
  if (!payload || typeof payload.exp !== 'number') return null;
  if (payload.exp <= Math.floor(Date.now() / 1000)) return null; // expired
  return payload;
}

module.exports = { hashPassword, verifyPassword, signToken, verifyToken };
