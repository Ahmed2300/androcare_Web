const admin = require('firebase-admin');
admin.initializeApp();
const db = admin.firestore();

async function findPackage() {
  console.log('Querying clinics...');
  // WARNING: We must use the 'elajtech' databaseId
  db.settings({ databaseId: 'elajtech' });
  
  const clinics = await db.collection('clinics').get();
  let found = false;
  for (const clinic of clinics.docs) {
    const pkg = await clinic.ref.collection('packages').doc('R6S5jIGOOVj68pbDB5Dp').get();
    if (pkg.exists) {
      console.log('Found in clinic: ' + clinic.id);
      found = true;
    }
  }
  if (!found) {
    console.log('Package not found anywhere in clinics collection.');
  }
}
findPackage();
