import 'dart:convert';

import 'scan_record.dart';

class CompareRecord {
  final String id;
  final List<ScanRecord> records;
  final String aiVerdict;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CompareRecord({
    required this.id,
    required this.records,
    this.aiVerdict = '',
    required this.createdAt,
    required this.updatedAt,
  });

  ScanRecord get recordA => records.first;
  ScanRecord get recordB => records.length > 1 ? records[1] : records.first;

  static String labelForIndex(int index) {
    const labels = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
    if (index >= 0 && index < labels.length) return labels[index];
    return '${index + 1}';
  }

  CompareRecord copyWith({
    List<ScanRecord>? records,
    String? aiVerdict,
    DateTime? updatedAt,
  }) {
    return CompareRecord(
      id: id,
      records: records ?? this.records,
      aiVerdict: aiVerdict ?? this.aiVerdict,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toDbMap() {
    final first = records.first;
    final second = records.length > 1 ? records[1] : records.first;
    return {
      'id': id,
      'record_a_id': first.id,
      'record_b_id': second.id,
      'record_a_json': jsonEncode(first.toDbMap()),
      'record_b_json': jsonEncode(second.toDbMap()),
      'records_json': jsonEncode(records.map((r) => r.toDbMap()).toList()),
      'ai_verdict': aiVerdict,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory CompareRecord.fromDbMap(Map<String, dynamic> map) {
    final createdMs =
        (map['created_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch;
    final updatedMs = (map['updated_at'] as int?) ?? createdMs;

    List<ScanRecord> parsedRecords = const [];
    final rawRecordsJson = (map['records_json'] as String?) ?? '';
    if (rawRecordsJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawRecordsJson);
        if (decoded is List && decoded.length >= 2) {
          parsedRecords = decoded
              .whereType<Map>()
              .map((e) => ScanRecord.fromDbMap(Map<String, dynamic>.from(e)))
              .toList();
        }
      } catch (_) {}
    }

    if (parsedRecords.length < 2) {
      final aDecoded =
          jsonDecode(map['record_a_json'] as String) as Map<String, dynamic>;
      final bDecoded =
          jsonDecode(map['record_b_json'] as String) as Map<String, dynamic>;
      parsedRecords = [
        ScanRecord.fromDbMap(aDecoded),
        ScanRecord.fromDbMap(bDecoded),
      ];
    }

    return CompareRecord(
      id: map['id'] as String,
      records: parsedRecords,
      aiVerdict: (map['ai_verdict'] as String?) ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
    );
  }
}
