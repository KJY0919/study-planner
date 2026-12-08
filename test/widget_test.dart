import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_planner/data/planner_repository.dart';
import 'package:study_planner/main.dart';

void main() {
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
    await tester.enterText(fields.first, '1');
    await tester.enterText(fields.last, '15');
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.text('01:15:00'), findsOneWidget);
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
        jsonDecode(prefs.getString('study_planner_focus_seconds_v2')!)
            as Map<String, dynamic>;
    expect(stored.values.single as int, greaterThan(0));
    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(find.text('집중한 시간은 중간에 멈추거나 초기화해도 기록됩니다.'), findsOneWidget);
  });
}
