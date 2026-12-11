class JournalEntry {
  final int? id;
  final DateTime timestamp;
  final String title;
  final String content;
  final String? mood;

  JournalEntry({
    this.id,
    required this.timestamp,
    this.title = '',
    this.content = '',
    this.mood,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'timestamp': timestamp.toIso8601String(),
    'title': title,
    'content': content,
    'mood': mood,
  };

  factory JournalEntry.fromMap(Map<String, dynamic> map) => JournalEntry(
    id: map['id'],
    timestamp: DateTime.parse(
      map['timestamp'] ?? map['date'] ?? DateTime.now().toIso8601String(),
    ),
    title: map['title'] ?? '',
    content: map['content'] ?? '',
    mood: map['mood'],
  );

  JournalEntry copyWith({
    int? id,
    DateTime? timestamp,
    String? title,
    String? content,
    String? mood,
  }) => JournalEntry(
    id: id ?? this.id,
    timestamp: timestamp ?? this.timestamp,
    title: title ?? this.title,
    content: content ?? this.content,
    mood: mood ?? this.mood,
  );
}
