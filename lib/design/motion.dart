import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';
import 'typography.dart';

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

  /// 살짝 넘쳤다 돌아오는 스프링 느낌(시간 기반 곡선이 필요한 곳용).
  static const springy = Curves.easeOutBack;

  // iOS(SwiftUI)의 스프링 프리셋과 같은 정의: 길이 0.5초, 튕김(bounce) smooth 0 / snappy 0.15 / bouncy 0.3.
  static final SpringDescription smoothSpring = SpringDescription.withDurationAndBounce();
  static final SpringDescription snappySpring = SpringDescription.withDurationAndBounce(bounce: 0.15);
  static final SpringDescription bouncySpring = SpringDescription.withDurationAndBounce(bounce: 0.3);

  /// 기기에서 "동작 줄이기"(애니메이션 끄기)를 켰는지.
  static bool reduced(BuildContext context) => MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  /// 동작 줄이기를 켰으면 0, 아니면 [d].
  static Duration of(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;
}

/// 누르면 살짝 작아졌다가 놓으면 스프링처럼 돌아와요. 안쪽의 InkWell 탭은 그대로 동작해요.
/// iOS처럼 물리 스프링을 써서, 누르는 도중 다시 눌러도 그 속도를 이어받아 자연스럽게 이어져요.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = 0.96});

  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController.unbounded(vsync: this, value: 1);
  Offset? downAt;
  bool pressed = false;

  void _to(double target, SpringDescription spring) {
    if (Motion.reduced(context)) {
      c.value = target;
      return;
    }
    c.animateWith(SpringSimulation(spring, c.value, target, c.velocity));
  }

  void _press(bool value) {
    if (pressed == value) return;
    pressed = value;
    _to(value ? widget.scale : 1, value ? Motion.snappySpring : Motion.bouncySpring);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        downAt = e.position;
        _press(true);
      },
      onPointerMove: (e) {
        // 스크롤하려고 끄는 중이면 눌림을 풀어요.
        if (downAt != null && (e.position - downAt!).distance > 10) {
          _press(false);
        }
      },
      onPointerUp: (_) => _press(false),
      onPointerCancel: (_) => _press(false),
      // 눌리는 동안 크기만 바뀌고 안쪽 그림은 그대로 다시 써요. 바깥 층은 크기 변화가 화면 나머지를
      // 다시 그리게 하지 않게, 안쪽 층은 타일 내용을 매 프레임 다시 그리지 않게 해요(넘기며 누를 때 버벅임 방지).
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: c,
          builder: (context, child) => Transform.scale(scale: c.value, child: child),
          child: RepaintBoundary(child: widget.child),
        ),
      ),
    );
  }
}

/// 스크롤 끝 처리는 OS를 따라가요. iOS는 내용이 짧아도 고무줄처럼 늘어났다 돌아오고,
/// 안드로이드는 시스템 기본(끝에서 늘어나는 효과)이에요.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    if (getPlatform(context) == TargetPlatform.iOS) {
      return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
    }
    return super.getScrollPhysics(context);
  }
}

/// 첫 화면 진입 때 순서대로 떠오르게 해요. [animation] 하나를 여러 조각이 [index]로 나눠 써요.
class StaggerIn extends StatefulWidget {
  const StaggerIn({super.key, required this.animation, required this.index, required this.child, this.offset = 20});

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
        builder: (context, child) =>
            Transform.translate(offset: Offset(0, (1 - curve.value) * widget.offset), child: child),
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
      layoutBuilder: (current, previous) =>
          Stack(alignment: alignment, clipBehavior: Clip.none, children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey(value);
        final offset = Tween<Offset>(
          begin: Offset(0, incoming ? distance : -distance),
          end: Offset.zero,
        ).animate(animation);
        // iOS의 숫자 전환(numericText)처럼 바뀌는 동안 살짝 흐려졌다가 또렷해져요.
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: offset,
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, child) {
                final sigma = (1 - animation.value) * 3;
                if (sigma < 0.05) return child!;
                return ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: sigma * 0.4, sigmaY: sigma),
                  child: child,
                );
              },
              child: child,
            ),
          ),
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
  const CountUp({super.key, required this.value, required this.style, this.duration = Motion.long});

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

