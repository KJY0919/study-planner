class StudyTask {
  const StudyTask({
    required this.id,
    required this.title,
    required this.subject,
    required this.date,
    required this.minutes,
    this.isDone = false,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String subject;
  final DateTime date;
  final int minutes;
  final bool isDone;
  final DateTime? deletedAt;
  bool isExpired(DateTime now) =>
      deletedAt != null &&
      !now.isBefore(deletedAt!.add(const Duration(days: 30)));

  StudyTask copyWith(
          {bool? isDone, DateTime? deletedAt, bool restore = false}) =>
      StudyTask(
        id: id,
        title: title,
        subject: subject,
        date: date,
        minutes: minutes,
        isDone: isDone ?? this.isDone,
        deletedAt: restore ? null : deletedAt ?? this.deletedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subject': subject,
        'date': date.toIso8601String(),
        'minutes': minutes,
        'isDone': isDone,
        'deletedAt': deletedAt?.toIso8601String(),
      };

  factory StudyTask.fromJson(Map<String, dynamic> json) => StudyTask(
        id: json['id'] as String,
        title: json['title'] as String,
        subject: json['subject'] as String,
        date: DateTime.parse(json['date'] as String),
        minutes: json['minutes'] as int,
        isDone: json['isDone'] as bool? ?? false,
        deletedAt: json['deletedAt'] == null
            ? null
            : DateTime.parse(json['deletedAt'] as String),
      );
}

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String dateKey(DateTime value) => '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
