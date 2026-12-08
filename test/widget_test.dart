import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_planner/data/planner_repository.dart';
import 'package:study_planner/main.dart';
import 'package:study_planner/models/study_task.dart';

void main() {
  testWidgets('completes only the linked plan when its timer finishes',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    var now = DateTime.now();
    final repo = PlannerRepository();
    await repo.saveTasks([
      StudyTask(
          id: 'linked', title: '연결 계획', subject: '수학', date: now, minutes: 1),
      StudyTask(
          id: 'other', title: '다른 계획', subject: '수학', date: now, minutes: 1),
    ]);
    await tester.pumpWidget(MaterialApp(home: PlannerHome(now: () => now)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('집중 타이머'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('집중 시간 설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('계획 없이 집중하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('${now.month}/${now.day} · 연결 계획').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('집중 시작'));
    await tester.pump();
    expect((await repo.loadTasks()).first.isDone, isFalse);
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final saved = await repo.loadTasks();
    expect(saved.first.isDone, isTrue);
    expect(saved.last.isDone, isFalse);
  });

  testWidgets('statistics sums each category for the last seven days',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final today = dateOnly(DateTime.now());
    await PlannerRepository().saveCategoryFocus({
      dateKey(today): {'수학': 120, '영어': 60},
      dateKey(today.subtract(const Duration(days: 6))): {'수학': 180},
      dateKey(today.subtract(const Duration(days: 7))): {'과거 종목': 3600},
    });
    await tester.pumpWidget(const StudyPlannerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(find.text('종목별 집중 시간'), findsNothing);
    final firstDay = find.byKey(ValueKey(
        'focus-day-${dateKey(today.subtract(const Duration(days: 6)))}'));
    expect(find.descendant(of: firstDay, matching: find.text('수학')),
        findsOneWidget);
    expect(
        find.descendant(of: firstDay, matching: find.text('3분')), findsWidgets);
    await tester.scrollUntilVisible(
        find.byKey(ValueKey('focus-day-${dateKey(today)}')), 300,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    final todayColumn = find.byKey(ValueKey('focus-day-${dateKey(today)}'));
    expect(find.descendant(of: todayColumn, matching: find.text('수학')),
        findsOneWidget);
    expect(find.descendant(of: todayColumn, matching: find.text('2분')),
        findsOneWidget);
    expect(find.text('영어'), findsOneWidget);
    expect(find.text('과거 종목'), findsNothing);
    expect(find.text('6분'), findsOneWidget);
  });

  test('migrates previous focus time and saves categories independently',
      () async {
    SharedPreferences.setMockInitialValues({
      'study_planner_focus_seconds_v2': '{"2026-12-08":90}',
    });
    final repo = PlannerRepository();
    final records = await repo.loadCategoryFocus();
    expect(records['2026-12-08'], {'일반': 90});
    records['2026-12-08']!['수학'] = 120;
    records['2026-12-08']!['영어'] = 45;
    await repo.saveCategoryFocus(records);
    expect((await repo.loadCategoryFocus())['2026-12-08'],
        {'일반': 90, '수학': 120, '영어': 45});
  });

  test('trash expires after 30 days and survives reload before expiry',
      () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.now();
    final task = StudyTask(
        id: 'trash',
        title: '복원할 계획',
        subject: '수학',
        date: now,
        minutes: 30,
        deletedAt: now.subtract(const Duration(days: 29)));
    final repo = PlannerRepository();
    await repo.saveTasks([task]);
    expect((await repo.loadTasks()).single.deletedAt, task.deletedAt);
    final expired =
        task.copyWith(deletedAt: now.subtract(const Duration(days: 30)));
    await repo.saveTasks([expired]);
    expect(await repo.loadTasks(), isEmpty);
    expect(await repo.loadTasks(), isEmpty);
  });

  testWidgets('deletes to trash, hides notice after eight seconds and restores',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final task = StudyTask(
        id: '1',
        title: '휴지통 테스트',
        subject: '수학',
        date: DateTime.now(),
        minutes: 30);
    await PlannerRepository().saveTasks([task]);
    await tester.pumpWidget(const StudyPlannerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('휴지통 테스트 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('계획을 휴지통으로 이동했어요.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('계획을 휴지통으로 이동했어요.'), findsNothing);
    await tester.tap(find.byTooltip('휴지통'));
    await tester.pumpAndSettle();
    expect(find.text('휴지통 테스트'), findsOneWidget);
    await tester.tap(find.text('복원'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('계획으로 돌아가기'));
    await tester.pumpAndSettle();
    expect(find.text('휴지통 테스트'), findsOneWidget);
    expect((await PlannerRepository().loadTasks()).single.deletedAt, isNull);
  });

  test('keeps existing focus minutes when loading seconds', () async {
    SharedPreferences.setMockInitialValues({
      'study_planner_focus_v1': '{"2026-12-01":25}',
    });
    expect((await PlannerRepository().loadFocusSeconds())['2026-12-01'], 1500);
  });

  testWidgets('adds a study task to the selected day', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const StudyPlannerApp());
    await tester.pumpAndSettle();

    expect(find.text('아직 계획이 없어요'), findsOneWidget);
    await tester.tap(find.text('계획 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '수학 문제집 3단원');
    await tester.tap(find.text('추가하기'));
    await tester.pumpAndSettle();

    expect(find.text('수학 문제집 3단원'), findsOneWidget);
    expect(find.text('0 / 1개 완료'), findsOneWidget);

    await tester.tap(find.text('집중 타이머'));
    await tester.pumpAndSettle();
    expect(find.text('00:30:00'), findsOneWidget);
  });

  testWidgets('changes focus duration without a widget error', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const StudyPlannerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('집중 타이머'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('집중 시간 설정'));
    await tester.pumpAndSettle();
    final fields = find.byType(EditableText);
    await tester.enterText(fields.first, '수학');
    await tester.enterText(fields.at(1), '1');
    await tester.enterText(fields.last, '15');
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.text('01:15:00'), findsOneWidget);
    expect(find.text('수학'), findsOneWidget);
  });

  testWidgets('records focus time when paused before completion',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const StudyPlannerApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('집중 타이머'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('집중 시작'), 200);
    await tester.tap(find.text('집중 시작'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await tester.pump();
    await tester.tap(find.text('일시 정지'));
    await tester.pump();

    final prefs = await SharedPreferences.getInstance();
    final stored =
        jsonDecode(prefs.getString('study_planner_focus_categories_v3')!)
            as Map<String, dynamic>;
    expect((stored.values.single as Map<String, dynamic>)['일반'] as int,
        greaterThan(0));
    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(find.text('집중한 시간은 중간에 멈추거나 초기화해도 기록됩니다.'), findsNothing);
  });
}
