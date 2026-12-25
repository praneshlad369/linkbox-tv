import 'package:flutter/material.dart';
import '../m3u.dart';
import '../store.dart';
import '../widgets.dart';
import 'links.dart';
import 'player.dart';

const _allGroup = 'All channels', _favGroup = 'Favourites';

class Home extends StatefulWidget {
  final Store store;
  const Home(this.store, {super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final _first = FocusNode();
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

    for (final s in sources) {
      saved[s] = await _store.cached(s.url);
      if (saved[s] != null) {
        try {
          lists[s] = await readListInBackground(s.url, saved[s]);
        } catch (_) {
          saved[s] = null; // a damaged copy: wait for the new one
        }
      }
      if (old()) return;
    }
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
    final names = groups.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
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
    setState(() => _store.favourites.remove(c.url) || _store.favourites.add(c.url));
    _store.save();
  }

  void _play(List<Channel> list, int i) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => Player(channels: list, index: i)));

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(40, 22, 40, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('LinkBox TV', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                  [_link.name, if (_all.isNotEmpty) '${_all.length} channels', if (_note.isNotEmpty) _note].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, color: Colors.white60)),
            ),
            Pressable(onOk: _askSearch, child: const Text('Search')),
            const SizedBox(width: 8),
            Pressable(onOk: () => _load(_link), child: const Text('Refresh')),
            const SizedBox(width: 8),
            Pressable(onOk: _openLinks, autofocus: true, color: const Color(0xFF0F766E), child: const Text('Links')),
          ]),
          const SizedBox(height: 12),
          Expanded(child: _error != null ? _problem() : _all.isEmpty ? const Center(child: CircularProgressIndicator()) : _lists(shown)),
        ]),
      ),
    );
  }

  Widget _problem() => Center(
        child: Text('$_error.\n\nChoose Refresh to try again, or Links to use another link.',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, height: 1.4)),
      );

  Widget _lists(List<Channel> shown) {
    final names = [_allGroup, _favGroup, ..._groups.keys];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        width: 190,
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: 30),
          itemCount: names.length,
          itemBuilder: (_, i) => Pressable(
            onOk: () => _pick(names[i]),
            color: names[i] == _group && _search.isEmpty ? const Color(0xFF0F766E) : Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(names[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
          ),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: shown.isEmpty
            ? Center(
                child: Text(
                    _search.isNotEmpty ? 'Nothing found for "$_search"' : 'No favourites yet.\nHold OK on a channel to add it here.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, height: 1.4, color: Colors.white70)))
            : GridView.builder(
                key: ValueKey('$_group/$_search/${_link.url}'),
                padding: const EdgeInsets.only(bottom: 30),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4, mainAxisExtent: 106, crossAxisSpacing: 10, mainAxisSpacing: 10),
                itemCount: shown.length,
                itemBuilder: (_, i) => Pressable(
                  node: i == 0 ? _first : null,
                  onOk: () => _play(shown, i),
                  onHold: () => _favourite(shown[i]),
                  padding: const EdgeInsets.all(8),
                  child: _tile(shown[i]),
                ),
              ),
      ),
    ]);
  }

  Widget _tile(Channel c) => Stack(children: [
        Column(children: [
          Expanded(
            child: Center(
              child: c.logo.startsWith('http')
                  ? Image.network(c.logo, cacheHeight: 96, fit: BoxFit.contain, errorBuilder: (_, __, ___) => _noLogo)
                  : _noLogo,
            ),
          ),
          const SizedBox(height: 4),
          Text(c.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, height: 1.1, fontWeight: FontWeight.w600)),
        ]),
        if (_store.favourites.contains(c.url))
          const Align(alignment: Alignment.topRight, child: Icon(Icons.star, size: 18, color: Color(0xFFFBBF24))),
      ]);

  static const _noLogo = Icon(Icons.live_tv, size: 28, color: Colors.white30);
}
