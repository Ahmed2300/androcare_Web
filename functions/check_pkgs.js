const admin = require('firebase-admin');
admin.initializeApp({ projectId: 'elajtech-fc804' });
const db = admin.firestore();
db.settings({ databaseId: 'elajtech' });

async function run() {
  const snapshot = await db.collectionGroup('packages').get();
  snapshot.docs.forEach(d => {
    const data = d.data();
    if(data.name) {
      console.log('Package ID:', d.id, '| Name:', data.name, '| Collection:', d.ref.parent.path);
    }
  });
}
run().catch(console.error);
