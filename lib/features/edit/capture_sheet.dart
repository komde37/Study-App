import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../domain/quick_capture.dart';

/// 저장하는 쪽. 할 일이면 [subjectId] 분류로 저장해요(null이면 분류 없이).
typedef SaveCapture = Future<void> Function(Capture capture, CaptureKind kind, String? subjectId);

/// 빠르게 적기: 입력창 하나로 할 일 · 일정 · 메모 · 생각을 적어요(불렛저널).
///
/// 적고 나면 창이 닫히지 않고 비워져서 바로 다음 줄을 적을 수 있어요. 아래로 밀거나 바깥을 누르면 닫혀요.
Future<void> showCaptureSheet(
  BuildContext context, {
  required List<Subject> subjects,
  required DateTime day,
  required DateTime now,
  required SaveCapture onSave,
  String initialText = '',
}) {
  return showAppSheet<void>(
    context,
    title: '빠르게 적기',
    builder: (_) => _CaptureForm(subjects: subjects, day: day, now: now, onSave: onSave, initialText: initialText),
  );
}

class _CaptureForm extends StatefulWidget {
  const _CaptureForm({
    required this.subjects,
    required this.day,
    required this.now,
    required this.onSave,
    this.initialText = '',
  });
  final List<Subject> subjects;

  /// 처음 채워 둘 글(예: 캘린더 탭 "이번 주 할 일 추가"는 "이번 주 ").
  final String initialText;

  /// 날짜 말이 없을 때의 날(고른 날).
  final DateTime day;
  final DateTime now;
  final SaveCapture onSave;

  @override
  State<_CaptureForm> createState() => _CaptureFormState();
}

class _CaptureFormState extends State<_CaptureForm> {
  late final _text = TextEditingController(text: widget.initialText);
  final _focus = FocusNode();
  CaptureKind _kind = CaptureKind.task;

  /// 고른 분류. 기본은 분류 없음이에요(할 일은 무엇이든 적어요).
  String? _subjectId;

  /// 사용자가 분류를 직접 골랐으면(없음 포함), 내용 속 분류 이름보다 그걸 따라요.
  bool _subjectPicked = false;
  bool _saving = false;
  int _saved = 0;
  String? _last;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Capture get _capture => parseCapture(
    _text.text,
    today: widget.day,
    subjects: [for (final s in widget.subjects) (s.id, s.name)],
    defaultKind: _kind,
  );

  /// 맨 앞 기호가 있으면 그 종류, 없으면 고른 종류.
  CaptureKind _kindOf(Capture c) => c.kind ?? _kind;

  String? _subjectOf(Capture c) => _subjectPicked ? _subjectId : (c.subjectId ?? _subjectId);

  /// 종류마다 적을 수 있는 글자 수(저장하는 칸과 같아요: 할 일 제목 60, 그 밖은 200).
  static int _limitOf(CaptureKind kind) => kind == CaptureKind.task ? 60 : 200;

  /// 메모로 길게 적고 할 일로 바꾸면 칸의 글자 수 제한이 줄어도 이미 적은 글은 남아요. 그때는 적지 않아요.
  static bool _tooLong(Capture c, CaptureKind kind) => c.text.characters.length > _limitOf(kind);

