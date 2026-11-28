// db.js - MySQL connection pool (mysql2, promise API).
//
// DATABASE_URL example (TiDB Cloud "Node.js (mysql2)" string):
//   mysql://user:pass@host:4000/dbname?ssl={"rejectUnauthorized":true}
// mysql2 parses the `ssl={...}` query parameter itself (JSON.parse), so TLS is
// enabled for TiDB Cloud without extra code.
//
// dateStrings: true -> DATE columns come back as 'YYYY-MM-DD' and TIMESTAMP
// columns as 'YYYY-MM-DD HH:MM:SS' (plain strings, no timezone shifting).
const mysql = require('mysql2/promise');

let pool = null;

if (process.env.DATABASE_URL) {
  try {
    pool = mysql.createPool({
      uri: process.env.DATABASE_URL,
      dateStrings: true,
      waitForConnections: true,
      connectionLimit: 5,
      enableKeepAlive: true,
    });
  } catch (err) {
    console.error('Could not create database pool (check DATABASE_URL):', err.message);
  }
} else {
  console.error('DATABASE_URL is not set - database queries will fail.');
}

// If there is no pool we still export the same functions, but they reject.
// This way the server still starts and /api/health can answer 503.
function noDatabase() {
  return Promise.reject(new Error('Database is not configured (DATABASE_URL missing or invalid)'));
}

module.exports = {
  query: (sql, params) => (pool ? pool.query(sql, params) : noDatabase()),
  getConnection: () => (pool ? pool.getConnection() : noDatabase()),
};