/// 크기가 바뀌면 부드럽게 늘어나고 줄어들어요(AnimatedSize). "동작 줄이기"를 켜면 바로 바뀌어요.
///
/// AnimatedSize에 시간 0을 주면 배치하는 도중 스스로를 다시 바꾸게 돼서 Flutter가 오류를 내요.
/// 그래서 동작 줄이기에서는 AnimatedSize를 아예 쓰지 않아요.
class SmoothSize extends StatelessWidget {
  const SmoothSize({super.key, required this.child, this.alignment = Alignment.center});

  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return AnimatedSize(duration: Motion.medium, curve: Motion.emphasized, alignment: alignment, child: child);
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
  _Entry(this.key, this.child, this.controller) : curve = CurvedAnimation(parent: controller, curve: Motion.standard);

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

class _AnimatedKeyedColumnState extends State<AnimatedKeyedColumn> with TickerProviderStateMixin {
  late List<_Entry> entries = [for (final c in widget.children) _Entry(c.key!, c, _controller(1))];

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

/// 확인 대화상자.
Future<T?> showAppDialog<T>(BuildContext context, WidgetBuilder builder) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '닫기',
    barrierColor: const Color(0x66000000),
    transitionDuration: Motion.of(context, const Duration(milliseconds: 300)),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, animation, _, child) {
      final curve = CurvedAnimation(parent: animation, curve: Motion.emphasized, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: curve,
        child: ScaleTransition(
          // iOS 알림창처럼 살짝 큰 크기에서 제자리로 줄어들며 나타나요.
          scale: Tween(begin: 1.12, end: 1.0).animate(curve),
          child: child,
        ),
      );
    },
  );
}

// ── 틴트 유리 ────────────────────────────────────────────────────

/// 진한 틴트 유리(iOS Liquid Glass의 "틴트" 쪽처럼 투명하지 않고 대비가 높아요).
abstract final class Glass {
  /// 움직이는 선택 표시용: 진한 틴트.
  static const deepTint = Color(0xF0111111);
  static const border = Color(0x14000000);

  static bool _ios(BuildContext context) => Theme.of(context).platform == TargetPlatform.iOS;

  /// 밝은 막대용 흰 틴트. 안드로이드는 흐림을 약하게 하는 대신 더 불투명하게 해서 같은 대비를 지켜요.
  static Color lightTint(BuildContext context) => _ios(context) ? const Color(0xEBFFFFFF) : const Color(0xF5FFFFFF);

  /// 흐림 정도. 안드로이드 기기는 뒤를 흐리는 그리기가 무거운 경우가 많아 줄여요.
  static double blur(BuildContext context) => _ios(context) ? 24 : 12;
}

/// 뒤를 흐리게 비추는 틴트 유리 판.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.radius = 0, this.tint, this.border = true});

  final Widget child;
  final double radius;

  /// 없으면 [Glass.lightTint].
  final Color? tint;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border ? const BorderSide(color: Glass.border, width: 0.8) : BorderSide.none,
    );
    final sigma = Glass.blur(context);
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: DecoratedBox(
          decoration: ShapeDecoration(color: tint ?? Glass.lightTint(context), shape: shape),
          child: child,
        ),
      ),
    );
  }
}

// ── 큰 제목 접힘 ──────────────────────────────────────────────────

