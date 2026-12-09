import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 회고를 하루 단위로 하는지, 한 주 단위로 하는지. 옮기는 곳과 문구가 달라요.
enum ReviewPeriod {
  /// 하루 회고: 못 한 일은 다음 날 빈 시간으로.
  day(
    next: '다음 날로',
    nextShort: '다음 날',
    all: '못 한 일 모두 다음 날 빈 시간으로',
    rest: '모두 다음 날 빈 시간으로',
    hint: '예: 오후 회의가 길어져 보고서를 못 함, 내일은 아침에',
  ),

  /// 주간 회고: 못 한 일은 다음 주의 날을 정하지 않은 할 일로.
  week(
    next: '다음 주로',
    nextShort: '다음 주 할 일',
    all: '못 한 일 모두 다음 주 할 일로',
    rest: '모두 다음 주 할 일로',
    hint: '예: 출장으로 운동을 못 함, 다음 주는 아침에',
  );

  const ReviewPeriod({
    required this.next,
    required this.nextShort,
    required this.all,
    required this.rest,
    required this.hint,
  });
  final String next;
  final String nextShort;
  final String all;
  final String rest;
  final String hint;
}

/// 회고: 한 일 · 못 한 일 · 한 줄 회고(하루 또는 한 주, [period]).
///
/// 완료 체크만으로는 남지 않는 "왜 못 했는지, 다음엔 어떻게"를 한 줄로 적어 둬요.
/// 못 한 일은 불렛저널의 옮기기처럼 하나씩 정해요: 다음 날(주)로(>) · 보류(<) · 제외(–). 모두 한 번에 옮길 수도 있어요.
/// [summary]는 맨 위 한 줄(예: 주간 회고의 "할 일 7개 중 5개 완료").
Future<void> showReviewSheet(
  BuildContext context, {
  required String title,
  required List<StudyTask> done,
  required List<StudyTask> undone,
  required String review,
  required Future<({int moved, bool reminders})> Function() onPostponeUndone,
  required Future<void> Function(String text) onSaveReview,
  List<StudyTask> dropped = const [],
  ReviewDecisions? decide,
  int? studiedMinutes,
  int? goalMinutes,
  ReviewPeriod period = ReviewPeriod.day,
  String? summary,
}) {
  return showAppSheet<void>(
    context,
    title: title,
    builder: (_) => _ReviewForm(
      period: period,
      summary: summary,
      done: done,
      undone: undone,
      dropped: dropped,
      review: review,
      onPostponeUndone: onPostponeUndone,
      onSaveReview: onSaveReview,
      decide: decide,
      studiedMinutes: studiedMinutes,
      goalMinutes: goalMinutes,
    ),
  );
}

/// 못 한 일 하나씩 정하기.
class ReviewDecisions {
  const ReviewDecisions({required this.moveOne, required this.hold, required this.drop, required this.undoDrop});

  /// 다음 날 빈 시간(주간 회고는 다음 주 할 일)으로. 옮긴 자리(예: "목 14:00", 시간 없으면 "목")를 돌려줘요. 못 옮기면 null.
  final Future<String?> Function(StudyTask task) moveOne;
  final Future<void> Function(StudyTask task) hold;
  final Future<void> Function(StudyTask task) drop;
  final Future<void> Function(StudyTask task) undoDrop;
}

/// 이 창에서 정한 것.
sealed class _Decision {
  const _Decision();
}

class _Moved extends _Decision {
  const _Moved(this.to);
  final String to;
}

class _Held extends _Decision {
  const _Held();
}

class _Dropped extends _Decision {
  const _Dropped();
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({
    required this.period,
    this.summary,
    required this.done,
    required this.undone,
    required this.dropped,
    required this.review,
    required this.onPostponeUndone,
    required this.onSaveReview,
    this.decide,
    this.studiedMinutes,
    this.goalMinutes,
  });

  final ReviewPeriod period;
  final String? summary;
  final List<StudyTask> done;
  final List<StudyTask> undone;
  final List<StudyTask> dropped;
  final String review;
  final ReviewDecisions? decide;

