import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

class CategoryFilterItem {
  const CategoryFilterItem({required this.id, required this.label});

  final String? id;
  final String label;
}

/// Barra horizontal de filtros de categorías con indicadores laterales
/// discretos que revelan cuándo existen más opciones por deslizar (OBS-13).
class CategoryFilterBar extends StatefulWidget {
  const CategoryFilterBar({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
  });

  final List<CategoryFilterItem> items;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  State<CategoryFilterBar> createState() => _CategoryFilterBarState();
}

class _CategoryFilterBarState extends State<CategoryFilterBar> {
  final _controller = ScrollController();
  bool _canScrollLeft = false;
  bool _canScrollRight = false;
  double? _lastMaxWidth;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateScrollIndicators);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateScrollIndicators();
    });
  }

  @override
  void didUpdateWidget(covariant CategoryFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _updateScrollIndicators();
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_updateScrollIndicators);
    _controller.dispose();
    super.dispose();
  }

  void _updateScrollIndicators() {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    final left = position.extentBefore > 2;
    final right = position.extentAfter > 2;
    if (left != _canScrollLeft || right != _canScrollRight) {
      setState(() {
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
  }

  void _scrollBy(double delta) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (_lastMaxWidth != constraints.maxWidth) {
          _lastMaxWidth = constraints.maxWidth;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _updateScrollIndicators();
          });
        }
        return NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _updateScrollIndicators();
            });
            return false;
          },
          child: Stack(
            alignment: Alignment.center,
            children: [
              SingleChildScrollView(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.only(
                  left: _canScrollLeft ? 32 : 0,
                  right: _canScrollRight ? 32 : 0,
                ),
                child: Row(
                  children: [
                    for (final (index, item) in widget.items.indexed)
                      Padding(
                        padding: EdgeInsets.only(
                          right: index == widget.items.length - 1
                              ? 0
                              : AppSpacing.sm,
                        ),
                        child: ChoiceChip(
                          label: Text(item.label),
                          selected: widget.selectedId == item.id,
                          onSelected: (_) => widget.onSelected(item.id),
                        ),
                      ),
                  ],
                ),
              ),
              if (_canScrollLeft)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: _EdgeScrollCue(
                    isLeft: true,
                    background: palette.background,
                    surface: palette.surface,
                    border: palette.border,
                    iconColor: palette.brand,
                    tooltip: 'Categorías anteriores',
                    onTap: () => _scrollBy(-140),
                  ),
                ),
              if (_canScrollRight)
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  child: _EdgeScrollCue(
                    isLeft: false,
                    background: palette.background,
                    surface: palette.surface,
                    border: palette.border,
                    iconColor: palette.brand,
                    tooltip: 'Ver más categorías',
                    onTap: () => _scrollBy(140),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _EdgeScrollCue extends StatelessWidget {
  const _EdgeScrollCue({
    required this.isLeft,
    required this.background,
    required this.surface,
    required this.border,
    required this.iconColor,
    required this.tooltip,
    required this.onTap,
  });

  final bool isLeft;
  final Color background;
  final Color surface;
  final Color border;
  final Color iconColor;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      alignment: isLeft ? Alignment.centerLeft : Alignment.centerRight,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: isLeft ? Alignment.centerLeft : Alignment.centerRight,
          end: isLeft ? Alignment.centerRight : Alignment.centerLeft,
          colors: [
            background,
            background.withValues(alpha: 0.92),
            background.withValues(alpha: 0),
          ],
          stops: const [0, 0.55, 1],
        ),
      ),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: surface,
          shape: CircleBorder(side: BorderSide(color: border)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                isLeft
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                size: 18,
                color: iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
