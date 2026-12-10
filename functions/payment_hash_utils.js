const crypto = require('crypto');

/**
 * Fawaterak signs the webhook with HMAC-SHA256 over
 * "InvoiceId=..&InvoiceKey=..&PaymentMethod=..". Staging signs with the API
 * key while live accounts sign with the vendor key — we accept either.
 */
const clean = (s) => (s === null || s === undefined ? '' : s.toString().trim());

function computeFawaterakHash(secret, invoiceId, invoiceKey, paymentMethod) {
  const queryParam = `InvoiceId=${clean(invoiceId)}&InvoiceKey=${clean(invoiceKey)}&PaymentMethod=${clean(paymentMethod)}`;
  return crypto.createHmac('sha256', clean(secret).replace(/^Bearer /, '')).update(queryParam).digest('hex');
}

function isWebhookHashValid(hashKey, invoiceId, invoiceKey, paymentMethod, secrets) {
  const received = clean(hashKey).toLowerCase();
  if (!received) return false;
  return (secrets || []).filter(Boolean).some(
    (secret) => computeFawaterakHash(secret, invoiceId, invoiceKey, paymentMethod).toLowerCase() === received
  );
}

module.exports = { computeFawaterakHash, isWebhookHashValid };