  /// 옮긴 개수와, 알림이 바뀌었는지(시각이 있던 할 일이나 시각을 받은 할 일이 있었는지).
  final Future<({int moved, bool reminders})> Function() onPostponeUndone;
  final Future<void> Function(String text) onSaveReview;
  final int? studiedMinutes;
  final int? goalMinutes;

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  late final _text = TextEditingController(text: widget.review);
  ({int moved, bool reminders})? _moved;
  bool _busy = false;

  /// 이 창에서 하나씩 정한 못 한 일(할 일 ID → 정한 것).
  final _decided = <String, _Decision>{};

  /// 이 창을 열기 전에 제외했다가 되돌린 할 일.
  final _restored = <String>{};

  List<StudyTask> get _undecided => [
    for (final t in widget.undone)
      if (!_decided.containsKey(t.id)) t,
  ];

  Future<void> _decide(StudyTask t, Future<_Decision?> Function() run) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final d = await run();
      if (d != null && mounted) setState(() => _decided[t.id] = d);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undoDrop(StudyTask t) async {
    final decide = widget.decide;
    if (decide == null || _busy) return;
    setState(() => _busy = true);
    try {
      await decide.undoDrop(t);
      if (mounted) {
        setState(() {
          if (_decided[t.id] is _Dropped) {
            _decided.remove(t.id);
          } else {
            _restored.add(t.id);
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _postpone() async {
    setState(() => _busy = true);
    try {
      final r = await widget.onPostponeUndone();
      if (mounted) {
        setState(() {
          _moved = r;
          for (final t in _undecided) {
            _decided[t.id] = _Moved(widget.period.nextShort);
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    await widget.onSaveReview(_text.text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final studied = widget.studiedMinutes;
    final goal = widget.goalMinutes;
    final period = widget.period;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.summary case final summary?) Text(summary, style: AppType.text(15, weight: FontWeight.w700)),
        // 타이머를 쓴 날만: 집중한 시간(목표를 정했으면 목표와 함께).
        if (studied != null && (studied > 0 || (goal ?? 0) > 0))
          Text(
            (goal ?? 0) > 0
                ? '집중 ${Fmt.hoursMinutes(studied.toDouble())} / 목표 ${Fmt.hoursMinutes(goal!.toDouble())}'
                : '집중 ${Fmt.hoursMinutes(studied.toDouble())}',
            style: AppType.text(15, weight: FontWeight.w700),
          ),
        // 불렛저널 기호: 한 번 보면 시간표 · 기록에서 같은 뜻으로 읽혀요.
        if (widget.undone.isNotEmpty || widget.dropped.isNotEmpty || widget.done.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('× 완료 · > ${period.next} · < 보류 · – 제외', style: AppType.text(13, color: AppColors.inkMuted)),
          ),
        _Section(
          title: '한 일 ${widget.done.length}',
          empty: '아직 완료한 할 일이 없어요',
          children: [for (final t in widget.done) _Line(mark: '×', state: '완료', task: t, faint: true, note: _when(t))],
        ),
        _Section(
          title: '못 한 일 ${widget.undone.length}',
          empty: '다 했어요',
          children: [for (final t in widget.undone) _undoneLine(t)],
        ),
        if (_undecided.isNotEmpty || _moved != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SmoothSize(
              alignment: Alignment.topCenter,
              child: _moved == null
                  ? AppButton(
                      label: _undecided.length == widget.undone.length
                          ? period.all
                          : '남은 ${_undecided.length}개 ${period.rest}',
                      quiet: true,
                      onPressed: _busy ? null : _postpone,
                    )
                  : Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '${_moved!.moved}개를 ${period.next} 옮겼어요.${_moved!.reminders ? ' 알림도 바꿨어요.' : ''}',
                          style: AppType.text(14, weight: FontWeight.w700),
                        ),
                      ),
                    ),
            ),
          ),
        if (widget.dropped.isNotEmpty)
          _Section(
            title: '제외한 일 ${widget.dropped.length}',
            empty: '',
            children: [
              for (final t in widget.dropped)
                _restored.contains(t.id)
                    ? _Line(mark: '•', state: '되돌림', task: t, note: '되돌렸어요')
                    : _Line(
                        mark: '–',
                        state: '제외',
                        task: t,
                        faint: true,
                        strike: true,
                        note: _when(t),
                        trailing: widget.decide == null
                            ? null
                            : _SmallAction(label: '되돌리기', onTap: _busy ? null : () => _undoDrop(t)),
                      ),
            ],
          ),
        const FieldLabel('한 줄 회고'),
        AppTextField(controller: _text, hint: period.hint, maxLength: 200, onSubmitted: (_) => _save()),
        const SizedBox(height: 20),
        AppButton(label: '저장', onPressed: _save),
      ],
    );
  }

  /// 주간 회고에서는 할 일마다 어느 날 것인지 적어요("수요일", 이번 주 할 일은 "날 없이").
  String? _when(StudyTask t) {
    if (widget.period == ReviewPeriod.day) return null;
    final day = t.onDay;
    return t.state == TaskState.week || day == null ? '날 없이' : Fmt.weekday(day);
  }

  Widget _undoneLine(StudyTask t) {
    final decide = widget.decide;
    final period = widget.period;
    return switch (_decided[t.id]) {
      _Moved(:final to) => _Line(mark: '>', state: period.next, task: t, faint: true, note: '$to로 옮겼어요'),
      _Held() => _Line(mark: '<', state: '보류', task: t, faint: true, note: '보류함에 넣었어요'),
      _Dropped() => _Line(
        mark: '–',
        state: '제외',
        task: t,
        faint: true,
        strike: true,
        note: _when(t),
        trailing: decide == null ? null : _SmallAction(label: '되돌리기', onTap: _busy ? null : () => _undoDrop(t)),
      ),
      null => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Line(mark: '•', state: '남음', task: t, note: _when(t)),
          if (decide != null && _moved == null)
            Padding(
              padding: const EdgeInsets.only(left: 22, bottom: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _SmallAction(
                    label: period.next,
                    semanticLabel: '${t.title} ${period.next}',
                    onTap: _busy
                        ? null
                        : () => _decide(t, () async {
                            final to = await decide.moveOne(t);
                            return to == null ? null : _Moved(to);
                          }),
                  ),
                  _SmallAction(
                    label: '보류',
                    semanticLabel: '${t.title} 보류',
                    onTap: _busy
                        ? null
                        : () => _decide(t, () async {
                            await decide.hold(t);
                            return const _Held();
                          }),
                  ),
                  _SmallAction(
                    label: '제외',
                    semanticLabel: '${t.title} 제외',
                    onTap: _busy
                        ? null
                        : () => _decide(t, () async {
                            await decide.drop(t);
                            return const _Dropped();
                          }),
                  ),
                ],
              ),
            ),
        ],
      ),
    };
  }
}

/// 못 한 일 아래의 작은 버튼(다음 날로 · 다음 주로 · 보류 · 제외 · 되돌리기).
class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.label, required this.onTap, this.semanticLabel});
  final String label;
  final String? semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 36),
        child: Material(
          color: AppColors.tile,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(label, maxLines: 1, style: AppType.text(14, weight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.empty, required this.children});
  final String title;
  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(title),
        if (children.isEmpty) Text(empty, style: AppType.text(14, color: AppColors.inkMuted)) else ...children,
      ],
    );
  }
}

/// 기호 하나와 할 일 한 줄. [state]는 읽어 주는 상태 이름(기호는 읽지 않아요).
class _Line extends StatelessWidget {
  const _Line({
    required this.mark,
    required this.state,
    required this.task,
    this.faint = false,
    this.strike = false,
    this.note,
    this.trailing,
  });
  final String mark;
  final String state;
  final StudyTask task;
  final bool faint;
  final bool strike;

  /// 제목 아래 작은 글(예: "목 14:00로 옮겼어요").
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final from = task.movedFrom;
    final day = task.onDay;
    final text = [task.title, if (from != null && day != null) Fmt.moved(from, day)].join('  ·  ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              label: [text, state, ?note].join(', '),
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      mark,
                      style: AppType.text(15, weight: FontWeight.w800, color: AppColors.inkMuted),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          text,
                          style: AppType.text(
                            15,
                            color: faint ? AppColors.inkMuted : AppColors.ink,
                          ).copyWith(decoration: strike ? TextDecoration.lineThrough : null),
                        ),
                        if (note case final note?)
                          Text(
                            note,
                            style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (trailing case final trailing?) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    );
  }
}
