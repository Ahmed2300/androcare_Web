process.env.GCLOUD_PROJECT = 'elajtech-fc804';
process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';

const admin = require('firebase-admin');
const { getFirestore } = require('firebase-admin/firestore');

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = getFirestore(admin.app(), 'elajtech');

async function run() {
  console.log("Searching for appointments starting with 178152...");
  const snapshot = await db.collection('appointments').get();
  console.log(`Total appointments in DB: ${snapshot.size}`);
  let found = false;
  snapshot.forEach(doc => {
    if (doc.id.startsWith('178152')) {
      found = true;
      console.log(`FOUND ID: ${doc.id}`);
      console.log(JSON.stringify(doc.data(), null, 2));
    }
  });
  if (!found) {
    console.log("No appointments starting with 178152 found.");
  }
}

run().catch(console.error);
