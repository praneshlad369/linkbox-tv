import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart';
import '../logo.dart';
import '../m3u.dart';
import '../store.dart';
import '../widgets.dart';
import 'links.dart';
import 'player.dart';

const _columns = 5;
const _allGroup = 'All', _favGroup = 'Favourites';

class Home extends StatefulWidget {
  final Store store;
  const Home(this.store, {super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final _first = FocusNode(), _chip = FocusNode(); // the first channel, and the group that is open
  final _scroll = ScrollController();
  List<Channel> _all = [];
  Map<String, List<Channel>> _groups = {};
  String _group = _allGroup, _search = '', _note = '';
  String? _error;
  late SavedLink _link = widget.store.currentLink;
  int _job = 0;
  bool _left = false;

  Store get _store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(_link);
  }

  /// Coming back with the TV's Home button also starts with all links, unless a channel is playing.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _left = true;
    } else if (s == AppLifecycleState.resumed && _left) {
      _left = false;
      if (_link != _store.all && (ModalRoute.of(context)?.isCurrent ?? false)) _load(_store.all);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _first.dispose();
    _chip.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Shows the saved copies at once, then gets the newest lists from the internet.
  /// With "All links" the lists of every link are put together.
  Future<void> _load(SavedLink link) async {
    final job = ++_job;
    bool old() => !mounted || job != _job;
    setState(() {
      _link = link;
      _all = [];
      _groups = {};
      _group = _allGroup;
      _search = '';
      _error = null;
      _note = 'Loading...';
    });
    final sources = link == _store.all ? [..._store.links] : [link];
    final saved = <SavedLink, String?>{}, lists = <SavedLink, List<Channel>>{};
    final failed = <String>[];
    var why = '';
    void show() {
      final list = link == _store.all
          ? mergeLists([
              for (final s in sources)
                if (lists[s] != null) (s.name, lists[s]!)
            ])
          : lists[link] ?? const <Channel>[];
      if (list.isNotEmpty) _show(list, first: _all.isEmpty);
    }

    await Future.wait(sources.map((s) async {
      final text = await _store.cached(s.url);
      if (text == null) return;
      try {
        lists[s] = await readListInBackground(s.url, text);
        saved[s] = text;
      } catch (_) {
        // a damaged copy: wait for the new one
      }
    }));
    if (old()) return;
    show();

    Future<void> update(SavedLink s) async {
      try {
        final text = await download(s.url);
        if (old()) return;
        if (text == null || text != saved[s]) {
          final list = await readListInBackground(s.url, text);
          if (old()) return;
          if (list.isEmpty) throw 'No channels were found in this link';
          lists[s] = list;
          show();
          if (text != null) await _store.cache(s.url, text);
        }
        s.count = lists[s]!.length;
      } catch (e) {
        failed.add(s.name);
        why = e is String ? e : 'This link could not be opened';
      }
    }

    await Future.wait(sources.map(update));
    if (old()) return;
    if (_all.isNotEmpty) {
      link.count = _all.length;
      _store.current = link.url;
      await _store.save();
      if (old()) return;
    }
    setState(() {
      _error = _all.isEmpty ? why : null;
      _note = _all.isEmpty || failed.isEmpty ? '' : 'Could not update ${failed.join(', ')}';
    });
  }

  void _show(List<Channel> list, {required bool first}) {
    final groups = <String, List<Channel>>{};
    for (final c in list) {
      for (final g in c.groups) {
        groups.putIfAbsent(g, () => []).add(c);
      }
    }
    // The biggest groups come first, so the ones used most need the fewest key presses.
    final names = groups.keys.toList()
      ..sort((a, b) {
        final bySize = groups[b]!.length.compareTo(groups[a]!.length);
        return bySize != 0 ? bySize : a.toLowerCase().compareTo(b.toLowerCase());
      });
    setState(() {
      _all = list;
      _groups = {for (final n in names) n: groups[n]!};
      if (_group != _allGroup && _group != _favGroup && !_groups.containsKey(_group)) _group = _allGroup;
    });
    if (first) _focusFirst();
  }

  void _focusFirst() => WidgetsBinding.instance.addPostFrameCallback((_) {
        // Not while another page is open: that would take the remote away from it.
        if (mounted && _first.context != null && (ModalRoute.of(context)?.isCurrent ?? false)) _first.requestFocus();
      });

  List<Channel> get _shown {
    if (_search.isNotEmpty) {
      final s = _search.toLowerCase();
      return _all.where((c) => c.name.toLowerCase().contains(s)).toList();
    }
    if (_group == _favGroup) return _all.where((c) => _store.favourites.contains(c.url)).toList();
    return _group == _allGroup ? _all : _groups[_group] ?? [];
  }

  void _pick(String group) {
    setState(() {
      _group = group;
      _search = '';
    });
    _focusFirst();
  }

  Future<void> _askSearch() async {
    final t = await askText(context, 'Search channels', start: _search);
    if (t == null || !mounted) return;
    setState(() => _search = t.trim());
    _focusFirst();
  }

  Future<void> _openLinks() async {
    final before = _store.links.length;
    final link = await Navigator.push<SavedLink>(context, MaterialPageRoute(builder: (_) => Links(_store, _link)));
    if (!mounted) return;
    if (link != null) {
      _load(link);
    } else if (_store.links.length != before && (_link == _store.all || !_store.links.contains(_link))) {
      _load(_store.currentLink); // channels on screen came from a link that was removed
    }
  }

  void _favourite(Channel c) {
    final count = _shown.length;
    setState(() => _store.favourites.remove(c.url) || _store.favourites.add(c.url));
    _store.save();
    // Taken off the Favourites page: the remote must not be left on nothing.
    final left = _shown.length;
    if (left < count) left == 0 ? _chip.requestFocus() : _focusFirst();
  }

  /// Back goes to the top of a long list first, and then leaves the app.
  void _back() {
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.jumpTo(0);
      _chip.requestFocus();
    } else {
      SystemNavigator.pop();
    }
  }

