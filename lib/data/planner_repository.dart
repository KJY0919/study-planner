import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/study_task.dart';

class PlannerRepository {
  static const _tasksKey = 'study_planner_tasks_v1';
  static const _focusKey = 'study_planner_focus_v1';
  static const _focusSecondsKey = 'study_planner_focus_seconds_v2';
  static const _categoryFocusKey = 'study_planner_focus_categories_v3';

  Future<Map<String, Map<String, int>>> loadCategoryFocus() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_categoryFocusKey);
    if (raw == null) {
      final previous = await loadFocusSeconds();
      return previous.map((day, seconds) => MapEntry(day, {'일반': seconds}));
    }
    final values = jsonDecode(raw) as Map<String, dynamic>;
    return values.map((day, categories) => MapEntry(
        day,
        (categories as Map<String, dynamic>)
            .map((name, seconds) => MapEntry(name, seconds as int))));
  }

  Future<void> saveCategoryFocus(Map<String, Map<String, int>> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_categoryFocusKey, jsonEncode(records));
  }

  Future<List<StudyTask>> loadTasks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_tasksKey);
    if (raw == null) return [];
    try {
      final values = jsonDecode(raw) as List<dynamic>;
      final tasks = values
          .map((item) => StudyTask.fromJson(item as Map<String, dynamic>))
          .where((task) => !task.isExpired(DateTime.now()))
          .toList();
      if (tasks.length != values.length) await saveTasks(tasks);
      return tasks;
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }

  Future<void> saveTasks(List<StudyTask> tasks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _tasksKey,
      jsonEncode(tasks.map((task) => task.toJson()).toList()),
    );
  }

  Future<Map<String, int>> loadFocusSeconds() async {
    final prefs = await SharedPreferences.getInstance();
    final storedSeconds = prefs.getString(_focusSecondsKey);
    final raw = storedSeconds ?? prefs.getString(_focusKey);
    if (raw == null) return {};
    try {
      final values = jsonDecode(raw) as Map<String, dynamic>;
      return values.map((key, value) =>
          MapEntry(key, (value as int) * (storedSeconds == null ? 60 : 1)));
    } on FormatException {
      return {};
    } on TypeError {
      return {};
    }
  }

  Future<void> saveFocusSeconds(Map<String, int> seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_focusSecondsKey, jsonEncode(seconds));
  }
}
