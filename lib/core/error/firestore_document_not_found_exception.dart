/// استثناء يُرمى عندما يكون مستند Firestore غائباً أو بياناته null.
/// Thrown when a Firestore document does not exist or has null data.
///
/// Thrown by `fromFirestore` factory methods when Guard 1 (`!snapshot.exists`)
/// or Guard 2 (`snapshot.data() == null`) fails. Repositories must catch this
/// and convert to `Left(ServerFailure(...))`.
///
/// Usage:
/// ```dart
/// if (!snapshot.exists) {
///   throw FirestoreDocumentNotFoundException(
///     'MyModel document ${snapshot.id} does not exist',
///   );
/// }
/// ```
class FirestoreDocumentNotFoundException implements Exception {
  const FirestoreDocumentNotFoundException(this.message);

  final String message;

  @override
  String toString() => 'FirestoreDocumentNotFoundException: $message';
}
