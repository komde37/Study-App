import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../design/widgets/progress_ring.dart';
import '../../../design/widgets/square_tile.dart';
import '../../../domain/condition_score.dart';
import '../../../domain/focus_window.dart';
import '../../../domain/format.dart';
import '../../../domain/models.dart';
import '../home_state.dart';

/// 컨디션: 검은 타일, 점수 링.
class ConditionTile extends StatelessWidget {
  const ConditionTile({
    super.key,
    required this.size,
    required this.condition,
    required this.accent,
    this.prompt,
    this.onTap,
  });

  final double size;
  final ConditionResult condition;
  final Color accent;

  /// 건강앱을 아직 쓸 수 없을 때 점수 대신 보여 줄 말(예: "건강 앱 연결").
  final String? prompt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final prompt = this.prompt;
    final score = prompt == null ? condition.score : null;
    final summary = prompt ?? condition.summary;
    final ring = (size * 0.48).clamp(64.0, 96.0);
    return SquareTile(
      size: size,
      color: AppColors.strong,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: score == null ? '컨디션, $summary' : '컨디션 $score점, $summary',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.monitor_heart_outlined, size: 16, color: accent),
                const SizedBox(width: 6),
                Text('컨디션', style: AppType.text(13, color: AppColors.onStrongMuted)),
              ],
            ),
            Center(
              child: ProgressRing(
                size: ring,
                value: (score ?? 0) / 100,
                strokeWidth: ring * 0.095,
                color: accent,
                trackColor: AppColors.trackOnStrong,
                child: prompt != null
                    ? Icon(Icons.add_link_rounded, size: ring * 0.36, color: AppColors.onStrong)
                    : (score == null
                          ? Text('—', style: AppType.number(ring * 0.36, color: AppColors.onStrong))
                          : CountUp(
                              value: score,
                              style: AppType.number(ring * 0.36, color: AppColors.onStrong),
                              duration: const Duration(milliseconds: 1100),
                            )),
              ),
            ),
            Swap(
              value: summary,
              alignment: Alignment.centerLeft,
              child: Text(
                summary,
                style: AppType.text(14, weight: FontWeight.w700, color: AppColors.onStrong),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 지금 할 일: 과목 색 타일.
///
/// 오른쪽 아래 링 위로 0·1이 피어오르고(ZEN.COM), 링을 누르면 시작·완료·미루기 세 버튼으로 쪼개져요.
/// 타일의 다른 곳을 누르면 예전처럼 바로 타이머를 재요(펼친 상태에서는 접혀요).
class NowTile extends StatefulWidget {
  const NowTile({
    super.key,
    required this.size,
    required this.task,
    required this.subject,
    required this.isFocusTime,
    this.onTap,
    this.onDone,
    this.onPostpone,
    this.emptyText = '오늘 할 일을\n다 했어요',
    this.onEmptyTap,
  });

  final double size;
  final StudyTask? task;
  final Subject? subject;
  final bool isFocusTime;

  /// 할 일이 있을 때 누르면(타이머 시작).
  final VoidCallback? onTap;

  /// 링을 펼쳐 "완료"·"미루기"를 눌렀을 때. 둘 다 없으면 링 대신 재생 단추만 보여요.
  final VoidCallback? onDone;
  final VoidCallback? onPostpone;

  /// 할 일이 없을 때 보여 줄 말과, 누르면 할 일(예: 할 일 추가).
  final String emptyText;
  final VoidCallback? onEmptyTap;

  @override
  State<NowTile> createState() => _NowTileState();
}

class _NowTileState extends State<NowTile> with SingleTickerProviderStateMixin {
  // ZEN.COM 녹화에서 잰 시간표: 약 0.73초(겹친 덩어리 → 벌어짐 → 아이콘 → 라벨).
  late final AnimationController _split = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 730),
    reverseDuration: const Duration(milliseconds: 360),
  );

  static const _ring = 40.0;
  static const _circle = 38.0;

  bool get _expanded => _split.status == AnimationStatus.forward || _split.status == AnimationStatus.completed;
  bool get _hasActions => widget.onTap != null && (widget.onDone != null || widget.onPostpone != null);

  @override
  void didUpdateWidget(NowTile old) {
    super.didUpdateWidget(old);
    if (old.task?.id != widget.task?.id) _split.value = 0;
  }

  @override
  void dispose() {
    _split.dispose();
    super.dispose();
  }

  void _toggle() {
    HapticFeedback.mediumImpact();
    _split
      ..duration = Motion.of(context, const Duration(milliseconds: 730))
      ..reverseDuration = Motion.of(context, const Duration(milliseconds: 360));
    _expanded ? _split.reverse() : _split.forward();
  }

  void _run(VoidCallback? action) {
    if (action == null) return;
    HapticFeedback.lightImpact();
    _split.reverse();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final s = widget.subject;
    final size = widget.size;
    if (t == null || s == null) {
      return SquareTile(
        size: size,
        color: AppColors.tile,
        radius: AppRadius.bigTile,
        padding: AppSpace.bigTilePadding,
        onTap: widget.onEmptyTap,
        semanticLabel: '지금 할 일 없음, ${widget.emptyText.replaceAll('\n', ' ')}',
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.onEmptyTap != null) ...[
                const Icon(Icons.add_circle_rounded, size: 32, color: AppColors.ink),
                const SizedBox(height: 8),
              ],
              // 줄은 문구의 줄바꿈대로 두고, 큰 글씨에서 칸이 모자라면 통째로 줄여요.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.emptyText,
                  textAlign: TextAlign.center,
                  style: AppType.text(17, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _split,
      builder: (context, _) {
        final v = _split.value;
        final inner = size - AppSpace.bigTilePadding * 2;
        return SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _tile(t, s, v),
              if (_hasActions) ...[
                Positioned(
                  right: AppSpace.bigTilePadding,
                  bottom: AppSpace.bigTilePadding,
                  child: _Ring(t: v, onTap: _toggle),
                ),
                if (v > 0)
                  Positioned(
                    left: AppSpace.bigTilePadding,
                    right: AppSpace.bigTilePadding,
                    bottom: AppSpace.bigTilePadding,
                    child: Opacity(
                      opacity: (v / 0.12).clamp(0.0, 1.0),
                      child: SplitActions(
                        t: v,
                        circle: _circle,
                        spacing: (inner - _circle) / 2,
                        fill: AppColors.onStrong,
                        iconColor: s.palette.main,
                        labelColor: AppColors.onStrong,
                        // 링 자리(오른쪽 아래)에서 겹친 채 출발해 제자리로 벌어져요.
                        // 링 상자(지름+4)의 가운데 → 가운데 원의 가운데까지 거리.
                        origin: Offset(inner / 2 - (_ring + 4) / 2, (_circle + 22) - (_ring + 4) / 2 - _circle / 2),
                        actions: [
                          (Icons.play_arrow_rounded, '시작', () => _run(widget.onTap)),
                          if (widget.onDone != null) (Icons.check_rounded, '완료', () => _run(widget.onDone)),
                          if (widget.onPostpone != null && t.start != null)
                            (Icons.update_rounded, '미루기', () => _run(widget.onPostpone)),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _tile(StudyTask t, Subject s, double v) {
    final main = s.palette.main;
    final start = t.start;
    final size = widget.size;
    final fadeOut = (1 - v / 0.4).clamp(0.0, 1.0);
    return SquareTile(
      size: size,
      color: main,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      // 펼친 상태에서 빈 곳을 누르면 접히고, 접힌 상태에서 누르면 타이머를 재요.
      onTap: _expanded ? _toggle : widget.onTap,
      semanticLabel: [
        '지금 할 일',
        s.name,
        t.title,
        if (start != null) '${Fmt.time(start)} 시작',
        if (widget.isFocusTime) '집중이 잘 되는 시간',
      ].join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.onStrong,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    '지금',
                    style: AppType.text(12, weight: FontWeight.w700, color: main),
                  ),
                ),
                const Spacer(),
                if (widget.isFocusTime) const Icon(Icons.bolt, size: 18, color: AppColors.onStrong),
              ],
            ),
            Flexible(
              child: Opacity(
                opacity: fadeOut,
                child: ScaleDownBox(
                  width: size - AppSpace.bigTilePadding * 2,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: AppType.text(13, color: AppColors.onStrong.withValues(alpha: 0.85))),
                      const SizedBox(height: 2),
                      Text(
                        _shortTitle(t.title, s.name),
                        style: AppType.text(22, weight: FontWeight.w800, color: AppColors.onStrong),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              height: _ring,
              child: Row(
                children: [
                  if (start != null)
                    Opacity(
                      opacity: fadeOut,
                      child: Text(Fmt.time(start), style: AppType.number(16, color: AppColors.onStrong)),
                    ),
                  const Spacer(),
                  // 링이 없을 때(시안 비교용)는 예전처럼 재생 단추를 그려요.
                  if (!_hasActions)
                    Container(
                      width: _ring,
                      height: _ring,
                      decoration: const BoxDecoration(color: AppColors.onStrong, shape: BoxShape.circle),
                      child: Icon(Icons.play_arrow_rounded, color: main, size: 22),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "행정법 기출 2회독"처럼 과목 이름으로 시작하면 위에 과목이 이미 있으니 빼요.
String _shortTitle(String title, String subjectName) {
  if (title.startsWith('$subjectName ')) return title.substring(subjectName.length + 1);
  return title;
}

/// 흰 링 버튼. 쉬는 동안 위로 0·1이 피어오르고, 누르면 꽉 찬 원이 되며 쪼개질 준비를 해요.
class _Ring extends StatelessWidget {
  const _Ring({required this.t, required this.onTap});

  final double t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const d = _NowTileState._ring;
    final fill = (t / 0.12).clamp(0.0, 1.0);
    return Semantics(
      button: true,
      label: t > 0.5 ? '할 일 동작 접기' : '할 일 동작 펼치기: 시작, 완료, 미루기',
      excludeSemantics: true,
      // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: d + 4,
          height: d + 4,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (t == 0)
                const Positioned(
                  left: -6,
                  right: -6,
                  bottom: d - 2,
                  height: 34,
                  child: FloatingDigits(color: Color(0xE6FFFFFF)),
                ),
              Opacity(
                opacity: (1 - t / 0.18).clamp(0.0, 1.0),
                child: Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.lerp(const Color(0x00FFFFFF), AppColors.onStrong, fill),
                    border: Border.all(color: AppColors.onStrong, width: 4),
                  ),
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: Color.lerp(AppColors.onStrong, const Color(0x00FFFFFF), fill),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 타이머가 도는 중: 과목 색 타일에 지난 시간이 1초마다 바뀌어요. 누르면 멈춰요.
class RunningTile extends StatefulWidget {
  const RunningTile({
    super.key,
    required this.size,
    required this.session,
    required this.subject,
    required this.taskTitle,
    required this.clock,
    required this.onStop,
  });

  final double size;
  final StudySession session;
  final Subject? subject;
  final String? taskTitle;
  final DateTime Function() clock;
  final VoidCallback onStop;

  @override
  State<RunningTile> createState() => _RunningTileState();
}

class _RunningTileState extends State<RunningTile> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subject;
    final main = s?.palette.main ?? AppColors.strong;
    final elapsed = widget.clock().difference(widget.session.start);
    final text = Fmt.elapsed(elapsed);
    return SquareTile(
      size: widget.size,
      color: main,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: widget.onStop,
      semanticLabel: '${s?.name ?? '공부'} 타이머 $text, 누르면 멈춰요',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: AppColors.onStrong, borderRadius: BorderRadius.circular(AppRadius.pill)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Pulse(color: main, size: 6),
                  const SizedBox(width: 5),
                  Text(
                    '공부 중',
                    style: AppType.text(12, weight: FontWeight.w700, color: main),
                  ),
                ],
              ),
            ),
            // 좁은 폰·큰 글씨에서 칸이 모자라면 제목과 시계를 통째로 줄여요(시계가 짧아 줄지 않을 때도 넘치지 않게).
            Flexible(
              child: ScaleDownBox(
                width: widget.size - AppSpace.bigTilePadding * 2,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.taskTitle ?? s?.name ?? '',
                      style: AppType.text(13, color: AppColors.onStrong.withValues(alpha: 0.85)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      // 바뀐 자리만 한 칸씩 굴러가요(1초마다 끝자리만). 따로 그리는 층이라 매초 홈 전체를 다시 그리지 않아요.
                      child: RepaintBoundary(
                        child: RollingText(text, style: AppType.number(30, color: AppColors.onStrong)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: AppColors.onStrong, shape: BoxShape.circle),
                child: Icon(Icons.stop_rounded, color: main, size: 22),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 오늘 일정: 남은 할 일과 캘린더 일정. 과목을 고르면 그 과목 할 일.
class AgendaTile extends StatelessWidget {
  const AgendaTile({
    super.key,
    required this.size,
    required this.title,
    required this.doneCount,
    required this.totalCount,
    required this.entries,
    required this.subjectOf,
    required this.onToggle,
    this.onAdd,
    this.onEdit,
    this.emptyText = '남은 일정이 없어요',
    this.calendarPrompt,
    this.onCalendarTap,
    this.onTitleTap,
    this.day,
  });

  /// 제목을 눌렀을 때(과목별로 보기). 없으면 제목은 글자만이에요.
  final VoidCallback? onTitleTap;

  /// 보여 주는 날. 그날 밖으로 이어지는 일정은 그날 몫만 말해요("~9시", "23시~").
  final DateTime? day;

  final double size;
  final String title;
  final int doneCount;
  final int totalCount;
  final List<AgendaEntry> entries;
  final Subject? Function(String id) subjectOf;
  final ValueChanged<String> onToggle;

  /// 머리의 + 버튼. 없으면 버튼을 숨겨요.
  final VoidCallback? onAdd;

  /// 할 일을 길게 누르면 고치기.
  final ValueChanged<String>? onEdit;
  final String emptyText;

  /// 캘린더를 아직 못 읽을 때 맨 아래 줄에 보여 줄 안내. 줄이 남을 때만 보여요.
  final String? calendarPrompt;
  final VoidCallback? onCalendarTap;

  static const _rowHeight = 26.0;
  static const _headerHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      child: LayoutBuilder(
        builder: (context, c) {
          // 제목 줄은 20, 큰 글씨면 글 높이만큼(잘리지 않게).
          final header = math.max(_headerHeight, MediaQuery.textScalerOf(context).scale(13) * 1.25);
          final fit = ((c.maxHeight - header - 6) / _rowHeight).floor().clamp(0, 6);
          final prompt = calendarPrompt;
          final showPrompt = prompt != null && entries.length < fit;
          final shown = entries.take(fit).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: header,
                child: Row(
                  children: [
                    Expanded(child: _title()),
                    Semantics(
                      label: '$totalCount개 중 $doneCount개 완료',
                      excludeSemantics: true,
                      child: Swap(
                        value: '$doneCount/$totalCount',
                        alignment: Alignment.centerRight,
                        child: Text(
                          '$doneCount/$totalCount',
                          style: AppType.number(13, weight: FontWeight.w500, color: AppColors.inkMuted),
                        ),
                      ),
                    ),
                    if (onAdd != null) ...[
                      const SizedBox(width: 6),
                      Semantics(
                        container: true,
                        button: true,
                        label: '할 일 추가',
                        excludeSemantics: true,
                        onTap: onAdd,
                        child: InkResponse(
                          onTap: onAdd,
                          radius: 18,
                          child: const Icon(Icons.add_circle_rounded, size: 20, color: AppColors.ink),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              // 줄이 들고 날 때 높이가 접히고 펼쳐져요. 바뀌는 동안 잠깐 넘치는 높이는 잘라서 감춰요.
              Expanded(
                child: AnimatedSwitcher(
                  duration: Motion.of(context, Motion.medium),
                  layoutBuilder: (current, previous) =>
                      Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                  child: shown.isEmpty
                      ? Center(
                          key: const ValueKey('empty'),
                          child: Text(
                            emptyText,
                            textAlign: TextAlign.center,
                            style: AppType.text(13, color: AppColors.inkMuted),
                          ),
                        )
                      : ClipRect(
                          key: const ValueKey('rows'),
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            maxHeight: double.infinity,
                            child: AnimatedKeyedColumn(
                              children: [
                                for (final e in shown)
                                  SizedBox(
                                    key: ValueKey(e.task?.id ?? 'event:${e.event!.id}'),
                                    height: _rowHeight,
                                    child: _AgendaRow(
                                      entry: e,
                                      day: day,
                                      subjectOf: subjectOf,
                                      onToggle: onToggle,
                                      onEdit: onEdit,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
              if (showPrompt)
                SizedBox(
                  height: _rowHeight,
                  child: _PromptRow(label: prompt, onTap: onCalendarTap),
                ),
            ],
          );
        },
      ),
    );
  }

  /// 제목. 누를 수 있으면 옆에 ▾를 붙여 과목별 보기를 열어요.
  Widget _title() {
    final text = Swap(
      value: title,
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: AppType.text(13, weight: FontWeight.w700),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final tap = onTitleTap;
    if (tap == null) return Align(alignment: Alignment.centerLeft, child: text);
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        button: true,
        hint: '과목별로 보기',
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: text),
              const Icon(Icons.expand_more_rounded, size: 18, color: AppColors.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.entry, required this.subjectOf, required this.onToggle, this.onEdit, this.day});

  final AgendaEntry entry;
  final Subject? Function(String id) subjectOf;
  final ValueChanged<String> onToggle;
  final ValueChanged<String>? onEdit;
  final DateTime? day;

  @override
  Widget build(BuildContext context) {
    final event = entry.event;
    if (event != null) {
      return Semantics(
        label: event.allDay
            ? '캘린더 일정 ${event.title}, 종일'
            : '캘린더 일정 ${event.title}, ${Fmt.time(event.start)}부터 ${Fmt.time(event.end)}까지',
        excludeSemantics: true,
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined, size: 15, color: AppColors.inkMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${event.title} ${Fmt.span(event.start, event.end, allDay: event.allDay, day: day)}',
                style: AppType.text(13, color: AppColors.inkMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    final task = entry.task!;
    final color = subjectOf(task.subjectId)?.palette.main ?? AppColors.inkMuted;
    final edit = onEdit;
    return Semantics(
      checked: task.done,
      label: task.title,
      excludeSemantics: true,
      onTap: () => onToggle(task.id),
      onLongPress: edit == null ? null : () => edit(task.id),
      child: InkWell(
        onTap: () => onToggle(task.id),
        onLongPress: edit == null ? null : () => edit(task.id),
        borderRadius: BorderRadius.circular(6),
        child: Row(
          children: [
            AnimatedContainer(
              duration: Motion.of(context, Motion.short),
              curve: Motion.standard,
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: task.done ? color : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: color, width: 2),
              ),
              // 체크는 살짝 넘치게 튀어나오고, 풀 때는 빠르게 줄어들어요.
              child: AnimatedScale(
                scale: task.done ? 1 : 0,
                duration: Motion.of(context, Motion.medium),
                curve: task.done ? Motion.springy : Curves.easeIn,
                child: task.done ? const Icon(Icons.check, size: 12, color: AppColors.onStrong) : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                task.title,
                style: AppType.text(
                  13,
                  color: task.done ? AppColors.inkFaint : AppColors.ink,
                ).copyWith(decoration: task.done ? TextDecoration.lineThrough : null),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "캘린더 일정 불러오기" 같은 안내 한 줄.
class _PromptRow extends StatelessWidget {
  const _PromptRow({required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Row(
          children: [
            const Icon(Icons.event_available_rounded, size: 16, color: AppColors.ink),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: AppType.text(13, weight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 집중 시간대: 내 기록으로 계산한 시간대별 막대.
class FocusTile extends StatelessWidget {
  const FocusTile({
    super.key,
    required this.size,
    required this.focus,
    required this.minutesByHour,
    required this.nowHour,
    required this.accent,
    this.onTap,
  });

  final double size;
  final FocusWindow? focus;
  final List<int> minutesByHour;
  final int nowHour;
  final Color accent;
  final VoidCallback? onTap;

  /// 막대로 보여 줄 시간 범위(8시~23시).
  static const firstHour = 8;
  static const lastHour = 23;

  @override
  Widget build(BuildContext context) {
    final f = focus;
    final hours = [for (var h = firstHour; h <= lastHour; h++) h];
    final maxMinutes = hours.map((h) => minutesByHour[h]).fold<int>(1, (a, b) => a > b ? a : b);
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: f == null ? '집중 시간대, 아직 기록이 없어요' : '집중 시간대 ${f.startHour}시부터 ${f.endHour}시',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('집중 시간대', style: AppType.text(13, weight: FontWeight.w700)),
            // 좁은 폰·큰 글씨에서도 두 줄로 넘어가지 않고 한 줄 안에서 작아져요.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Swap(
                value: f?.label ?? '',
                alignment: Alignment.centerLeft,
                child: Text(
                  f?.label ?? '기록 모으는 중',
                  maxLines: 1,
                  style: f == null
                      ? AppType.text(15, weight: FontWeight.w700, color: AppColors.inkMuted)
                      : AppType.number(24),
                ),
              ),
            ),
            SizedBox(
              height: 56,
              // 처음 보일 때 막대가 왼쪽(아침)부터 차례로 자라요.
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Motion.of(context, const Duration(milliseconds: 1100)),
                builder: (context, grow, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < hours.length; i++) ...[
                      Expanded(
                        child: _Bar(
                          ratio: (minutesByHour[hours[i]] / maxMinutes).clamp(0.08, 1.0),
                          grow: Motion.emphasized.transform(((grow - i * 0.035) / 0.45).clamp(0.0, 1.0)),
                          color: hours[i] == nowHour
                              ? accent
                              : (f != null && f.containsHour(hours[i]) ? AppColors.strong : AppColors.barIdle),
                        ),
                      ),
                      if (i != hours.length - 1) const SizedBox(width: 3),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 집중 시간대 막대 하나. 값이 바뀌면 그 높이로, 색이 바뀌면 그 색으로 부드럽게 옮겨 가요.
class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.grow, required this.color});

  final double ratio;
  final double grow;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: ratio),
      duration: Motion.of(context, Motion.medium),
      curve: Motion.emphasized,
      builder: (context, r, child) => FractionallySizedBox(heightFactor: r * grow, child: child),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.medium),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
    );
  }
}
