import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'data/planner_repository.dart';
import 'models/study_task.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StudyPlannerApp());
}

class StudyPlannerApp extends StatelessWidget {
  const StudyPlannerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '하루한칸',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF6558D3),
            surface: const Color(0xFFFAF9FE),
          ),
          scaffoldBackgroundColor: const Color(0xFFFAF9FE),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFFAF9FE),
            centerTitle: false,
            elevation: 0,
          ),
        ),
        home: const PlannerHome(),
      );
}

enum PlannerTab { plan, focus, stats }

class PlannerHome extends StatefulWidget {
  const PlannerHome({this.now = DateTime.now, super.key});

  final DateTime Function() now;

  @override
  State<PlannerHome> createState() => _PlannerHomeState();
}

class _PlannerHomeState extends State<PlannerHome> {
  final PlannerRepository _repository = PlannerRepository();
  final DateTime _today = dateOnly(DateTime.now());
  DateTime _selectedDate = dateOnly(DateTime.now());
  PlannerTab _tab = PlannerTab.plan;
  List<StudyTask> _tasks = [];
  Map<String, Map<String, int>> _categoryFocus = {};
  Map<String, int> get _focusSeconds =>
      _categoryFocus.map((day, categories) => MapEntry(day,
          categories.values.fold<int>(0, (sum, seconds) => sum + seconds)));
  String _focusCategory = '일반';
  String? _focusTaskId;
  bool _loading = true;
  bool _showTrash = false;
  Timer? _trashCleanup;
  Timer? _deleteNoticeTimer;

