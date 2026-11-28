// utils/validate.js - small validation helpers shared by the routes.

const STATUSES = ['present', 'absent', 'late'];

// Trim a value if it is a string; anything else becomes '' (treated as "missing").
function clean(value) {
  return typeof value === 'string' ? value.trim() : '';
}

// Optional text: '' / null / undefined -> null, otherwise the trimmed string.
function cleanOptional(value) {
  if (value === undefined || value === null) return null;
  const text = String(value).trim();
  return text === '' ? null : text;
}

// Positive integer id (accepts 5 or "5"), otherwise null.
function parseId(value) {
  if (typeof value === 'number' && Number.isInteger(value) && value > 0 && value <= 2147483647) return value;
  if (typeof value === 'string' && /^[1-9]\d{0,9}$/.test(value.trim())) {
    const n = Number(value.trim());
    return n <= 2147483647 ? n : null;
  }
  return null;
}

// True only for real calendar dates in the form YYYY-MM-DD (2026-02-30 is false).
function isValidDate(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const [y, m, d] = value.split('-').map(Number);
  if (y < 1000 || m < 1 || m > 12 || d < 1) return false;
  const daysInMonth = new Date(Date.UTC(y, m, 0)).getUTCDate(); // day 0 of next month = last day
  return d <= daysInMonth;
}

// Returns the lowercase status if valid ("Present" -> "present"), otherwise null.
function normalizeStatus(value) {
  if (typeof value !== 'string') return null;
  const s = value.trim().toLowerCase();
  return STATUSES.includes(s) ? s : null;
}

function isValidStatus(value) {
  return normalizeStatus(value) !== null;
}

// Today's date (YYYY-MM-DD) in APP_TIMEZONE (default Asia/Bangkok).
function todayInTz() {
  const timeZone = process.env.APP_TIMEZONE || 'Asia/Bangkok';
  return new Intl.DateTimeFormat('en-CA', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
  }).format(new Date());
}

// Add (or subtract) days to a YYYY-MM-DD string using UTC, so local time never shifts the date.
function addDays(dateStr, days) {
  const [y, m, d] = dateStr.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d + days)).toISOString().slice(0, 10);
}

module.exports = {
  STATUSES, clean, cleanOptional, parseId, isValidDate, normalizeStatus, isValidStatus, todayInTz, addDays,
};
