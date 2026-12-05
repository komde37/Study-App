import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';

/// 시와 분을 손가락으로 한 번씩 굴려 고르는 바퀴(삼성·iOS 시계 앱과 같은 방식).
///
/// 시계 다이얼에서 분침을 끌어 맞추는 것보다 빠르게 고를 수 있어요. 분은 5분 단위이고,
/// 정해진 시각이 5분 단위가 아니면(캘린더 일정 시작이 9:44 등) 그 분도 바퀴에 끼워 넣어요.
/// 위아래로 넘어가면 처음으로 돌아가요(23시 다음 0시).
class TimeWheel extends StatefulWidget {
  const TimeWheel({super.key, required this.value, required this.onChanged});

  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  static const height = 132.0;
  static const _itemExtent = 40.0;

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  late List<int> _minutes = _minutesWith(widget.value.minute);
  late final _hour = FixedExtentScrollController(initialItem: widget.value.hour);
  late final _minute = FixedExtentScrollController(initialItem: _minutes.indexOf(widget.value.minute));

  /// 이 바퀴가 보낸 값. 바깥에서 같은 값이 다시 들어오면 굴리지 않아요.
  TimeOfDay? _sent;

  /// 바깥 값으로 굴러가는 중에는 지나가는 칸을 고른 것으로 보내지 않아요.
  int _rolling = 0;

  static List<int> _minutesWith(int extra) => {for (var m = 0; m < 60; m += 5) m, extra}.toList()..sort();

  @override
  void didUpdateWidget(TimeWheel old) {
    super.didUpdateWidget(old);
    final v = widget.value;
    if (v == _sent || v == old.value) return;
    // 바깥에서 바뀐 값(빠른 칩, 일정 붙이기): 그 자리로 굴러가요.
    if (!_minutes.contains(v.minute)) {
      setState(() => _minutes = _minutesWith(v.minute));
      _rolling++;
      _minute.jumpToItem(_nearest(_minute.selectedItem, _minutes.indexOf(v.minute), _minutes.length));
      _rolling--;
    } else {
      _roll(_minute, _minutes.indexOf(v.minute), _minutes.length);
    }
    _roll(_hour, v.hour, 24);
  }

  /// 돌고 도는 바퀴에서 지금 자리와 가장 가까운, 같은 값을 가진 자리.
  static int _nearest(int current, int target, int count) {
    final base = current - current % count;
    var best = base + target;
    for (final c in [best - count, best + count]) {
      if ((c - current).abs() < (best - current).abs()) best = c;
    }
    return best;
  }

  void _roll(FixedExtentScrollController c, int target, int count) {
    if (!c.hasClients) return;
    final to = _nearest(c.selectedItem, target, count);
    if (to == c.selectedItem) return;
    final duration = Motion.of(context, Motion.medium);
    _rolling++;
    if (duration == Duration.zero) {
      c.jumpToItem(to);
      _rolling--;
      return;
    }
    c.animateToItem(to, duration: duration, curve: Motion.emphasized).whenComplete(() => _rolling--);
  }

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  void _send({int? hour, int? minute}) {
    if (_rolling > 0) return;
    final v = TimeOfDay(hour: hour ?? widget.value.hour, minute: minute ?? widget.value.minute);
    if (v == widget.value) return;
    HapticFeedback.selectionClick();
    _sent = v;
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: TimeWheel.height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 고른 줄 바탕.
          Container(
            height: TimeWheel._itemExtent,
            decoration: BoxDecoration(color: AppColors.tile, borderRadius: BorderRadius.circular(AppRadius.pill)),
          ),
          // 위아래 끝은 흐려지며 사라져요.
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
              stops: [0, 0.3, 0.7, 1],
            ).createShader(rect),
            child: Row(
              children: [
                Expanded(
                  child: _Wheel(
                    controller: _hour,
                    count: 24,
                    label: (i) => '${i % 24}'.padLeft(2, '0'),
                    semantics: '시',
                    onSelected: (i) => _send(hour: i % 24),
                  ),
                ),
                Text(':', style: AppType.number(22)),
                Expanded(
                  child: _Wheel(
                    controller: _minute,
                    count: _minutes.length,
                    label: (i) => '${_minutes[i % _minutes.length]}'.padLeft(2, '0'),
                    semantics: '분',
                    onSelected: (i) => _send(minute: _minutes[i % _minutes.length]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Wheel extends StatelessWidget {
  const _Wheel({
    required this.controller,
    required this.count,
    required this.label,
    required this.semantics,
    required this.onSelected,
  });

  final FixedExtentScrollController controller;
  final int count;
  final String Function(int index) label;
  final String semantics;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semantics,
      child: ListWheelScrollView.useDelegate(
        controller: controller,
        itemExtent: TimeWheel._itemExtent,
        diameterRatio: 1.6,
        perspective: 0.004,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: onSelected,
        childDelegate: ListWheelChildLoopingListDelegate(
          children: [
            for (var i = 0; i < count; i++)
              Center(
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Text(label(i), style: AppType.number(22)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
