import 'dart:convert';
import 'dart:io';

const defaultLink = 'https://iptv-org.github.io/iptv/countries/in.m3u';

/// Not a real link: stands for the channels of every saved link together. The app always opens with it.
const allLinks = 'all';

/// Links a new install starts with. Any of them can be removed, but one link always stays.
const startLinks = {
  'India': defaultLink,
  'Hindi': 'https://iptv-org.github.io/iptv/languages/hin.m3u',
  'Samsung TV Plus India': 'https://raw.githubusercontent.com/amazeyourself/m3u/HEAD/samsungtvplus/in.m3u',
};

/// A short file name for a link. FNV-1a, so it is the same on every start.
String fileKey(String url) {
  var h = 0xcbf29ce484222325;
  for (final b in utf8.encode(url)) {
    h = (h ^ b) * 0x100000001b3;
  }
  return h.toUnsigned(63).toRadixString(16);
}

class SavedLink {
  String name;
  final String url;
  int count; // channels found last time, 0 = never opened
  SavedLink(this.name, this.url, {this.count = 0});
}

/// Remembers every link and the favourites. Saved in the app's own folder.
class Store {
  final Directory dir;
  final List<SavedLink> links = [];
  final Set<String> favourites = {};
  final all = SavedLink('All links', allLinks);
  String current = allLinks; // not saved, so every start shows all links

  Store(this.dir);

  File get _file => File('${dir.path}/player.json');
  File _cache(String url) => File('${dir.path}/list-${fileKey(url)}.m3u');

  Future<void> load() async {
    try {
      final j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      for (final l in j['links'] as List) {
        links.add(SavedLink(l['name'] as String, l['url'] as String, count: l['count'] as int? ?? 0));
      }
      if (links.isEmpty) throw 'no links';
      favourites.addAll((j['favourites'] as List).cast<String>());
    } catch (_) {
      // first start, or a damaged file: begin again with the links the app comes with
      links.clear();
      favourites.clear();
      startLinks.forEach((name, url) => links.add(SavedLink(name, url)));
    }
  }

  Future<void> _last = Future.value();

  /// One save at a time, in order.
  Future<void> save() => _last = _last.catchError((_) {}).then((_) => _write());

  Future<void> _write() async {
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(
        jsonEncode({
          'favourites': favourites.toList(),
          'links': [for (final l in links) {'name': l.name, 'url': l.url, 'count': l.count}],
        }),
        flush: true);
    await tmp.rename(_file.path);
  }

  SavedLink get currentLink => links.firstWhere((l) => l.url == current, orElse: () => all);

  /// Adds a link, or finds it again if it is already saved, and puts it first.
  SavedLink remember(String url, String name) {
    final i = links.indexWhere((l) => l.url == url);
    final link = i >= 0 ? links.removeAt(i) : SavedLink(name.isEmpty ? _guess(url) : name, url);
    if (name.isNotEmpty) link.name = name;
    links.insert(0, link);
    return link;
  }

  static String _guess(String url) {
    final u = Uri.parse(url);
    final last = u.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
    final file = last.replaceAll(RegExp(r'\.\w{2,4}$'), '');
    return file.isEmpty ? u.host : '$file (${u.host})';
  }

  /// The last link always stays, so the home page is never empty.
  void forget(SavedLink link) {
    if (links.length < 2) return;
    links.remove(link);
    all.count = 0; // counted again when the home page loads
    if (current == link.url) current = allLinks;
    _cache(link.url).delete().ignore();
  }

  Future<String?> cached(String url) async {
    try {
      return await _cache(url).readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<void> cache(String url, String text) => _cache(url).writeAsString(text).then((_) {});
}

/// Cleans up a typed or pasted link. Returns null when it cannot be one.
String? cleanLink(String text) {
  var t = text.trim();
  if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
  if (!t.contains('://')) t = 'https://$t';
  final u = Uri.tryParse(t);
  if (u == null || !u.host.contains(RegExp(r'[.:]')) || !{'http', 'https', 'rtsp'}.contains(u.scheme)) return null;
  return t;
}
