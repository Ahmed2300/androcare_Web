const admin = require('firebase-admin');
admin.initializeApp({ projectId: 'elajtech-fc804' });
const db = admin.firestore();
db.settings({ databaseId: 'elajtech' });

async function fixPackages() {
  const snapshot = await db.collectionGroup('packages')
    .where('status', '==', 'PENDING')
    .get();

  console.log(`Found ${snapshot.size} PENDING packages.`);
  let count = 0;
  for (const doc of snapshot.docs) {
    const data = doc.data();
    if (data.paymentInvoiceId) {
       console.log(`Updating package ${doc.id} with invoice ${data.paymentInvoiceId}`);
       await doc.ref.update({
         status: 'ACTIVE',
         updatedAt: admin.firestore.FieldValue.serverTimestamp()
       });
       count++;
    }
  }
  console.log(`Successfully updated ${count} packages to ACTIVE.`);
}

fixPackages().catch(console.error);
