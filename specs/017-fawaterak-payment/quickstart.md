# Quickstart Guide: Fawaterak Payment Integration

This quickstart guide helps you run and test the Fawaterak payment integration locally.

## 1. Setup Backend Environment Variables
Ensure `functions/.env` contains the staging credentials:
```bash
FAWATERAK_API_KEY=734b3044adcb740b789a55ca43d9342fb5cd62bad040639ae3
```

## 2. Deploy or Serve Functions Locally
To run functions locally using the Firebase emulator:
```bash
cd functions
npm run serve
```

## 3. Verify Payment Redirection
1. Start the Flutter app and navigate to booking.
2. Select a doctor, date, and slot. Click "Confirm Booking".
3. Verify that the app invokes `initiateFawaterkPayment` and redirects you to the Fawaterak hosted checkout page.
4. Complete the checkout using test card details.

## 4. Trigger Webhook Locally for Testing
You can mock the webhook payload using curl/Postman to trigger the status update:
```bash
curl -X POST http://localhost:5001/elajtech-fc804/europe-west1/fawaterkWebhook \
  -H "Content-Type: application/json" \
  -d '{
    "hashKey": "MOCKED_HASH_FOR_TESTING",
    "invoice_id": 123456,
    "invoice_key": "MOCKED_KEY",
    "invoice_status": "paid",
    "pay_load": "{\"appointmentId\":\"TEST_APPOINTMENT_ID\"}"
  }'
```
*Note: Set the environment variable `FUNCTIONS_EMULATOR=true` or similar to bypass hash key verification in emulator mode.*
