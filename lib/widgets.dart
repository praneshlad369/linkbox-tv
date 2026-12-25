import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart';
import 'logo.dart';

// The colours of the app icon.
const night = Color(0xFF0E0B1A);
const panel = Color(0xFF1D1733);
const purple = Color(0xFF5B3FB0);
const lilac = Color(0xFFC4B5FD);
const soft = Color(0xFFCFC8E8); // quiet text
const gold = Color(0xFFFFD166);
const tileColors = [purple, Color(0xFFB4532A), Color(0xFF0F766E), Color(0xFFA3346F), Color(0xFF8A6A12), Color(0xFF2C5AA8)];

/// Something you can select with the remote. OK opens it; holding OK does the second action.
class Pressable extends StatefulWidget {
  final Widget? child;

  /// Draws the whole thing itself instead of the usual box around [child].
  final Widget Function(bool focused)? builder;
  final VoidCallback onOk;
  final VoidCallback? onHold;

  /// Looks at the arrow keys first. Returns true when it has moved the focus itself.
  final bool Function(LogicalKeyboardKey key)? onArrow;
  final FocusNode? node;
  final bool autofocus;
  final Color color;
  final double radius;
  final EdgeInsets padding;
  const Pressable(
      {super.key,
      this.child,
      this.builder,
      required this.onOk,
      this.onHold,
      this.onArrow,
      this.node,
      this.autofocus = false,
      this.color = panel,
      this.radius = 12,
      this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 9)});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _focused = false, _down = false;

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    if (e is! KeyUpEvent && widget.onArrow != null && widget.onArrow!(k)) return KeyEventResult.handled;
    if (k != LogicalKeyboardKey.select && k != LogicalKeyboardKey.enter && k != LogicalKeyboardKey.gameButtonA) {
      return KeyEventResult.ignored;
    }
    if (e is KeyDownEvent) {
      _down = true;
    } else if (e is KeyRepeatEvent) {
      if (_down && widget.onHold != null) {
        _down = false;
        widget.onHold!();
      }
    } else if (e is KeyUpEvent && _down) {
      _down = false;
      widget.onOk();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: widget.node,
        autofocus: widget.autofocus,
        onKeyEvent: _key,
        onFocusChange: (f) {
          _down = false;
          setState(() => _focused = f);
          if (f && Scrollable.maybeOf(context) != null) {
            Scrollable.ensureVisible(context, alignment: 0.4,
                // With animations off on the TV, move at once: one frame for a key press instead of two.
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 150));
          }
        },
        child: GestureDetector(
          onTap: widget.onOk,
          onLongPress: widget.onHold,
          child: widget.builder?.call(_focused) ??
              Container(
                padding: widget.padding,
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: Border.all(color: _focused ? Colors.white : Colors.transparent, width: 3),
                ),
                child: widget.child,
              ),
        ),
      );
}

/// The four coloured tiles of the app icon.
class AppMark extends StatelessWidget {
  const AppMark({super.key});

  static Widget _dot(int c) => Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(c), borderRadius: BorderRadius.circular(2)));

  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(color: lilac, borderRadius: BorderRadius.circular(7)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 2, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 2, children: [_dot(0xFFFF8A3D), _dot(0xFF2DD4BF)]),
          Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 2, children: [_dot(0xFFFFD166), _dot(0xFFF472B6)]),
        ]),
      );
}

/// A channel's logo, or a small TV when it has none.
class Logo extends StatelessWidget {
  final String url;
  const Logo(this.url, {super.key});

  static const _none = Icon(Icons.live_tv, size: 32, color: Colors.white54);

  @override
  Widget build(BuildContext context) => url.startsWith('http')
      ? Image(
          image: ResizeImage(LogoImage(url), height: 116, policy: ResizeImagePolicy.fit),
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _none)
      : _none;
}

/// A small label such as "HD".
class Badge extends StatelessWidget {
  final String text;
  const Badge(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFF2F2A40), borderRadius: BorderRadius.circular(4)),
        child: Text(text, style: const TextStyle(fontSize: 10, height: 1.1, fontWeight: FontWeight.w600, color: Color(0xFFE4E0F0))),
      );
}

/// Asks for one line of text with the TV keyboard. Returns null when the user goes back.
Future<String?> askText(BuildContext context, String title, {String start = '', bool link = false}) {
  final c = TextEditingController(text: start);
  return showDialog<String>(
    context: context,
    builder: (ctx) => Dialog(
      alignment: Alignment.topCenter,
      backgroundColor: panel,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: 640,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            TextField(
              controller: c,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: !link,
              keyboardType: link ? TextInputType.url : TextInputType.text,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 18),
              onSubmitted: (t) => Navigator.pop(ctx, t),
            ),
          ]),
        ),
      ),
    ),
  );
}
