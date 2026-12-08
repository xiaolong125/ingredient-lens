class ChatMessage {
  final int? id;
  final String recordId;
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime createdAt;

  const ChatMessage({
    this.id,
    required this.recordId,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  bool get isUser => role == 'user';

  Map<String, dynamic> toDbMap() => {
        if (id != null) 'id': id,
        'record_id': recordId,
        'role': role,
        'content': content,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory ChatMessage.fromDbMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] as int?,
      recordId: map['record_id'] as String,
      role: map['role'] as String,
      content: map['content'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
