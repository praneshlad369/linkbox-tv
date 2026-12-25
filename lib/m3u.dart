import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

class Channel {
  final String name, logo, url;
  final List<String> groups;
  final Map<String, String> headers;
  Channel(this.name, this.url, {this.logo = '', this.groups = const [], this.headers = const {}});

  bool get hasGroup => groups.length != 1 || (groups[0] != 'Other' && groups[0] != 'Videos');

  /// Many lists write the picture size in the name: "Aaj Tak (1080p)". It is shown as a small label instead.
  late final String title = _title();
  String _title() {
    final t = name.replaceFirst(_size, '').trim();
    return t.isEmpty ? name : t;
  }

  /// 'Full HD', 'HD', 'SD', or empty when the list does not say.
  late final String quality = _quality();
  String _quality() {
    final lines = int.tryParse(_size.firstMatch(name)?[1] ?? '');
    if (lines == null) return '';
    return lines >= 1080 ? 'Full HD' : lines >= 720 ? 'HD' : 'SD';
  }
}

final _size = RegExp(r'\s*\((\d{3,4})[pi]\)');
final _attr = RegExp(r'([\w-]+)="([^"]*)"');
final _file = RegExp(r'\.(mp4|mkv|webm|mov|avi|m4v|mp3|m4a|flv)$', caseSensitive: false);
final _stream = RegExp(r'\.(m3u8|mpd|ts)$', caseSensitive: false);

String _path(String url) => Uri.tryParse(url)?.path ?? url;

/// A film or clip you can pause and skip through, not a live channel.
bool isVideoFile(String url) => _file.hasMatch(_path(url));

/// Reads an M3U list. Lines it does not understand are skipped.
List<Channel> parseM3u(String text) {
  final out = <Channel>[];
  String? info;
  var headers = <String, String>{};
  String? extGroup;
  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF')) {
      info = line;
      headers = {};
      extGroup = null;
    } else if (line.startsWith('#EXTVLCOPT:')) {
      final i = line.indexOf('=');
      if (i < 0) continue;
      final key = line.substring(11, i).toLowerCase(), value = line.substring(i + 1);
      if (value.isEmpty) continue;
      if (key == 'http-user-agent') headers['User-Agent'] = value;
      if (key == 'http-referrer') headers['Referer'] = value;
    } else if (line.startsWith('#EXTGRP:')) {
      extGroup = line.substring(8).trim();
    } else if (!line.startsWith('#')) {
      var url = line;
      final pipe = line.indexOf('|'); // Kodi style: url|User-Agent=...&Referer=...
      if (pipe > 0) {
        url = line.substring(0, pipe);
        for (final p in line.substring(pipe + 1).split('&')) {
          final i = p.indexOf('=');
          if (i > 0) headers[p.substring(0, i)] = p.substring(i + 1);
        }
      }
      if (url.contains('://') && Uri.tryParse(url) != null) {
        final a = <String, String>{};
        for (final m in _attr.allMatches(info ?? '')) {
          a[m[1]!.toLowerCase()] = m[2]!;
        }
        if ((a['http-user-agent'] ?? '').isNotEmpty) headers.putIfAbsent('User-Agent', () => a['http-user-agent']!);
        if ((a['http-referrer'] ?? '').isNotEmpty) headers.putIfAbsent('Referer', () => a['http-referrer']!);
        final groups = (a['group-title'] ?? extGroup ?? '')
            .split(';')
            .map((g) => g.trim())
            .where((g) => g.isNotEmpty && g != 'Undefined')
            .toList();
        out.add(Channel(_name(info, url), url,
            logo: a['tvg-logo'] ?? '', groups: groups.isEmpty ? const ['Other'] : groups, headers: headers));
      }
      info = null;
      headers = {};
      extGroup = null;
    }
  }
  return out;
}

/// The name is everything after the first comma that is not inside quotes.
String _name(String? info, String url) {
  if (info != null) {
    var quoted = false;
    for (var i = 0; i < info.length; i++) {
      final c = info[i];
      if (c == '"') quoted = !quoted;
      if (c == ',' && !quoted) {
        final n = info.substring(i + 1).trim();
        if (n.isNotEmpty) return n;
        break;
      }
    }
  }
  return nameFromUrl(url);
}

/// Puts the lists of several links together. A stream that is in two lists is shown once.
/// Channels without a group go under the name of their link.
List<Channel> mergeLists(Iterable<(String, List<Channel>)> lists) {
  final seen = <String>{};
  return [
    for (final (name, list) in lists)
      for (final c in list)
        if (seen.add(c.url)) c.hasGroup ? c : Channel(c.name, c.url, logo: c.logo, groups: [name], headers: c.headers),
  ];
}

String nameFromUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null) return url;
  try {
    final last = u.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    return last == null ? u.host : last.replaceAll(RegExp(r'\.\w{2,4}$'), '');
  } catch (_) {
    return u.host; // letters in the link that cannot be read
  }
}

/// Turns what the server sent into channels. One video stream becomes a list with one entry.
List<Channel> readList(String url, String text) {
  final single = [Channel(nameFromUrl(url), url, groups: const ['Videos'])];
  if (text.contains('#EXT-X-')) return single; // the link is itself a stream, not a list
  return parseM3u(text);
}

const _maxBytes = 40 * 1024 * 1024;

/// Downloads a list. Returns null when the link is a video and not text.
Future<String?> download(String url) async {
  if (isVideoFile(url) || RegExp(r'\.(mpd|ts)$', caseSensitive: false).hasMatch(_path(url)) || !url.startsWith('http')) return null;
  final http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'Mozilla/5.0';
  try {
    final res = await (await http.getUrl(Uri.parse(url))).close().timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw 'The website answered with error ${res.statusCode}';
    final type = res.headers.contentType?.primaryType ?? '';
    final isStream = _stream.hasMatch(_path(url));
    if (type == 'video' && !isStream) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final part in res.timeout(const Duration(seconds: 30))) {
      bytes.add(part);
      if (bytes.length > _maxBytes) throw 'This list is too big';
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  } on SocketException {
    throw 'Could not reach the website. Check the link and the internet';
  } finally {
    http.close(force: true);
  }
}

/// Parsing runs beside the screen, so a big list does not freeze the remote.
Future<List<Channel>> readListInBackground(String url, String? text) async {
  if (text == null) return [Channel(nameFromUrl(url), url, groups: const ['Videos'])];
  return Isolate.run(() => readList(url, text));
}