  int _sessionMinutes = 30;
  int get _sessionSeconds => _sessionMinutes * 60;
  int _remainingSeconds = 30 * 60;
  DateTime? _timerEnd;
  DateTime? _runStartedAt;
  int _runStartSeconds = 0;
  int _recordedRunSeconds = 0;
  int _unsavedSeconds = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _load();
    _trashCleanup = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_tasks.any((task) => task.isExpired(DateTime.now()))) {
        setState(
            () => _tasks.removeWhere((task) => task.isExpired(DateTime.now())));
        unawaited(_saveTasks());
      }
    });
  }

  Future<void> _load() async {
    try {
      final tasks = await _repository.loadTasks();
      final categoryFocus = await _repository.loadCategoryFocus();
      if (!mounted) return;
      setState(() {
        _tasks = tasks;
        _categoryFocus = categoryFocus;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('저장된 데이터를 불러오지 못했어요.')),
      );
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _trashCleanup?.cancel();
    _deleteNoticeTimer?.cancel();
    _recordProgress(notify: false);
    if (_unsavedSeconds > 0) {
      unawaited(_repository.saveCategoryFocus(_categoryFocus));
    }
    super.dispose();
  }

  List<StudyTask> get _dayTasks {
    final items = _tasks
        .where((task) =>
            task.deletedAt == null && sameDay(task.date, _selectedDate))
        .toList();
    items.sort((a, b) {
      if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
      return a.id.compareTo(b.id);
    });
    return items;
  }

  Future<void> _addTask() async {
    final task = await showModalBottomSheet<StudyTask>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AddTaskSheet(date: _selectedDate),
    );
    if (task == null || !mounted) return;
    setState(() => _tasks = [..._tasks, task]);
    await _saveTasks();
  }

  Future<void> _saveTasks() async {
    try {
      await _repository.saveTasks(_tasks);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('저장하지 못했어요. 다시 시도해 주세요.')),
      );
    }
  }

  void _toggleTask(StudyTask task) {
    setState(() {
      _tasks = _tasks
          .map((item) =>
              item.id == task.id ? item.copyWith(isDone: !item.isDone) : item)
          .toList();
    });
    unawaited(_saveTasks());
  }

  void _deleteTask(StudyTask task) {
    final index = _tasks.indexWhere((item) => item.id == task.id);
    if (index < 0) return;
    setState(() => _tasks[index] = task.copyWith(deletedAt: DateTime.now()));
    unawaited(_saveTasks());
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final notice = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: const Text('계획을 휴지통으로 이동했어요.'),
        action: SnackBarAction(
          label: '실행 취소',
          onPressed: () {
            _restoreTask(task.id);
          },
        ),
      ),
    );
    _deleteNoticeTimer?.cancel();
    _deleteNoticeTimer =
        Timer(const Duration(seconds: 8), () => notice.close());
  }

  void _restoreTask(String id) {
    setState(() {
      _tasks = _tasks
          .map((task) => task.id == id && !task.isExpired(DateTime.now())
              ? task.copyWith(restore: true)
              : task)
          .toList();
    });
    unawaited(_saveTasks());
  }

  Widget _buildTrash() {
    final items = _tasks.where((task) => task.deletedAt != null).toList()
      ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('휴지통', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      const Text('삭제한 계획은 30일 동안 보관되며, 이후 자동 삭제됩니다.'),
      const SizedBox(height: 20),
      if (items.isEmpty) const Center(child: Text('휴지통이 비어 있어요')),
      ...items.map((task) {
        final expires = task.deletedAt!.add(const Duration(days: 30));
        return Card(
            child: ListTile(
          title: Text(task.title),
          subtitle: Text(
              '${task.date.month}월 ${task.date.day}일 · ${task.subject}\n${expires.month}월 ${expires.day}일 자동 삭제'),
          isThreeLine: true,
          trailing: TextButton(
              onPressed: () => _restoreTask(task.id), child: const Text('복원')),
        ));
      }),
    ]);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = dateOnly(picked));
    }
  }

  void _startOrPauseTimer() {
    if (_timerEnd != null) {
      _ticker?.cancel();
      _recordProgress();
      if (_remainingSeconds == 0) {
        _finishTimer();
        return;
      }
      setState(() {
        _timerEnd = null;
        _runStartedAt = null;
      });
      _saveFocus();
      return;
    }
    setState(() {
      _runStartedAt = widget.now();
      _runStartSeconds = _remainingSeconds;
      _recordedRunSeconds = 0;
      _timerEnd = _runStartedAt!.add(Duration(seconds: _remainingSeconds));
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _recordProgress({bool notify = true}) {
    final startedAt = _runStartedAt;
    if (startedAt == null) return;
    final elapsed = math.min(_runStartSeconds,
        math.max(0, widget.now().difference(startedAt).inSeconds));
    final newSeconds = elapsed - _recordedRunSeconds;
    if (newSeconds > 0) {
      final key = dateKey(DateTime.now());
      void update() {
        final categories = _categoryFocus[key] ?? {};
        _categoryFocus = {
          ..._categoryFocus,
          key: {
            ...categories,
            _focusCategory: (categories[_focusCategory] ?? 0) + newSeconds,
          },
        };
        _recordedRunSeconds = elapsed;
        _unsavedSeconds += newSeconds;
        _remainingSeconds = _runStartSeconds - elapsed;
      }

      if (notify) {
        setState(update);
      } else {
        update();
      }
      if (_unsavedSeconds >= 5) {
        _saveFocus();
      }
    }
  }

  void _saveFocus() {
    _unsavedSeconds = 0;
    unawaited(_repository.saveCategoryFocus(_categoryFocus));
  }

  void _tick() {
    if (_timerEnd == null) return;
    _recordProgress();
    if (_remainingSeconds > 0) return;
    _finishTimer();
  }

  void _finishTimer() {
    _ticker?.cancel();
    setState(() {
      _remainingSeconds = _sessionSeconds;
      _timerEnd = null;
      _runStartedAt = null;
      _tasks = _tasks
          .map((task) => task.id == _focusTaskId && task.deletedAt == null
              ? task.copyWith(isDone: true)
              : task)
          .toList();
    });
    if (_focusTaskId != null) {
      unawaited(_saveTasks());
    }
    _saveFocus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('집중 ${_duration(_sessionMinutes)} 완료! 잠깐 쉬어가세요.')),
    );
  }

  void _resetTimer() {
    _ticker?.cancel();
    _recordProgress();
    setState(() {
      _remainingSeconds = _sessionSeconds;
      _timerEnd = null;
      _runStartedAt = null;
    });
    if (_unsavedSeconds > 0) {
      _saveFocus();
    }
  }

  Future<void> _setFocusDuration() async {
    final value = await showDialog<FocusSettings>(
      context: context,
      builder: (_) => FocusDurationDialog(
          initialMinutes: _sessionMinutes,
          initialCategory: _focusCategory,
          plans: _tasks
              .where((task) => task.deletedAt == null && !task.isDone)
              .toList(),
          initialTaskId: _focusTaskId),
    );
    if (value != null && mounted) {
      setState(() {
        _sessionMinutes = value.minutes;
        _remainingSeconds = value.minutes * 60;
        _focusCategory = value.category;
        _focusTaskId = value.taskId;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:
            const Text('하루한칸', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (_tab == PlannerTab.plan)
            IconButton(
                tooltip: _showTrash ? '계획으로 돌아가기' : '휴지통',
                onPressed: _loading
                    ? null
                    : () => setState(() => _showTrash = !_showTrash),
                icon:
                    Icon(_showTrash ? Icons.arrow_back : Icons.delete_outline)),
          if (_tab == PlannerTab.plan)
            IconButton(
              tooltip: '날짜 선택',
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_month_outlined),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: switch (_tab) {
                PlannerTab.plan => _showTrash ? _buildTrash() : _buildPlan(),
                PlannerTab.focus => _buildFocus(),
                PlannerTab.stats => _buildStats(),
              },
            ),
      floatingActionButton: !_loading && _tab == PlannerTab.plan && !_showTrash
          ? FloatingActionButton.extended(
              onPressed: _addTask,
              icon: const Icon(Icons.add),
              label: const Text('계획 추가'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (index) =>
            setState(() => _tab = PlannerTab.values[index]),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.checklist_rounded), label: '계획'),
          NavigationDestination(
              icon: Icon(Icons.timer_outlined), label: '집중 타이머'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart_rounded), label: '기록'),
        ],
      ),
    );
  }

  Widget _buildPlan() {
    final tasks = _dayTasks;
    final done = tasks.where((task) => task.isDone).length;
    final plannedMinutes =
        tasks.fold<int>(0, (sum, task) => sum + task.minutes);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
      children: [
        Text(
          '${_selectedDate.year}년 ${_selectedDate.month}월',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        _buildDateStrip(),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6558D3), Color(0xFF9486EF)],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('오늘의 계획', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 10),
              Text(
                '$done / ${tasks.length}개 완료',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: tasks.isEmpty ? 0 : done / tasks.length,
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
                backgroundColor: Colors.white30,
                valueColor: const AlwaysStoppedAnimation(Colors.white),
              ),
              const SizedBox(height: 12),
              Text(
                '예정 공부 시간 ${_duration(plannedMinutes)}',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('${tasks.length}개',
                style: TextStyle(color: Theme.of(context).colorScheme.primary)),
          ],
        ),
        const SizedBox(height: 12),
        if (tasks.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
              child: Column(
                children: [
                  Icon(Icons.edit_calendar_outlined,
                      size: 48, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  const Text('아직 계획이 없어요',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text('아래 버튼을 눌러 첫 할 일을 추가하세요.'),
                ],
              ),
            ),
          )
        else
          ...tasks.map(_buildTaskCard),
      ],
    );
  }

  Widget _buildDateStrip() {
    final start = _selectedDate.subtract(const Duration(days: 3));
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    return Row(
      children: List.generate(7, (index) {
        final day = start.add(Duration(days: index));
        final selected = sameDay(day, _selectedDate);
        final isToday = sameDay(day, _today);
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _selectedDate = day),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF6558D3) : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: isToday && !selected
                      ? Border.all(color: const Color(0xFF6558D3))
                      : null,
                ),
                child: Column(
                  children: [
                    Text(
                      weekdays[day.weekday - 1],
                      style: TextStyle(
                          color: selected ? Colors.white70 : Colors.black54),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${day.day}',
                      style: TextStyle(
                        color: selected ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildTaskCard(StudyTask task) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: Row(
            children: [
              Checkbox(
                value: task.isDone,
                onChanged: (_) => _toggleTask(task),
                semanticLabel: '${task.title} 완료',
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration:
                            task.isDone ? TextDecoration.lineThrough : null,
                        color: task.isDone ? Colors.black45 : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${task.subject} · ${_duration(task.minutes)}',
                      style:
                          const TextStyle(color: Colors.black54, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '${task.title} 삭제',
                onPressed: () => _deleteTask(task),
                icon: const Icon(Icons.delete_outline, color: Colors.black45),
              ),
            ],
          ),
        ),
      );

  Widget _buildFocus() {
    final hours = (_remainingSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((_remainingSeconds ~/ 60) % 60).toString().padLeft(2, '0');
    final seconds = (_remainingSeconds % 60).toString().padLeft(2, '0');
    final todaySeconds = _focusSeconds[dateKey(DateTime.now())] ?? 0;
    final categories = (_categoryFocus[dateKey(DateTime.now())] ?? {})
        .entries
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      children: [
        Text('집중 타이머',
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _timerEnd == null && _remainingSeconds == _sessionSeconds
              ? _setFocusDuration
              : null,
          icon: const Icon(Icons.schedule),
          label: const Text('집중 시간 설정'),
        ),
        const SizedBox(height: 24),
        Center(
          child: SizedBox(
            width: 260,
            height: 260,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: _remainingSeconds / _sessionSeconds,
                    strokeWidth: 14,
                    strokeCap: StrokeCap.round,
                    backgroundColor: const Color(0xFFEAE7FA),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_focusCategory,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.black45)),
                    const SizedBox(height: 8),
                    Text('$hours:$minutes:$seconds',
                        style: const TextStyle(
                            fontSize: 38, fontWeight: FontWeight.w800)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 36),
        FilledButton.icon(
          onPressed: _startOrPauseTimer,
          icon: Icon(_timerEnd == null
              ? Icons.play_arrow_rounded
              : Icons.pause_rounded),
          label: Text(_timerEnd == null ? '집중 시작' : '일시 정지'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _resetTimer,
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: const Text('초기화'),
        ),
        const SizedBox(height: 30),
        Card(
          child: ListTile(
            leading: const Icon(Icons.bolt_rounded, color: Color(0xFF6558D3)),
            title: const Text('오늘 집중한 시간'),
            trailing: Text(_durationSeconds(todaySeconds),
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
        ...categories.map((entry) => Card(
              child: ListTile(
                title: Text(entry.key),
                trailing: Text(_durationSeconds(entry.value)),
              ),
            )),
      ],
    );
  }

  Widget _buildStats() {
    final days =
        List.generate(7, (index) => _today.subtract(Duration(days: 6 - index)));
    final weeklyTasks = _tasks
        .where((task) =>
            task.deletedAt == null &&
            days.any((day) => sameDay(task.date, day)))
        .toList();
    final completed = weeklyTasks.where((task) => task.isDone).length;
    final weeklyFocus = days.fold<int>(
        0, (sum, day) => sum + (_focusSeconds[dateKey(day)] ?? 0));
    final maxFocus = math.max(
      30 * 60,
      days
          .map((day) => _focusSeconds[dateKey(day)] ?? 0)
          .fold<int>(0, (highest, value) => math.max(highest, value)),
    );
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      children: [
        Text('나의 기록',
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
                child: _statCard(
                    '완료한 할 일', '$completed개', Icons.task_alt_rounded)),
            const SizedBox(width: 12),
            Expanded(
                child: _statCard('집중 시간', _durationSeconds(weeklyFocus),
                    Icons.timer_outlined)),
          ],
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('최근 7일 집중 시간',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                const SizedBox(height: 24),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: days.map((day) {
                      final entries = (_categoryFocus[dateKey(day)] ??
                              <String, int>{})
                          .entries
                          .toList()
                        ..sort((a, b) => a.key.compareTo(b.key));
                      final total = _focusSeconds[dateKey(day)] ?? 0;
                      return SizedBox(
                        key: ValueKey('focus-day-${dateKey(day)}'),
                        width: 110,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Column(children: [
                            SizedBox(
                                height: 160,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(_durationSeconds(total),
                                        style: const TextStyle(fontSize: 12)),
                                    const SizedBox(height: 6),
                                    if (total == 0)
                                      Container(
                                          height: 5,
                                          width: 40,
                                          color: const Color(0xFFEAE7FA))
                                    else
                                      ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: SizedBox(
                                            width: 40,
                                            height: 125 * total / maxFocus,
                                            child: Column(
                                                children: entries
                                                    .where((entry) =>
                                                        entry.value > 0)
                                                    .map(
                                                      (entry) => Expanded(
                                                          flex: entry.value,
                                                          child: Tooltip(
                                                            message:
                                                                '${entry.key} ${_durationSeconds(entry.value)}',
                                                            child: Container(
                                                                color: _categoryColor(
                                                                    entry.key)),
                                                          )),
                                                    )
                                                    .toList()),
                                          )),
                                  ],
                                )),
                            const SizedBox(height: 10),
                            Text(weekdays[day.weekday - 1],
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text('${day.month}/${day.day}',
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.black54)),
                            const SizedBox(height: 12),
                            ...entries
                                .where((entry) => entry.value > 0)
                                .map((entry) => Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: Column(children: [
                                        Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Container(
                                                  width: 7,
                                                  height: 7,
                                                  decoration: BoxDecoration(
                                                      color: _categoryColor(
                                                          entry.key),
                                                      shape: BoxShape.circle)),
                                              const SizedBox(width: 4),
                                              Flexible(
                                                  child: Text(entry.key,
                                                      style: TextStyle(
                                                          color: _categoryColor(
                                                              entry.key),
                                                          fontWeight:
                                                              FontWeight.w700),
                                                      textAlign:
                                                          TextAlign.center)),
                                            ]),
                                        Text(_durationSeconds(entry.value),
                                            style:
                                                const TextStyle(fontSize: 12)),
                                      ]),
                                    )),
                          ]),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Color _categoryColor(String name) {
    var hash = 0;
    for (final code in name.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return HSLColor.fromAHSL(1, hash % 360.0, 0.62, 0.40).toColor();
  }

  Widget _statCard(String label, String value, IconData icon) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: const Color(0xFF6558D3)),
              const SizedBox(height: 18),
              Text(label, style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 4),
              Text(value,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      );
}

class FocusSettings {
  const FocusSettings(this.minutes, this.category, [this.taskId]);
  final int minutes;
  final String category;
  final String? taskId;
}

class FocusDurationDialog extends StatefulWidget {
  const FocusDurationDialog(
      {required this.initialMinutes,
      this.initialCategory = '일반',
      this.plans = const [],
      this.initialTaskId,
      super.key});

  final int initialMinutes;
  final String initialCategory;
  final List<StudyTask> plans;
  final String? initialTaskId;

  @override
  State<FocusDurationDialog> createState() => _FocusDurationDialogState();
}

class _FocusDurationDialogState extends State<FocusDurationDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _hours;
  late final TextEditingController _minutes;
  late final TextEditingController _category;
  String? _taskId;

  @override
  void initState() {
    super.initState();
    _hours = TextEditingController(text: '${widget.initialMinutes ~/ 60}');
    _minutes = TextEditingController(text: '${widget.initialMinutes % 60}');
    _category = TextEditingController(text: widget.initialCategory);
    _taskId = widget.plans.any((task) => task.id == widget.initialTaskId)
        ? widget.initialTaskId
        : null;
  }

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    _category.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('집중 시간 설정'),
        content: Form(
          key: _form,
          child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: _taskId ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: '연결할 계획'),
              items: [
                const DropdownMenuItem(value: '', child: Text('계획 없이 집중하기')),
                ...widget.plans.map((task) => DropdownMenuItem(
                    value: task.id,
                    child: Text(
                        '${task.date.month}/${task.date.day} · ${task.title}',
                        overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (id) {
                setState(() => _taskId = id == '' ? null : id);
                if (_taskId != null) {
                  final task =
                      widget.plans.firstWhere((task) => task.id == _taskId);
                  _hours.text = '${task.minutes ~/ 60}';
                  _minutes.text = '${task.minutes % 60}';
                  _category.text = task.subject;
                }
              },
            ),
            const SizedBox(height: 8),
            const Text('계획을 연결하면 타이머 완료 시 자동으로 완료 표시됩니다.'),
            const SizedBox(height: 12),
            TextFormField(
              controller: _category,
              maxLength: 30,
              decoration: const InputDecoration(
                  labelText: '종목', hintText: '예: 수학, 영어, 독서'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? '종목을 입력해 주세요.' : null,
            ),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: TextFormField(
                controller: _hours,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '시간'),
                validator: (text) {
                  final number = int.tryParse(text ?? '');
                  return number == null || number < 0 || number > 23
                      ? '0~23 입력'
                      : null;
                },
              )),
              const SizedBox(width: 16),
              Expanded(
                  child: TextFormField(
                controller: _minutes,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '분'),
                validator: (text) {
                  final number = int.tryParse(text ?? '');
                  if (number == null || number < 0 || number > 59) {
                    return '0~59 입력';
                  }
                  if ((int.tryParse(_hours.text) ?? 0) == 0 && number == 0) {
                    return '1분 이상 입력';
                  }
                  return null;
                },
              )),
            ]),
          ])),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('취소')),
          FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) {
                  Navigator.pop(
                      context,
                      FocusSettings(
                          int.parse(_hours.text) * 60 +
                              int.parse(_minutes.text),
                          _category.text.trim(),
                          _taskId));
                }
              },
              child: const Text('설정')),
        ],
      );
}

