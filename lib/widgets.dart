import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const teal = Color(0xFF14B8A6);
const panel = Color(0xFF1A1A1F);

/// Something you can select with the remote. OK opens it; holding OK does the second action.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onOk;
  final VoidCallback? onHold;
  final FocusNode? node;
  final bool autofocus;
  final Color color;
  final EdgeInsets padding;
  const Pressable(
      {super.key,
      required this.child,
      required this.onOk,
      this.onHold,
      this.node,
      this.autofocus = false,
      this.color = panel,
      this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 9)});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _focused = false, _down = false;

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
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
            Scrollable.ensureVisible(context, alignment: 0.4, duration: const Duration(milliseconds: 150));
          }
        },
        child: GestureDetector(
          onTap: widget.onOk,
          onLongPress: widget.onHold,
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _focused ? Colors.white : Colors.transparent, width: 3),
            ),
            child: widget.child,
          ),
        ),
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
