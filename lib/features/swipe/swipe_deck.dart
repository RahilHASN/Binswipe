import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/media_item.dart';
import '../../core/models/staging_models.dart';
import '../../core/theme/app_theme.dart';

/// Custom swipe stack: right = keep, left = delete, up = favorite.
/// Call [SwipeDeckState.swipe] from the buttons for the same animation.
class SwipeDeck extends StatefulWidget {
  const SwipeDeck({
    super.key,
    required this.items,
    required this.onSwiped,
    required this.cardBuilder,
    this.favoritesEnabled = true,
    this.haptics = true,
  });

  final List<MediaItem> items;
  final void Function(Decision decision, MediaItem item) onSwiped;
  final Widget Function(BuildContext context, MediaItem item, bool isTop) cardBuilder;
  final bool favoritesEnabled;
  final bool haptics;

  @override
  State<SwipeDeck> createState() => SwipeDeckState();
}

class SwipeDeckState extends State<SwipeDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
  Offset _drag = Offset.zero;
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;
  Decision? _flying;
  MediaItem? _flyItem;
  bool _animating = false;
  bool _armed = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      final t = Curves.easeOut.transform(_ctrl.value);
      setState(() => _drag = Offset.lerp(_from, _to, t)!);
    });
    _ctrl.addStatusListener((s) {
      if (s != AnimationStatus.completed) return;
      final d = _flying;
      final item = _flyItem;
      setState(() {
        _animating = false;
        _flying = null;
        _flyItem = null;
        _drag = Offset.zero;
      });
      if (d != null && item != null) widget.onSwiped(d, item);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Size get _size => context.size ?? const Size(400, 700);

  void swipe(Decision d) {
    if (_animating || widget.items.isEmpty) return;
    if (d == Decision.favorite && !widget.favoritesEnabled) return;
    final s = _size;
    final to = switch (d) {
      Decision.keep => Offset(s.width * 1.6, _drag.dy),
      Decision.delete => Offset(-s.width * 1.6, _drag.dy),
      Decision.favorite => Offset(_drag.dx, -s.height * 1.3),
    };
    _fly(d, to);
  }

  void _fly(Decision d, Offset to) {
    if (widget.haptics) HapticFeedback.mediumImpact();
    _animating = true;
    _flying = d;
    _flyItem = widget.items.first;
    _from = _drag;
    _to = to;
    _ctrl.forward(from: 0);
  }

  void _snapBack() {
    _animating = true;
    _flying = null;
    _flyItem = null;
    _from = _drag;
    _to = Offset.zero;
    _ctrl.forward(from: 0);
  }

  void _onUpdate(DragUpdateDetails d) {
    if (_animating) return;
    setState(() => _drag += d.delta);
    final s = _size;
    final over = _drag.dx.abs() > s.width * 0.28 ||
        (widget.favoritesEnabled && _drag.dy < -s.height * 0.18);
    if (over && !_armed && widget.haptics) HapticFeedback.selectionClick();
    _armed = over;
  }

  void _onEnd(DragEndDetails d) {
    if (_animating) return;
    _armed = false;
    final s = _size;
    final v = d.velocity.pixelsPerSecond;
    final vertical = _drag.dy.abs() > _drag.dx.abs();

    if (vertical) {
      final fav = widget.favoritesEnabled &&
          (_drag.dy < -s.height * 0.18 || (v.dy < -1000 && _drag.dy < -40));
      if (fav) {
        _fly(Decision.favorite, Offset(_drag.dx, -s.height * 1.3));
        return;
      }
    } else {
      if (_drag.dx > s.width * 0.28 || (v.dx > 900 && _drag.dx > 40)) {
        _fly(Decision.keep, Offset(s.width * 1.6, _drag.dy));
        return;
      }
      if (_drag.dx < -s.width * 0.28 || (v.dx < -900 && _drag.dx < -40)) {
        _fly(Decision.delete, Offset(-s.width * 1.6, _drag.dy));
        return;
      }
    }
    _snapBack();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final top = widget.items.first;
    final next = widget.items.length > 1 ? widget.items[1] : null;

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final h = c.maxHeight;
      final dx = _drag.dx, dy = _drag.dy;
      final vertical = dy.abs() > dx.abs();
      final keepO = vertical ? 0.0 : (dx / (w * 0.3)).clamp(0.0, 1.0).toDouble();
      final delO = vertical ? 0.0 : (-dx / (w * 0.3)).clamp(0.0, 1.0).toDouble();
      final favO = (vertical && widget.favoritesEnabled)
          ? (-dy / (h * 0.2)).clamp(0.0, 1.0).toDouble()
          : 0.0;
      final lift = max(max(keepO, delO), favO);

      return Stack(
        children: [
          if (next != null)
            Positioned.fill(
              child: Transform.scale(
                scale: 0.94 + 0.06 * lift,
                child: KeyedSubtree(
                  key: ValueKey('n_${next.id}'),
                  child: widget.cardBuilder(context, next, false),
                ),
              ),
            ),
          Positioned.fill(
            child: GestureDetector(
              onPanUpdate: _onUpdate,
              onPanEnd: _onEnd,
              child: Transform.translate(
                offset: _drag,
                child: Transform.rotate(
                  angle: dx / w * 0.25,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      KeyedSubtree(
                        key: ValueKey('t_${top.id}'),
                        child: widget.cardBuilder(context, top, true),
                      ),
                      _Badge(label: 'KEEP', color: AppTheme.keepColor, opacity: keepO, left: true),
                      _Badge(label: 'DELETE', color: AppTheme.deleteColor, opacity: delO, left: false),
                      if (favO > 0)
                        Align(
                          alignment: Alignment.topCenter,
                          child: Opacity(
                            opacity: favO,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 48),
                              child: Icon(Icons.star_rounded,
                                  size: 96, color: AppTheme.favoriteColor),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

double max(double a, double b) => a > b ? a : b;

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.color,
    required this.opacity,
    required this.left,
  });
  final String label;
  final Color color;
  final double opacity;
  final bool left;

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0) return const SizedBox.shrink();
    return Align(
      alignment: left ? Alignment.topLeft : Alignment.topRight,
      child: Opacity(
        opacity: opacity,
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            border: Border.all(color: color, width: 4),
            borderRadius: BorderRadius.circular(10),
            color: Colors.black38,
          ),
          child: Text(
            label,
            style: TextStyle(
                color: color, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 2),
          ),
        ),
      ),
    );
  }
}
