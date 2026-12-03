class StudyTask {
  const StudyTask({
    required this.id,
    required this.title,
    required this.subject,
    required this.date,
    required this.minutes,
    this.isDone = false,
  });

  final String id;
  final String title;
  final String subject;
  final DateTime date;
  final int minutes;
  final bool isDone;

  StudyTask copyWith({bool? isDone}) => StudyTask(
        id: id,
        title: title,
        subject: subject,
        date: date,
        minutes: minutes,
        isDone: isDone ?? this.isDone,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subject': subject,
        'date': date.toIso8601String(),
        'minutes': minutes,
        'isDone': isDone,
      };

  factory StudyTask.fromJson(Map<String, dynamic> json) => StudyTask(
        id: json['id'] as String,
        title: json['title'] as String,
        subject: json['subject'] as String,
        date: DateTime.parse(json['date'] as String),
        minutes: json['minutes'] as int,
        isDone: json['isDone'] as bool? ?? false,
      );
}

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String dateKey(DateTime value) => '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
