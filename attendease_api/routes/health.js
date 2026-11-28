// routes/health.js - mounted at /api/health (public)
//
// GET /api/health
//   200 { status: "ok", database: "connected" }  when a simple query works
//   503 { message: "Database unavailable" }      when the database cannot be reached
const express = require('express');
const db = require('../db');

const router = express.Router();

router.get('/', async (req, res) => {
  try {
    await db.query('SELECT 1');
    res.json({ status: 'ok', database: 'connected' });
  } catch (err) {
    console.error('Health check failed:', err.message);
    res.status(503).json({ message: 'Database unavailable' });
  }
});

module.exports = router;