String _duration(int minutes) {
  if (minutes < 60) return '$minutes분';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours시간' : '$hours시간 $rest분';
}

String _durationSeconds(int seconds) {
  if (seconds == 0) return '0초';
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  if (minutes == 0) return '$rest초';
  final duration = _duration(minutes);
  return rest == 0 ? duration : '$duration $rest초';
}

class AddTaskSheet extends StatefulWidget {
  const AddTaskSheet({required this.date, super.key});

  final DateTime date;

  @override
  State<AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<AddTaskSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _subjectController = TextEditingController();
  final _hoursController = TextEditingController(text: '0');
  final _minutesController = TextEditingController(text: '30');

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(StudyTask(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      subject: _subjectController.text.trim().isEmpty
          ? '일반'
          : _subjectController.text.trim(),
      date: dateOnly(widget.date),
      minutes: int.parse(_hoursController.text) * 60 +
          int.parse(_minutesController.text),
    ));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 8, 24, MediaQuery.viewInsetsOf(context).bottom + 24),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('계획 추가',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('${widget.date.month}월 ${widget.date.day}일 계획',
                    style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _titleController,
                  autofocus: true,
                  maxLength: 80,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                      labelText: '계획',
                      hintText: '예: 수학 문제집 3단원',
                      border: OutlineInputBorder()),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? '계획을 입력해 주세요.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _subjectController,
                  maxLength: 30,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                      labelText: '과목 (선택)',
                      hintText: '예: 수학',
                      border: OutlineInputBorder()),
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 4),
                const Text('예상 공부 시간',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        child: TextFormField(
                      controller: _hoursController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: '시간', border: OutlineInputBorder()),
                      validator: (value) {
                        final hours = int.tryParse(value ?? '');
                        if (hours == null || hours < 0 || hours > 23) {
                          return '0~23 입력';
                        }
                        return null;
                      },
                    )),
                    const SizedBox(width: 12),
                    Expanded(
                        child: TextFormField(
                      controller: _minutesController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: '분', border: OutlineInputBorder()),
                      validator: (value) {
                        final minutes = int.tryParse(value ?? '');
                        if (minutes == null || minutes < 0 || minutes > 59) {
                          return '0~59 입력';
                        }
                        if ((int.tryParse(_hoursController.text) ?? 0) == 0 &&
                            minutes == 0) {
                          return '1분 이상 입력';
                        }
                        return null;
                      },
                    )),
                  ],
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                  child: const Text('추가하기'),
                ),
              ],
            ),
          ),
        ),
      );
}
