import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:elajtech/firebase_options.dart'; // Add this

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform, // Add this
  );
  
  final firestore = FirebaseFirestore.instanceFor(
    app: Firebase.app(),
    databaseId: 'elajtech',
  );

  final query = await firestore
      .collection('appointments')
      .where('patientName', isEqualTo: 'مصطفي عبد الله')
      .get();
      
  print('Found ${query.docs.length} appointments for this name.');
  for (var doc in query.docs) {
    print('ID: ${doc.id}');
    print('patientId: ${doc.data()['patientId']}');
    print('doctorId: ${doc.data()['doctorId']}');
    print('doctorName: ${doc.data()['doctorName']}');
    print('date: ${doc.data()['appointmentDate']}');
    print('type: ${doc.data()['type']}');
    print('status: ${doc.data()['status']}');
    print('paymentStatus: ${doc.data()['paymentStatus']}');
    print('---');
  }
}
