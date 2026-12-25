import 'package:flutter/material.dart';
import 'package:qr/qr.dart';
import '../phone.dart';
import '../store.dart';
import '../widgets.dart';

/// All links together, then every link used before. OK opens one; the last button removes it.
class Links extends StatefulWidget {
  final Store store;
  final SavedLink open;
  const Links(this.store, this.open, {super.key});

  @override
  State<Links> createState() => _LinksState();
}

class _LinksState extends State<Links> {
  Future<void> _add() async {
    final link = await Navigator.push<SavedLink>(context, MaterialPageRoute(builder: (_) => AddLink(widget.store)));
    if (link != null && mounted) Navigator.pop(context, widget.store.all); // its channels join the others
  }

  Future<void> _remove(SavedLink l) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Remove "${l.name}"?'),
        content: const Text('You would need to add the link again to use it.'),
        actions: [
          Pressable(autofocus: true, onOk: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          Pressable(onOk: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => widget.store.forget(l));
    await widget.store.save();
  }

  @override
  Widget build(BuildContext context) {
    final links = [widget.store.all, ...widget.store.links];
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(48, 28, 48, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Your links', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
            Pressable(autofocus: true, color: const Color(0xFF0F766E), onOk: _add, child: const Text('Add new link')),
          ]),
          const SizedBox(height: 14),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 30),
              itemCount: links.length,
              itemBuilder: (_, i) {
                final l = links[i];
                final all = l == widget.store.all;
                final about = [
                  if (l == widget.open) 'Open now',
                  if (l.count > 0) '${l.count} channels',
                  all ? 'Every channel from the links below' : l.url,
                ].join('  ·  ');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(
                      child: Pressable(
                        onOk: () => Navigator.pop(context, l),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                          Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Colors.white60)),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 110,
                      child: all || widget.store.links.length == 1
                          ? Center(child: Text(all ? 'Default' : 'Last link', style: const TextStyle(color: Colors.white54)))
                          : Pressable(onOk: () => _remove(l), child: const Center(child: Text('Remove'))),
                    ),
                  ]),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class AddLink extends StatefulWidget {
  final Store store;
  const AddLink(this.store, {super.key});

  @override
  State<AddLink> createState() => _AddLinkState();
}

class _AddLinkState extends State<AddLink> {
  PhonePage? _phone;
  bool _starting = true, _done = false;
  String _typed = 'https://', _error = '';

  @override
  void initState() {
    super.initState();
    PhonePage.start(_accept).then((p) {
      if (!mounted) return p?.stop();
      setState(() => _phone = p);
    }, onError: (_) {}).whenComplete(() {
      if (mounted) setState(() => _starting = false);
    });
  }

  @override
  void dispose() {
    _phone?.stop();
    super.dispose();
  }

  void _accept(String url, String name) {
    if (!mounted || _done) return;
    _done = true;
    final link = widget.store.remember(url, name);
    widget.store.save();
    // Close the keyboard window too, if it is open.
    Navigator.popUntil(context, (r) => r == ModalRoute.of(context));
    Navigator.pop(context, link);
  }

  Future<void> _type() async {
    final t = await askText(context, 'Type the link', start: _typed, link: true);
    if (t == null || !mounted) return;
    _typed = t;
    final url = cleanLink(t);
    if (url == null) return setState(() => _error = 'That does not look like a link. Please check it.');
    _accept(url, '');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 72, vertical: 40),
          child: Row(children: [
            SizedBox(
              width: 260,
              height: 260,
              child: _phone != null
                  ? CustomPaint(painter: _Qr(_phone!.address))
                  : Center(child: _starting ? const CircularProgressIndicator() : const Text('No Wi-Fi found')),
            ),
            const SizedBox(width: 48),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Add a link with your phone', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                const Text('Connect your phone to the same Wi-Fi, scan the code with its camera, and paste the link.',
                    style: TextStyle(fontSize: 17, height: 1.4, color: Colors.white70)),
                const SizedBox(height: 8),
                if (_phone != null) Text(_phone!.address, style: const TextStyle(fontSize: 17, color: teal)),
                const SizedBox(height: 26),
                Pressable(autofocus: true, onOk: _type, child: const Text('Type it with the remote', style: TextStyle(fontSize: 17))),
                const SizedBox(height: 10),
                Text(_error, style: const TextStyle(fontSize: 15, color: Color(0xFFFCA5A5))),
              ]),
            ),
          ]),
        ),
      );
}

class _Qr extends CustomPainter {
  final String text;
  final QrImage _image;
  _Qr(this.text) : _image = QrImage(QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final n = _image.moduleCount, cell = size.width / (n + 8); // 4 empty cells on each side
    final dark = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (_image.isDark(y, x)) canvas.drawRect(Rect.fromLTWH((x + 4) * cell, (y + 4) * cell, cell, cell), dark);
      }
    }
  }

  @override
  bool shouldRepaint(_Qr old) => old.text != text;
}
