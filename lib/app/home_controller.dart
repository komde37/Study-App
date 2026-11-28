import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/health/health_source.dart';
import '../data/health/health_sync.dart';
import '../data/study/study_repository.dart';
import '../domain/health_days.dart';
import '../domain/models.dart';
import '../features/edit/subject_sheet.dart';
import '../features/edit/task_sheet.dart';
import '../features/home/home_state.dart';

/// 홈 화면에 보여 줄 값을 모으고, 건강앱 연결과 할 일·과목·타이머 저장을 맡아요.
class HomeController extends ChangeNotifier {
  HomeController({required this.health, required this.study, DateTime Function()? clock})
    : clock = clock ?? DateTime.now {
    _rebuild();
  }

  final HealthSync health;
  final StudyRepository study;
  final DateTime Function() clock;

  HealthAccess? _access;
  HealthSnapshot? _snapshot;
  bool _failed = false;
  StudyState _study = const StudyState();
  bool _studyLoaded = false;
  Future<void>? _running;
  bool _again = false;
  Timer? _minuteTick;
  late HomeViewData _data;

  HomeViewData get data => _data;
  HealthAccess? get access => _access;
  StudyState get studyState => _study;

  /// 데이터베이스를 읽은 뒤에야 처음인지 알 수 있어요.
  bool get loaded => _studyLoaded;

  /// 시험도 과목도 없는 처음 상태.
  bool get needsSetup => _studyLoaded && _study.isEmpty;

  /// 공부 데이터를 다시 읽고, 건강앱 상태를 확인해서 읽을 수 있으면 다시 읽어요.
  ///
  /// 읽는 중에 또 부르면(권한 창에서 돌아올 때 등) 끝난 뒤 한 번 더 읽어서 마지막 상태를 놓치지 않아요.
  Future<void> refresh() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _refreshUntilSettled().whenComplete(() => _running = null);
  }

  Future<void> _refreshUntilSettled() async {
    do {
      _again = false;
      await _reloadStudy();
      await _refreshHealth();
    } while (_again);
  }

  Future<void> _refreshHealth() async {
    try {
      _access = await health.source.access();
      if (_access == HealthAccess.granted) {
        // 저장해 둔 값을 먼저 보여 주고, 건강앱에서 새로 읽어 바꿔요.
        if (_snapshot == null) {
          _snapshot = await health.cached(clock());
          if (_snapshot != null) _rebuild();
        }
        _snapshot = await health.sync(clock());
      } else {
        _snapshot = null;
      }
      _failed = false;
    } catch (e, st) {
      // 읽지 못해도 앱은 계속 써요. 마지막으로 읽은 값이 있으면 그대로 둬요.
      _failed = true;
      debugPrint('건강 기록을 읽지 못했어요: $e\n$st');
    } finally {
      _rebuild();
    }
  }

  Future<void> _reloadStudy() async {
    _study = await study.load(clock());
    _studyLoaded = true;
    _syncMinuteTick();
    _rebuild();
  }

  /// 타이머가 도는 동안 1분마다 과목 링과 주간 링을 새로 계산해요.
  void _syncMinuteTick() {
    if (_study.running == null) {
      _minuteTick?.cancel();
      _minuteTick = null;
    } else {
      _minuteTick ??= Timer.periodic(const Duration(minutes: 1), (_) => _rebuild());
    }
  }

  /// 컨디션이나 건강 타일을 눌렀을 때. 상태에 맞게 연결하거나 다시 읽어요.
  Future<void> connect() async {
    switch (_access) {
      case HealthAccess.needsInstall:
        await health.source.openInstall();
      case HealthAccess.needsPermission:
        try {
          _access = await health.source.requestAccess();
        } catch (e) {
          debugPrint('건강 권한을 요청하지 못했어요: $e');
        }
        await refresh();
      case HealthAccess.granted:
      case null:
        await refresh();
      case HealthAccess.unsupported:
        break;
    }
  }

  // 공부 데이터 고치기. 저장한 뒤 다시 읽어서 화면에 반영해요.

  Future<void> _change(Future<void> Function() action) async {
    await action();
    await _reloadStudy();
  }

  Future<void> setTaskDone(String id, bool done) => _change(() => study.setTaskDone(id, done));

  Future<void> saveTask({StudyTask? existing, required DateTime day, required TaskDraft draft}) => _change(() async {
    final time = draft.time;
    final start = time == null ? null : DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (existing == null) {
      await study.addTask(subjectId: draft.subjectId, title: draft.title, day: day, start: start);
    } else {
      await study.updateTask(
        existing.copyWith(title: draft.title, subjectId: draft.subjectId, start: start, clearStart: start == null),
      );
    }
  });

  Future<void> deleteTask(String id) => _change(() => study.deleteTask(id));

  Future<void> saveSubject({Subject? existing, required SubjectDraft draft}) => _change(() async {
    if (existing == null) {
      await study.addSubject(
        name: draft.name,
        paletteIndex: draft.paletteIndex,
        dailyGoalMinutes: draft.dailyGoalMinutes,
      );
    } else {
      await study.updateSubject(
        existing.copyWith(name: draft.name, paletteIndex: draft.paletteIndex, dailyGoalMinutes: draft.dailyGoalMinutes),
      );
    }
  });

  Future<void> deleteSubject(String id) => _change(() async {
    if (_study.running?.subjectId == id) await study.stopTimer(clock());
    await study.archiveSubject(id);
  });

  Future<void> saveExam(ExamInfo exam) => _change(() => study.setExam(exam.name, exam.date));

  Future<void> startTimer({required String subjectId, String? taskId}) =>
      _change(() => study.startTimer(subjectId: subjectId, taskId: taskId, now: clock()));

  Future<void> stopTimer() => _change(() => study.stopTimer(clock()));

  /// 처음 화면에서 고른 시험과 과목을 한 번에 저장해요.
  Future<void> finishSetup({ExamInfo? exam, required List<String> subjectNames}) => _change(() async {
    if (exam != null) await study.setExam(exam.name, exam.date);
    for (final name in subjectNames) {
      await study.addSubject(name: name);
    }
  });

  void _rebuild() {
    _data = HomeViewData.live(
      now: clock(),
      study: _study,
      healthAccess: _access,
      healthFailed: _failed,
      health: _snapshot,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _minuteTick?.cancel();
    super.dispose();
  }
}
