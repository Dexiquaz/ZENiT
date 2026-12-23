import 'dart:convert';

class JournalEntry {
  static const _unset = Object();

  final int? id;
  final DateTime timestamp;
  final String title;
  final String content;
  final String? mood;
  final String? reflectionDate;
  final Map<String, dynamic>? reflectionSnapshot;
  final DateTime? updatedAt;

  JournalEntry({
    this.id,
    required this.timestamp,
    this.title = '',
    this.content = '',
    this.mood,
    this.reflectionDate,
    this.reflectionSnapshot,
    this.updatedAt,
  });

  bool get isDailyReflection => reflectionDate != null;

  Map<String, dynamic> toMap() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'title': title,
    'content': content,
    'mood': mood,
    'reflection_date': reflectionDate,
    'reflection_snapshot': reflectionSnapshot == null
        ? null
        : jsonEncode(reflectionSnapshot),
    'updated_at': updatedAt?.toIso8601String(),
  };

  factory JournalEntry.fromMap(Map<String, dynamic> map) => JournalEntry(
    id: map['id'],
    timestamp: DateTime.parse(
      map['timestamp'] ?? map['date'] ?? DateTime.now().toIso8601String(),
    ),
    title: map['title'] ?? '',
    content: map['content'] ?? '',
    mood: map['mood'],
    reflectionDate: map['reflection_date'] as String?,
    reflectionSnapshot: _decodeSnapshot(map['reflection_snapshot']),
    updatedAt: map['updated_at'] != null
        ? DateTime.parse(map['updated_at'] as String)
        : null,
  );

  static Map<String, dynamic>? _decodeSnapshot(Object? raw) {
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    if (raw is String) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    }
    throw const FormatException('Invalid reflection snapshot');
  }

  JournalEntry copyWith({
    int? id,
    DateTime? timestamp,
    String? title,
    String? content,
    Object? mood = _unset,
    Object? reflectionDate = _unset,
    Object? reflectionSnapshot = _unset,
    Object? updatedAt = _unset,
  }) => JournalEntry(
    id: id ?? this.id,
    timestamp: timestamp ?? this.timestamp,
    title: title ?? this.title,
    content: content ?? this.content,
    mood: identical(mood, _unset) ? this.mood : mood as String?,
    reflectionDate: identical(reflectionDate, _unset)
        ? this.reflectionDate
        : reflectionDate as String?,
    reflectionSnapshot: identical(reflectionSnapshot, _unset)
        ? this.reflectionSnapshot
        : reflectionSnapshot as Map<String, dynamic>?,
    updatedAt: identical(updatedAt, _unset)
        ? this.updatedAt
        : updatedAt as DateTime?,
  );
}

class JournalDraft {
  static const _unset = Object();

  final String draftKey;
  final int? entryId;
  final String? targetDate;
  final String title;
  final String content;
  final String? mood;
  final DateTime updatedAt;

  const JournalDraft({
    required this.draftKey,
    this.entryId,
    this.targetDate,
    this.title = '',
    this.content = '',
    this.mood,
    required this.updatedAt,
  });

  static String newEntryKey(String dateKey) => 'new:$dateKey';
  static String editEntryKey(int entryId) => 'edit:$entryId';
  static String reflectionKey(String dateKey) => 'reflection:$dateKey';

  bool get isEmpty => title.trim().isEmpty && content.trim().isEmpty;

  Map<String, dynamic> toMap() => {
    'draft_key': draftKey,
    'entry_id': entryId,
    'target_date': targetDate,
    'title': title,
    'content': content,
    'mood': mood,
    'updated_at': updatedAt.toIso8601String(),
  };

  factory JournalDraft.fromMap(Map<String, dynamic> map) {
    final key = map['draft_key'];
    if (key is! String || key.trim().isEmpty) {
      throw const FormatException('Invalid journal draft key');
    }
    return JournalDraft(
      draftKey: key,
      entryId: map['entry_id'] as int?,
      targetDate: map['target_date'] as String?,
      title: (map['title'] as String?) ?? '',
      content: (map['content'] as String?) ?? '',
      mood: map['mood'] as String?,
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  JournalDraft copyWith({
    String? draftKey,
    Object? entryId = _unset,
    Object? targetDate = _unset,
    String? title,
    String? content,
    Object? mood = _unset,
    DateTime? updatedAt,
  }) => JournalDraft(
    draftKey: draftKey ?? this.draftKey,
    entryId: identical(entryId, _unset) ? this.entryId : entryId as int?,
    targetDate: identical(targetDate, _unset)
        ? this.targetDate
        : targetDate as String?,
    title: title ?? this.title,
    content: content ?? this.content,
    mood: identical(mood, _unset) ? this.mood : mood as String?,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
