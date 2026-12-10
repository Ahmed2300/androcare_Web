import 'package:cloud_firestore/cloud_firestore.dart';

class PaginatedResult<T> {
  const PaginatedResult({
    required this.items,
    required this.hasMore,
    this.lastDocument,
  });

  final List<T> items;
  final bool hasMore;

  /// Cursor for the next page. Pass to `getAppointmentsForPatientPage` as
  /// `lastDocument` to fetch the next batch via `startAfterDocument`.
  final DocumentSnapshot? lastDocument;
}
