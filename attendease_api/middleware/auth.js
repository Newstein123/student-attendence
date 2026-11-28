// middleware/auth.js - requireAuth
// Reads "Authorization: Bearer <token>", verifies it and sets
// req.teacher = { id, email, name }. Responds 401 if missing/invalid/expired.
const { verifyToken } = require('../utils/security');

function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  const [scheme, token] = header.split(' ');

  if (scheme !== 'Bearer' || !token) {
    return res.status(401).json({ message: 'Missing or invalid Authorization header' });
  }

  // verifyToken throws only if TOKEN_SECRET is missing -> central error handler -> 500
  const payload = verifyToken(token.trim());
  if (!payload || !payload.id) {
    return res.status(401).json({ message: 'Invalid or expired token' });
  }

  req.teacher = { id: payload.id, email: payload.email, name: payload.name };
  next();
}

module.exports = requireAuth;
