import 'package:flutter/material.dart';

enum TooltipDirection { top, bottom, left, right }

class SideTooltip extends StatefulWidget {
  final String message;
  final String? messageStatus;
  final Widget child;
  final TooltipDirection direction;

  const SideTooltip({
    super.key,
    required this.message,
    this.messageStatus,
    required this.child,
    this.direction = TooltipDirection.bottom,
  });

  @override
  State<SideTooltip> createState() => SideTooltipState();
}

class SideTooltipState extends State<SideTooltip> {
  final OverlayPortalController _tooltipController = OverlayPortalController();
  final LayerLink _link = LayerLink();

  Alignment get _targetAnchor => switch (widget.direction) {
        TooltipDirection.right => Alignment.centerRight,
        TooltipDirection.left => Alignment.centerLeft,
        TooltipDirection.top => Alignment.topCenter,
        TooltipDirection.bottom => Alignment.bottomCenter,
      };

  Alignment get _followerAnchor => switch (widget.direction) {
        TooltipDirection.right => Alignment.centerLeft,
        TooltipDirection.left => Alignment.centerRight,
        TooltipDirection.top => Alignment.bottomCenter,
        TooltipDirection.bottom => Alignment.topCenter,
      };

  Offset get _offset => switch (widget.direction) {
        TooltipDirection.right => const Offset(10, 0),
        TooltipDirection.left => const Offset(-10, 0),
        TooltipDirection.top => const Offset(0, -10),
        TooltipDirection.bottom => const Offset(0, 10),
      };

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _tooltipController,
        overlayChildBuilder: (BuildContext context) {
          return Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.topLeft,
                child: CompositedTransformFollower(
                  link: _link,
                  showWhenUnlinked: false,
                  targetAnchor: _targetAnchor,
                  followerAnchor: _followerAnchor,
                  offset: _offset,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 265),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E222D),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: widget.message,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                height: 1.35,
                              ),
                            ),
                            if (widget.messageStatus != null)
                              TextSpan(
                                text: widget.messageStatus!,
                                style: const TextStyle(
                                  color: Color(0xFFFFE082),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  height: 1.35,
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
          );
        },
        child: MouseRegion(
          onEnter: (_) => _tooltipController.show(),
          onExit: (_) => _tooltipController.hide(),
          child: widget.child,
        ),
      ),
    );
  }
}