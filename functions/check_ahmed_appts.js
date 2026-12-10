const admin = require('firebase-admin');

admin.initializeApp({
  projectId: "elajtech-fc804"
});

async function main() {
  const db = admin.firestore();
  db.settings({ databaseId: 'elajtech' });
  
  const patientId = "ImnBVBZ5C2gGuab0CK0mZmuRXd33"; // Ahmed Mohamed
  console.log(`Querying appointments for patientId: ${patientId}...`);
  
  const snapshot = await db.collection('appointments')
    .where('patientId', '==', patientId)
    .get();
    
  console.log(`Found ${snapshot.size} appointments:`);
  
  const appts = [];
  snapshot.forEach(doc => {
    const data = doc.data();
    appts.push({
      id: doc.id,
      doctorName: data.doctorName,
      appointmentDate: data.appointmentDate,
      timeSlot: data.timeSlot,
      status: data.status,
      paymentStatus: data.paymentStatus,
      type: data.type,
      completedAt: data.completedAt,
      createdAt: data.createdAt
    });
  });
  
  // Sort by date descending
  appts.sort((a, b) => {
    const dateA = a.appointmentDate ? new Date(a.appointmentDate) : new Date(0);
    const dateB = b.appointmentDate ? new Date(b.appointmentDate) : new Date(0);
    return dateB - dateA;
  });
  
  appts.forEach((apt, index) => {
    console.log(`[${index + 1}] ID: ${apt.id}`);
    console.log(`    Doctor: ${apt.doctorName}`);
    console.log(`    Date: ${apt.appointmentDate} (${apt.timeSlot})`);
    console.log(`    Status: ${apt.status} | Payment: ${apt.paymentStatus} | Type: ${apt.type}`);
    console.log(`    CompletedAt: ${apt.completedAt} | CreatedAt: ${apt.createdAt}`);
    console.log(`--------------------------------------------------`);
  });
}

main().catch(console.error);
