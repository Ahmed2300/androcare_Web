process.env.NODE_ENV = 'test';
const crypto = require('crypto');
const { computeFawaterakHash, isWebhookHashValid } = require('../payment_hash_utils');

describe('Fawaterak webhook hash validation', () => {
  const QUERY = 'InvoiceId=1107232&InvoiceKey=plCH0y1d6RX3UEN&PaymentMethod=Card';
  const sign = (secret) => crypto.createHmac('sha256', secret).update(QUERY).digest('hex');

  test('accepts hash signed with the API key (Fawaterak staging behavior)', () => {
    expect(isWebhookHashValid(sign('staging_api_key'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['FAWATERAK.2568', 'staging_api_key'])).toBe(true);
  });

  test('accepts hash signed with the vendor key', () => {
    expect(isWebhookHashValid(sign('FAWATERAK.2568'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['FAWATERAK.2568', 'staging_api_key'])).toBe(true);
  });

  test('strips "Bearer " prefix from API-key secrets before hashing', () => {
    expect(isWebhookHashValid(sign('staging_api_key'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['Bearer staging_api_key'])).toBe(true);
  });

  test('rejects a hash not signed with any configured secret', () => {
    expect(isWebhookHashValid(sign('attacker_key'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['FAWATERAK.2568', 'staging_api_key'])).toBe(false);
  });

  test('rejects missing/empty hashKey', () => {
    expect(isWebhookHashValid('', '1107232', 'plCH0y1d6RX3UEN', 'Card', ['x'])).toBe(false);
    expect(isWebhookHashValid(undefined, '1107232', 'plCH0y1d6RX3UEN', 'Card', ['x'])).toBe(false);
  });
});
