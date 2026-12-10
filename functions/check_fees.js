const admin = require('firebase-admin');

admin.initializeApp({
  projectId: "elajtech-fc804"
});

async function main() {
  const db = admin.firestore();
  db.settings({ databaseId: 'elajtech' });
  
  const doctorsSnapshot = await db.collection('users').where('userType', '==', 'doctor').get();
  doctorsSnapshot.forEach(doc => {
    const data = doc.data();
    console.log(`Doctor: ${data.fullName}, Fee: ${data.consultationFee}`);
  });
}

main().catch(console.error);