/// iOS 큰 제목: 스크롤해서 본문 안의 큰 제목이 지나가면,
/// 위쪽에 틴트 유리 막대가 생기며 작은 제목이 아래에서 올라와요.
class CollapsingTitle extends StatefulWidget {
  const CollapsingTitle({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  State<CollapsingTitle> createState() => _CollapsingTitleState();
}

class _CollapsingTitleState extends State<CollapsingTitle> {
  double t = 0;

  /// 배치 도중 받은 알림이면 이번 프레임이 끝난 뒤에 반영할 값.
  double? _pending;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final next = ((n.metrics.pixels - 20) / 28).clamp(0.0, 1.0);
    if ((next - t).abs() > 0.01 || (next == 0 && t != 0) || (next == 1 && t != 1)) {
      // iOS 고무줄 스크롤이 튕겨 돌아오는 중에 내용 길이가 바뀌면, 화면을 배치하는 도중에 스크롤 알림이 와요.
      // 그때 바로 다시 그리기를 요청하면 안 돼서, 이번 프레임이 끝난 뒤에 반영해요.
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        final first = _pending == null;
        _pending = next;
        if (first) {
          SchedulerBinding.instance.addPostFrameCallback((_) {
            final v = _pending;
            _pending = null;
            if (mounted && v != null && v != t) setState(() => t = v);
          });
        }
      } else {
        setState(() => t = next);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top + 46,
            child: IgnorePointer(
              child: t == 0
                  ? const SizedBox.shrink()
                  : Opacity(
                      opacity: t,
                      child: GlassPanel(
                        child: Padding(
                          padding: EdgeInsets.only(top: top),
                          child: Center(
                            child: Transform.translate(
                              offset: Offset(0, (1 - t) * 8),
                              child: Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.text(16, weight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 시트 깊이감 ──────────────────────────────────────────────────

/// iOS 페이지 시트처럼, 시트가 올라오는 동안 뒤 화면이 살짝 작아지고 모서리가 둥글어져요.
abstract final class SheetDepth {
  static final animation = ValueNotifier<Animation<double>?>(null);

  /// 시트 빌더 안에서 불러요. 시트가 완전히 닫히면 스스로 풀려요.
  static void attach(BuildContext sheetContext) {
    final a = ModalRoute.of(sheetContext)?.animation;
    if (a == null || animation.value == a) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      animation.value = a;
      void listener(AnimationStatus s) {
        if (s == AnimationStatus.dismissed) {
          a.removeStatusListener(listener);
          if (animation.value == a) animation.value = null;
        }
      }

      a.addStatusListener(listener);
    });
  }
}

/// 시트를 띄우는 쪽 화면을 감싸요.
class SheetDepthEffect extends StatelessWidget {
  const SheetDepthEffect({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Animation<double>?>(
      valueListenable: SheetDepth.animation,
      child: child,
      builder: (context, a, child) {
        final reduced = Motion.reduced(context);
        return ColoredBox(
          color: const Color(0xFF000000),
          child: AnimatedBuilder(
            animation: a ?? kAlwaysDismissedAnimation,
            child: child,
            builder: (context, child) {
              final v = (a == null || reduced) ? 0.0 : a.value.clamp(0.0, 1.0);
              final t = Curves.easeOut.transform(v);
              return Transform.scale(
                scale: 1 - 0.07 * t,
                child: ClipRSuperellipse(borderRadius: BorderRadius.circular(22 * t), child: child),
              );
            },
          ),
        );
      },
    );
  }
}

// ── 액션 시트 ─────────────────────────────────────────────────────

/// 액션 시트의 항목 하나.
class SheetAction {
  const SheetAction(this.label, {this.icon, this.color, this.destructive = false, this.selected = false});

  final String label;
  final IconData? icon;

  /// 아이콘 색(예: 과목 색 점). 없으면 글자와 같은 색이에요.
  final Color? color;

  /// 지우기처럼 되돌리기 어려운 일. 빨간 글씨예요.
  final bool destructive;

  /// 지금 고른 항목. 체크 표시가 붙어요.
  final bool selected;
}

/// 몇 가지 중 하나를 아래에서 올라오는 창으로 물어요. 고른 항목의 번호를 돌려줘요(취소·바깥 탭이면 null).
/// iOS는 iOS 액션 시트처럼 둥근 버튼 묶음과 따로 떨어진 "취소", 안드로이드는 머티리얼 아래 시트 목록이에요.
/// 둘 다 같은 감속 곡선으로 올라오고 뒤 화면이 살짝 물러나요.
Future<int?> showActionSheet(BuildContext context, {required String title, required List<SheetAction> actions}) {
  final ios = Theme.of(context).platform == TargetPlatform.iOS;
  return showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: ios ? const Color(0x00000000) : AppColors.background,
    barrierColor: const Color(0x55000000),
    elevation: 0,
    shape: ios
        ? null
        : const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.bigTile))),
    sheetAnimationStyle: AnimationStyle(
      duration: Motion.of(context, const Duration(milliseconds: 420)),
      reverseDuration: Motion.of(context, const Duration(milliseconds: 240)),
      curve: Motion.emphasized,
      reverseCurve: Curves.easeIn,
    ),
    builder: (context) {
      SheetDepth.attach(context);
      return ios
          ? _IosActionSheet(title: title, actions: actions)
          : _MaterialActionSheet(title: title, actions: actions);
    },
  );
}

class _IosActionSheet extends StatelessWidget {
  const _IosActionSheet({required this.title, required this.actions});

  final String title;
  final List<SheetAction> actions;

  Widget _button(
    BuildContext context,
    String label, {
    required VoidCallback onTap,
    SheetAction? action,
    bool bold = false,
  }) {
    final color = action?.destructive == true ? AppColors.alert : AppColors.ink;
    return Semantics(
      button: true,
      selected: action?.selected,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (action?.icon != null) ...[
                Icon(action!.icon, size: 20, color: action.color ?? color),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.text(18, weight: bold ? FontWeight.w700 : FontWeight.w500, color: color),
                ),
              ),
              if (action?.selected == true) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 20, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassPanel(
            radius: 16,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.text(13, color: AppColors.inkMuted),
                    ),
                  ),
                  for (var i = 0; i < actions.length; i++) ...[
                    const Divider(height: 0.6, thickness: 0.6, color: Color(0x22000000)),
                    _button(context, actions[i].label, action: actions[i], onTap: () => Navigator.of(context).pop(i)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          GlassPanel(
            radius: 16,
            tint: const Color(0xFAFFFFFF),
            child: Material(
              type: MaterialType.transparency,
              child: _button(context, '취소', bold: true, onTap: () => Navigator.of(context).pop()),
            ),
          ),
        ],
      ),
    );
  }
}

class _MaterialActionSheet extends StatelessWidget {
  const _MaterialActionSheet({required this.title, required this.actions});

  final String title;
  final List<SheetAction> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 0, AppSpace.screenX, 8),
            child: Text(
              title,
              style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
            ),
          ),
          for (var i = 0; i < actions.length; i++)
            Semantics(
              button: true,
              selected: actions[i].selected,
              child: InkWell(
                onTap: () => Navigator.of(context).pop(i),
                child: SizedBox(
                  height: 52,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
                    child: Row(
                      children: [
                        if (actions[i].icon != null) ...[
                          Icon(
                            actions[i].icon,
                            size: 22,
                            color: actions[i].color ?? (actions[i].destructive ? AppColors.alert : AppColors.ink),
                          ),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Text(
                            actions[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.text(
                              16,
                              weight: FontWeight.w600,
                              color: actions[i].destructive ? AppColors.alert : AppColors.ink,
                            ),
                          ),
                        ),
                        if (actions[i].selected) const Icon(Icons.check_rounded, size: 22, color: AppColors.ink),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── ZEN.COM 영상에서 가져온 움직임 ──────────────────────────────────

/// 계속 도는 장식 애니메이션을 켤지(테스트에서는 끄기: 화면이 멈추지 않으면 테스트가 끝나지 않아요).
abstract final class Ambient {
  static bool enabled = true;

  /// 손을 대지 않고 이만큼 지나면 장식 움직임(피어오르는 숫자, 숨 쉬는 점)이 쉬어요.
  /// 계속 움직이면 화면을 1초에 60번 넘게 다시 그리고 유리 흐림도 매번 다시 계산해서,
  /// 타이머를 켜 두고 오래 공부할 때 배터리와 발열이 커지기 때문이에요. 만지면 다시 움직여요.
  static const restAfter = Duration(seconds: 20);

  /// 지금 장식 움직임을 보여 줄지. [AmbientScope]가 바꿔요.
  static final awake = ValueNotifier<bool>(true);
}

/// 앱 전체를 감싸서, 화면을 만지거나 앱으로 돌아올 때마다 장식 움직임을 깨우고
/// [Ambient.restAfter] 동안 손대지 않으면 쉬게 해요.
class AmbientScope extends StatefulWidget {
  const AmbientScope({super.key, required this.child});

  final Widget child;

  @override
  State<AmbientScope> createState() => _AmbientScopeState();
}

class _AmbientScopeState extends State<AmbientScope> with WidgetsBindingObserver {
  Timer? _rest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wake();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _wake();
  }

  void _wake() {
    if (!Ambient.enabled) return;
    Ambient.awake.value = true;
    _rest?.cancel();
    _rest = Timer(Ambient.restAfter, () => Ambient.awake.value = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rest?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(behavior: HitTestBehavior.translucent, onPointerDown: (_) => _wake(), child: widget.child);
  }
}

/// 링 버튼 위로 작은 숫자(0, 1)가 하나씩 피어올라 흐려지며 사라져요.
/// 손을 대지 않아도 계속 이어져서 화면이 살아 있는 느낌을 줘요(ZEN.COM 홈의 링 버튼).
class FloatingDigits extends StatefulWidget {
  const FloatingDigits({
    super.key,
    required this.color,
    this.digits = const ['0', '1'],
    this.rise = 26,
    this.spread = 9,
    this.fontSize = AppType.minSize,
  });

  final Color color;
  final List<String> digits;
  final double rise;
  final double spread;
  final double fontSize;

  @override
  State<FloatingDigits> createState() => _FloatingDigitsState();
}

class _FloatingDigitsState extends State<FloatingDigits> with SingleTickerProviderStateMixin {
  // 한 바퀴 2.4초 동안 숫자 4개가 0.6초 간격으로 차례로 떠올라요(각자 1.6초 동안).
  static const cycle = Duration(milliseconds: 2400);
  static const count = 4;
  late final AnimationController c = AnimationController(vsync: this, duration: cycle);

  bool get _on => Ambient.enabled && !Motion.reduced(context);

  @override
  void initState() {
    super.initState();
    Ambient.awake.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  /// 깨어 있으면 돌리고, 쉬면 흐려진 뒤(아래 AnimatedOpacity가 끝난 뒤) 멈춰요.
  void _sync() {
    if (!mounted) return;
    if (_on && Ambient.awake.value) {
      if (!c.isAnimating) c.repeat();
    } else if (!_on) {
      c.stop();
    }
    setState(() {});
  }

  @override
  void dispose() {
    Ambient.awake.removeListener(_sync);
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return const SizedBox.shrink();
    final awake = Ambient.awake.value;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: awake ? 1 : 0,
        duration: const Duration(milliseconds: 500),
        onEnd: () {
          if (!Ambient.awake.value) c.stop();
        },
        child: _digits(),
      ),
    );
  }

  Widget _digits() {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: c,
        builder: (context, _) {
          final children = <Widget>[];
          for (var i = 0; i < count; i++) {
            // 각 숫자의 나이(0~1). 수명은 한 바퀴의 2/3.
            final age = ((c.value - i / count) % 1.0) / (2 / 3);
            if (age < 0 || age > 1) continue;
            final opacity = age < 0.2 ? age / 0.2 : (1 - (age - 0.2) / 0.8);
            final x = ((i * 37) % 7 - 3) / 3 * widget.spread;
            children.add(
              Positioned(
                left: 0,
                right: 0,
                bottom: age * widget.rise,
                child: Transform.translate(
                  offset: Offset(x, 0),
                  child: Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: Text(
                      widget.digits[i % widget.digits.length],
                      textAlign: TextAlign.center,
                      style: AppType.number(
                        widget.fontSize,
                        weight: FontWeight.w600,
                        color: widget.color,
                      ).copyWith(height: 1),
                    ),
                  ),
                ),
              ),
            );
          }
          return Stack(clipBehavior: Clip.none, children: children);
        },
      ),
    );
  }
}

/// 버튼 하나가 겹친 원 세 개로 쪼개져 좌우로 벌어지고, 아이콘 → 라벨 순서로 나타나요(ZEN.COM 영상, 약 0.73초).
/// [t]는 0(링 하나)~1(버튼 세 개).
class SplitActions extends StatelessWidget {
  /// 처음엔 겹친 채 천천히, 뒤로 갈수록 빠르게 벌어지는 곡선.
  static const _spread = Cubic(0.8, 0.0, 0.4, 1.0);

  const SplitActions({
    super.key,
    required this.t,
    required this.actions,
    required this.circle,
    required this.fill,
    required this.iconColor,
    required this.labelColor,
    required this.spacing,
    this.origin = Offset.zero,
  });

  final double t;
  final List<(IconData, String, VoidCallback)> actions;
  final double circle;
  final Color fill;
  final Color iconColor;
  final Color labelColor;

  /// 가운데 원과 양옆 원 사이 거리.
  final double spacing;

  /// 원들이 출발하는 곳(가운데 원 자리 기준). 링 버튼이 있던 자리를 넣어요.
  final Offset origin;

  @override
  Widget build(BuildContext context) {
    // ZEN.COM 영상에서 잰 시간표(전체 약 0.73초):
    // 0~0.27초 겹친 덩어리로 머물다 빠르게 벌어짐 → 0.27~0.53초 아이콘 → 0.40~0.73초 라벨.
    final split = _spread.transform((t / 0.37).clamp(0.0, 1.0));
    final icon = Curves.easeOut.transform(((t - 0.37) / 0.36).clamp(0.0, 1.0));
    final label = Curves.easeOut.transform(((t - 0.55) / 0.45).clamp(0.0, 1.0));
    final n = actions.length;
    return SizedBox(
      height: circle + 22,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          for (var i = 0; i < n; i++)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Transform.translate(
                // 링 자리에서 겹친 채 출발해 제자리로 벌어져요.
                offset: Offset.lerp(origin, Offset((i - (n - 1) / 2) * spacing, 0), split)!,
                // 원과 이름을 합친 곳 전체를 누를 수 있어요(권장 터치 크기 48 이상).
                child: Center(
                  child: Semantics(
                    button: true,
                    label: actions[i].$2,
                    excludeSemantics: true,
                    // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
                    onTap: t > 0.9 ? actions[i].$3 : null,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: t > 0.9 ? actions[i].$3 : null,
                      child: SizedBox(
                        width: circle < 48 ? 48 : circle,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: circle,
                              height: circle,
                              decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
                              child: Opacity(
                                opacity: icon,
                                child: Transform.scale(
                                  scale: 0.6 + 0.4 * icon,
                                  child: Icon(actions[i].$1, size: circle * 0.5, color: iconColor),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Opacity(
                              opacity: label,
                              child: Transform.translate(
                                offset: Offset(0, (1 - label) * 4),
                                child: Text(
                                  actions[i].$2,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.visible,
                                  style: AppType.text(12, weight: FontWeight.w700, color: labelColor),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 숨 쉬듯 천천히 밝아졌다 어두워지는 점("공부 중", "집중 중" 표시).
/// 테스트와 "동작 줄이기"에서는 멈춘 채 보여요.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.color, this.size = 8});

  final Color color;
  final double size;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final Animation<double> opacity = Tween(
    begin: 0.25,
    end: 1.0,
  ).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    Ambient.awake.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  /// 쉬는 동안에는 또렷하게 켜진 채 멈춰요.
  void _sync() {
    if (!mounted) return;
    if (!Ambient.enabled || Motion.reduced(context)) {
      c.value = 1;
    } else if (!Ambient.awake.value) {
      if (c.value != 1) c.animateTo(1, duration: const Duration(milliseconds: 400));
    } else if (!c.isAnimating) {
      c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    Ambient.awake.removeListener(_sync);
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 숨 쉬는 동안 점만 다시 그려요(주변 타일은 그대로).
    return RepaintBoundary(
      child: FadeTransition(
        opacity: opacity,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}