  bool _toChip(LogicalKeyboardKey k) {
    if (k != LogicalKeyboardKey.arrowDown || _chip.context == null) return false;
    _chip.requestFocus();
    return true;
  }

  bool _toFirst(LogicalKeyboardKey k) {
    if (k != LogicalKeyboardKey.arrowDown || _first.context == null) return false;
    _first.requestFocus();
    return true;
  }

  /// Keeps the remote inside the grid at its left and right edge. Up from the first row goes to the open group.
  bool _onTileArrow(LogicalKeyboardKey k, int i, int count) {
    if (k == LogicalKeyboardKey.arrowUp && i < _columns) {
      _chip.requestFocus();
      return true;
    }
    return (k == LogicalKeyboardKey.arrowLeft && i % _columns == 0) ||
        (k == LogicalKeyboardKey.arrowRight && (i % _columns == _columns - 1 || i == count - 1));
  }

  void _play(List<Channel> list, int i) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => Player(channels: list, index: i)));

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _back();
        },
        child: Scaffold(
          body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(48, 20, 48, 0),
              child: Row(children: [
                const AppMark(),
                const SizedBox(width: 10),
                const Text('LinkBox TV', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                      [_link.name, if (_all.isNotEmpty) '${_all.length} channels', if (_note.isNotEmpty) _note].join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: soft)),
                ),
                _button(Icons.search, 'Search', _askSearch),
                _button(Icons.refresh, 'Refresh', () {
                  Logos.retry();
                  _load(_link);
                }),
                _button(Icons.link, 'Links', _openLinks, autofocus: true),
              ]),
            ),
            const SizedBox(height: 8),
            if (_all.isNotEmpty && _error == null) _chips(),
            Expanded(child: _error != null ? _problem() : _all.isEmpty ? const Center(child: CircularProgressIndicator()) : _grid(_shown)),
          ]),
        ),
      );

  /// A round button that says what it does while it is selected.
  Widget _button(IconData icon, String name, VoidCallback onOk, {bool autofocus = false}) => Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Pressable(
          onOk: onOk,
          onArrow: _toChip,
          autofocus: autofocus,
          builder: (focused) => Container(
            height: 38,
            constraints: const BoxConstraints(minWidth: 38),
            padding: EdgeInsets.symmetric(horizontal: focused ? 13 : 9),
            decoration: BoxDecoration(color: focused ? Colors.white : const Color(0xFF241C40), borderRadius: BorderRadius.circular(19)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 20, semanticLabel: name, color: focused ? night : Colors.white),
              if (focused) Text('  $name', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: night)),
            ]),
          ),
        ),
      );

  Widget _problem() => Center(
        child: Text('$_error.\n\nChoose Refresh to try again, or Links to use another link.',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, height: 1.4)),
      );

  Widget _chips() {
    final open = _search.isEmpty ? _group : null;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 46, vertical: 4),
      child: Row(children: [
        if (open == null) _groupChip('Search: $_search', true, _askSearch),
        for (final n in [_allGroup, _favGroup, ..._groups.keys]) _groupChip(n, n == open, () => _pick(n)),
      ]),
    );
  }

  Widget _groupChip(String name, bool open, VoidCallback onOk) => Padding(
        key: ValueKey((name, open)),
        padding: const EdgeInsets.only(right: 5),
        child: Pressable(
          node: open ? _chip : null,
          onOk: onOk,
          onArrow: _toFirst,
          color: open ? lilac : panel,
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
          child: Text(name,
              style: TextStyle(fontSize: 14, color: open ? night : soft, fontWeight: open ? FontWeight.w600 : FontWeight.w400)),
        ),
      );

  Widget _grid(List<Channel> shown) => shown.isEmpty
      ? Center(
          child: Text(_search.isNotEmpty ? 'Nothing found for "$_search"' : 'No favourites yet.\nHold OK on a channel to add it here.',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.4, color: soft)))
      : GridView.builder(
          key: ValueKey('$_group/$_search/${_link.url}'),
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(44, 8, 44, 30),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _columns, mainAxisExtent: 136, crossAxisSpacing: 4),
          itemCount: shown.length,
          itemBuilder: (_, i) => Pressable(
            node: i == 0 ? _first : null,
            onOk: () => _play(shown, i),
            onHold: () => _favourite(shown[i]),
            onArrow: (k) => _onTileArrow(k, i, shown.length),
            builder: (focused) => _tile(shown[i], tileColors[(i + i ~/ _columns) % tileColors.length], focused),
          ),
        );

  Widget _tile(Channel c, Color color, bool focused) => Column(children: [
        Transform.scale(
          scale: focused ? 1.04 : 1,
          child: Container(
            height: 104,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16), border: Border.all(color: focused ? Colors.white : Colors.transparent, width: 3)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
              child: Stack(clipBehavior: Clip.none, children: [
                Center(child: Logo(c.logo)),
                if (_store.favourites.contains(c.url))
                  const Positioned(top: -12, right: -7, child: Icon(Icons.star_rounded, size: 21, color: gold, semanticLabel: 'Favourite')),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
          child: Row(children: [
            Expanded(
              child: Text(c.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: focused ? Colors.white : soft)),
            ),
            if (c.quality.isNotEmpty) ...[const SizedBox(width: 5), Badge(c.quality)],
          ]),
        ),
      ]);
}
