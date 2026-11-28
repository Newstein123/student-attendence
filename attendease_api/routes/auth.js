// routes/auth.js - mounted at /api/auth
//
// POST /api/auth/register  { name, email, password }  -> 201 Teacher | 400 | 409
// POST /api/auth/login     { email, password }        -> 200 { token, teacher } | 400 | 401
// GET  /api/auth/me        (Bearer token)             -> 200 Teacher | 401
//
// A Teacher object never contains password_hash.
const express = require('express');
const db = require('../db');
const requireAuth = require('../middleware/auth');
const { hashPassword, verifyPassword, signToken } = require('../utils/security');
const { clean } = require('../utils/validate');

const router = express.Router();

// ---- POST /api/auth/register ----
router.post('/register', async (req, res) => {
  const body = req.body || {};
  const name = clean(body.name);
  const email = clean(body.email).toLowerCase();
  const password = typeof body.password === 'string' ? body.password : '';

  if (!name || !email || !password) {
    return res.status(400).json({ message: 'name, email and password are required' });
  }
  if (name.length > 100) return res.status(400).json({ message: 'name must be at most 100 characters' });
  if (!email.includes('@') || email.length > 150) {
    return res.status(400).json({ message: 'email must be a valid email address (max 150 characters)' });
  }
  if (password.length < 6) return res.status(400).json({ message: 'password must be at least 6 characters' });

  const passwordHash = await hashPassword(password);
  // A duplicate email raises ER_DUP_ENTRY -> 409 in the central error handler.
  const [result] = await db.query(
    'INSERT INTO teachers (name, email, password_hash) VALUES (?, ?, ?)',
    [name, email, passwordHash]
  );

  const [rows] = await db.query('SELECT id, name, email, created_at FROM teachers WHERE id = ?', [result.insertId]);
  res.status(201).json(rows[0]);
});

// ---- POST /api/auth/login ----
router.post('/login', async (req, res) => {
  const body = req.body || {};
  const email = clean(body.email).toLowerCase();
  const password = typeof body.password === 'string' ? body.password : '';

  if (!email || !password) {
    return res.status(400).json({ message: 'email and password are required' });
  }

  const [rows] = await db.query(
    'SELECT id, name, email, created_at, password_hash FROM teachers WHERE email = ?',
    [email]
  );
  const teacher = rows[0];

  // Same message for "unknown email" and "wrong password" so attackers can't tell which.
  if (!teacher || !(await verifyPassword(password, teacher.password_hash))) {
    return res.status(401).json({ message: 'Invalid email or password' });
  }

  delete teacher.password_hash;
  const token = signToken({ id: teacher.id, email: teacher.email, name: teacher.name });
  res.json({ token, teacher });
});

// ---- GET /api/auth/me ----
router.get('/me', requireAuth, async (req, res) => {
  const [rows] = await db.query('SELECT id, name, email, created_at FROM teachers WHERE id = ?', [req.teacher.id]);
  if (rows.length === 0) {
    // Token was valid but the teacher no longer exists
    return res.status(401).json({ message: 'Invalid or expired token' });
  }
  res.json(rows[0]);
});

module.exports = router;
