const admin = require('firebase-admin');
admin.initializeApp({ projectId: 'elajtech-fc804' });
const db = admin.firestore();
db.settings({ databaseId: 'elajtech' });

async function run() {
  const snapshot = await db.collectionGroup('packages').where('status', '==', 'PENDING').get();
  console.log('Found', snapshot.size, 'pending packages');
  for (const doc of snapshot.docs) {
    await doc.ref.update({ status: 'ACTIVE' });
    console.log('Updated', doc.id);
  }
}

run().catch(console.error);
