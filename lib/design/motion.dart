import 'package:material_ui/material_ui.dart';

/// 앱 전체의 움직임 규칙. 시간과 곡선은 여기서만 정해요.
abstract final class Motion {
  static const quick = Duration(milliseconds: 160);
  static const short = Duration(milliseconds: 240);
  static const medium = Duration(milliseconds: 360);
  static const long = Duration(milliseconds: 700);
  static const entrance = Duration(milliseconds: 1000);

  /// 머티리얼 3 "강조 감속": 빠르게 출발해 길게 미끄러지듯 멈춰요.
  static const emphasized = Cubic(0.05, 0.7, 0.1, 1.0);

  /// 머티리얼 3 "표준".
  static const standard = Cubic(0.2, 0.0, 0.0, 1.0);

  /// 살짝 넘쳤다 돌아오는 스프링 느낌.
  static const springy = Curves.easeOutBack;

  /// 기기에서 "동작 줄이기"(애니메이션 끄기)를 켰는지.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  /// 동작 줄이기를 켰으면 0, 아니면 [d].
  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}

/// 누르면 살짝 작아졌다가 놓으면 스프링처럼 돌아와요. 안쪽의 InkWell 탭은 그대로 동작해요.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = 0.96});

  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool pressed = false;
  Offset? downAt;

  void _set(bool value) {
    if (pressed != value) setState(() => pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        downAt = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        // 스크롤하려고 끄는 중이면 눌림을 풀어요.
        if (downAt != null && (e.position - downAt!).distance > 10) _set(false);
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: pressed ? widget.scale : 1,
        duration: Motion.of(
          context,
          pressed
              ? const Duration(milliseconds: 110)
              : const Duration(milliseconds: 320),
        ),
        curve: pressed ? Curves.easeOut : Motion.springy,
        child: widget.child,
      ),
    );
  }
}

/// 첫 화면 진입 때 순서대로 떠오르게 해요. [animation] 하나를 여러 조각이 [index]로 나눠 써요.
class StaggerIn extends StatefulWidget {
  const StaggerIn({
    super.key,
    required this.animation,
    required this.index,
    required this.child,
    this.offset = 20,
  });

  final Animation<double> animation;
  final int index;
  final Widget child;
  final double offset;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn> {
  late CurvedAnimation curve = _make();

  CurvedAnimation _make() {
    final start = (widget.index * 0.07).clamp(0.0, 0.55);
    final end = (start + 0.45).clamp(0.0, 1.0);
    return CurvedAnimation(
      parent: widget.animation,
      curve: Interval(start, end, curve: Motion.emphasized),
    );
  }

  @override
  void didUpdateWidget(StaggerIn old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation || old.index != widget.index) {
      curve.dispose();
      curve = _make();
    }
  }

  @override
  void dispose() {
    curve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: curve,
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, (1 - curve.value) * widget.offset),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// 값이 바뀌면 이전 것은 위로 사라지고 새것은 아래에서 올라와요(숫자·짧은 글자용).
class Swap extends StatelessWidget {
  const Swap({
    super.key,
    required this.value,
    required this.child,
    this.alignment = Alignment.center,
    this.duration = Motion.short,
    this.distance = 0.45,
  });

  /// 바뀌었는지 판단하는 값.
  final Object value;
  final Widget child;
  final Alignment alignment;
  final Duration duration;
  final double distance;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, duration),
      switchInCurve: Motion.emphasized,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: alignment,
        clipBehavior: Clip.none,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey(value);
        final offset = Tween<Offset>(
          begin: Offset(0, incoming ? distance : -distance),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offset, child: child),
        );
      },
      child: KeyedSubtree(key: ValueKey(value), child: child),
    );
  }
}

/// 글자마다 따로 굴러가며 바뀌어요(타이머 시계처럼 일부 자리만 바뀌는 숫자용).
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < text.length; i++)
          Swap(
            key: ValueKey('pos${text.length - i}'),
            value: text[i],
            duration: Motion.short,
            distance: 0.6,
            child: Text(text[i], style: style),
          ),
      ],
    );
  }
}

/// 숫자가 0(또는 이전 값)에서 목표 값까지 올라가요.
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    required this.style,
    this.duration = Motion.long,
  });

  final int value;
  final TextStyle style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: Motion.of(context, duration),
      curve: Motion.emphasized,
      builder: (context, v, _) => Text('${v.round()}', style: style),
    );
  }
}

/// 열쇠(Key)가 붙은 자식들이 들어오고 나갈 때 높이가 부드럽게 펼쳐지고 접혀요.
class AnimatedKeyedColumn extends StatefulWidget {
  const AnimatedKeyedColumn({super.key, required this.children});

  /// 각 자식에는 서로 다른 Key가 있어야 해요.
  final List<Widget> children;

  @override
  State<AnimatedKeyedColumn> createState() => _AnimatedKeyedColumnState();
}

class _Entry {
  _Entry(this.key, this.child, this.controller)
    : curve = CurvedAnimation(parent: controller, curve: Motion.standard);

  final Key key;
  Widget child;
  final AnimationController controller;
  final CurvedAnimation curve;
  bool removing = false;

  void dispose() {
    curve.dispose();
    controller.dispose();
  }
}

class _AnimatedKeyedColumnState extends State<AnimatedKeyedColumn>
    with TickerProviderStateMixin {
  late List<_Entry> entries = [
    for (final c in widget.children) _Entry(c.key!, c, _controller(1)),
  ];

  AnimationController _controller(double value) =>
      AnimationController(vsync: this, duration: Motion.medium, value: value);

  @override
  void didUpdateWidget(AnimatedKeyedColumn old) {
    super.didUpdateWidget(old);
    final duration = Motion.of(context, Motion.medium);
    final newKeys = [for (final c in widget.children) c.key!];
    final byKey = {for (final e in entries) e.key: e};
    final merged = <_Entry>[];
    for (final c in widget.children) {
      final e = byKey[c.key];
      if (e == null) {
        final entry = _Entry(c.key!, c, _controller(0)..duration = duration);
        entry.controller.forward();
        merged.add(entry);
      } else {
        e.child = c;
        if (e.removing) {
          e.removing = false;
          e.controller
            ..duration = duration
            ..forward();
        }
        merged.add(e);
      }
    }
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      if (newKeys.contains(e.key)) continue;
      if (!e.removing) {
        e.removing = true;
        e.controller.duration = duration;
        e.controller.reverse().whenComplete(() {
          if (!mounted || !e.removing) return;
          setState(() => entries.remove(e));
          e.dispose();
        });
      }
      merged.insert(i.clamp(0, merged.length), e);
    }
    entries = merged;
  }

  @override
  void dispose() {
    for (final e in entries) {
      e.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in entries)
          SizeTransition(
            key: e.key,
            sizeFactor: e.curve,
            alignment: Alignment.topCenter,
            child: FadeTransition(
              opacity: e.curve,
              child: IgnorePointer(ignoring: e.removing, child: e.child),
            ),
          ),
      ],
    );
  }
}

/// 확인 대화상자: 살짝 커지며 나타나요.
Future<T?> showAppDialog<T>(BuildContext context, WidgetBuilder builder) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '닫기',
    barrierColor: const Color(0x66000000),
    transitionDuration: Motion.of(context, const Duration(milliseconds: 300)),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, animation, _, child) {
      final curve = CurvedAnimation(
        parent: animation,
        curve: Motion.emphasized,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curve,
        child: ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(curve),
          child: child,
        ),
      );
    },
  );
}