  Future<void> _save() async {
    final c = _capture;
    final kind = _kindOf(c);
    if (c.text.isEmpty || _saving || _tooLong(c, kind)) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(c, kind, kind == CaptureKind.task ? _subjectOf(c) : null);
      // "이번 주 "처럼 채워 두고 연 창이면 다음 줄도 같은 말로 시작해요.
      _text.text = widget.initialText;
      setState(() {
        _saved++;
        _last = '${kind.mark} ${c.text}';
        // 기호로 바꾼 종류는 다음 줄에도 이어져요.
        _kind = kind;
      });
      _focus.requestFocus();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 읽은 결과: "내일 15:00–17:00 · 일정".
  String _preview(Capture c, CaptureKind kind) {
    final parts = <String>[];
    final day = Fmt.dayName(c.day, DateTime(widget.now.year, widget.now.month, widget.now.day));
    final start = c.start;
    final end = c.end;
    final thisWeek = DateTime(widget.now.year, widget.now.month, widget.now.day - widget.now.weekday + 1);
    if (c.week && kind == CaptureKind.task) {
      final week = c.day == thisWeek
          ? '이번 주'
          : c.day == DateTime(thisWeek.year, thisWeek.month, thisWeek.day + 7)
          ? '다음 주'
          : '${c.day.month}월 ${c.day.day}일 주';
      parts.add('$week · 날짜 없이');
    } else if (start != null) {
      parts.add('$day ${Fmt.time(start)}${end != null ? '–${Fmt.time(end)}' : ''}');
    } else if (kind == CaptureKind.task || kind == CaptureKind.event || c.day != widget.day) {
      parts.add('$day · 시간 없이');
    } else {
      parts.add(day);
    }
    if (kind == CaptureKind.task) {
      final s = widget.subjects.where((s) => s.id == _subjectOf(c)).firstOrNull;
      parts.add(s == null ? '할 일' : '${s.name} 할 일');
    } else {
      parts.add(kind.label);
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = _capture;
    final kind = _kindOf(c);
    final subjectId = _subjectOf(c);
    final tooLong = _tooLong(c, kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _text,
          focusNode: _focus,
          hint: '예: 내일 3시 치과 · 보고서 초안 · ! 떠오른 생각',
          autofocus: true,
          maxLength: _limitOf(kind),
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 8),
        // 읽은 결과를 바로 보여 줘서 날짜·시각을 잘못 읽었으면 바로 고칠 수 있어요.
        SmoothSize(
          alignment: Alignment.topLeft,
          child: c.text.isEmpty
              ? Text('맨 앞에 • 할 일  ○ 일정  – 메모  ! 생각', style: AppType.text(13, color: AppColors.inkMuted))
              : tooLong
              ? Semantics(
                  liveRegion: true,
                  child: Text(
                    '${kind == CaptureKind.task ? '할 일은 ' : ''}${_limitOf(kind)}자까지예요 · 지금 ${c.text.characters.length}자',
                    style: AppType.text(13, weight: FontWeight.w700, color: AppColors.alert),
                  ),
                )
              : Semantics(
                  liveRegion: true,
                  child: Text(
                    _preview(c, kind),
                    style: AppType.text(13, weight: FontWeight.w700, color: AppColors.ink),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in CaptureKind.values)
              PillChoice(
                label: '${k.mark} ${k.label}',
                selected: kind == k,
                onTap: () {
                  // 기호로 정한 종류를 바꾸면 기호도 지워요.
                  final sym = RegExp(r'^\s*[•*○@\-–!]\s*').firstMatch(_text.text);
                  if (sym != null) _text.text = _text.text.substring(sym.end);
                  setState(() => _kind = k);
                },
              ),
          ],
        ),
        // 분류를 만들어 둔 사람만 골라요. 고르지 않아도 돼요.
        if (kind == CaptureKind.task && widget.subjects.isNotEmpty) ...[
          const FieldLabel('분류 (고르지 않아도 돼요)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillChoice(
                label: '분류 없음',
                selected: subjectId == null,
                onTap: () => setState(() {
                  _subjectId = null;
                  _subjectPicked = true;
                }),
              ),
              for (final s in widget.subjects)
                PillChoice(
                  label: s.name,
                  selected: s.id == subjectId,
                  color: s.palette.main,
                  tint: s.palette.tint,
                  onTap: () => setState(() {
                    _subjectId = s.id;
                    _subjectPicked = true;
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        AppButton(label: '적기', onPressed: c.text.isEmpty || tooLong || _saving ? null : _save),
        if (_last != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                '적었어요($_saved) · $_last',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.text(13, color: AppColors.inkMuted),
              ),
            ),
          ),
      ],
    );
  }
}
