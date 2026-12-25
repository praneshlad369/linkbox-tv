import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:linkbox_tv/logo.dart';
import 'package:linkbox_tv/m3u.dart';
import 'package:linkbox_tv/phone.dart';
import 'package:linkbox_tv/store.dart';

void main() {
  test('reads names, groups, logos and headers', () {
    final l = parseM3u('''#EXTM3U
#EXTINF:-1 tvg-logo="https://x/l.png" group-title="News;Hindi",Aaj Tak, HD
#EXTVLCOPT:http-referrer=
#EXTVLCOPT:http-user-agent=Agent=1
https://x/a.m3u8
#EXTINF:-1 group-title="A, B",Second
http://x/b|User-Agent=K&Referer=http://r/
#EXTINF:-1 group-title="Undefined",
https://x/films/My%20Film.mp4
junk line
''');
    expect(l.length, 3);
    expect([l[0].name, l[0].logo, l[0].groups, l[0].headers], ['Aaj Tak, HD', 'https://x/l.png', ['News', 'Hindi'], {'User-Agent': 'Agent=1'}]);
    expect([l[1].name, l[1].url, l[1].groups, l[1].headers], ['Second', 'http://x/b', ['A, B'], {'User-Agent': 'K', 'Referer': 'http://r/'}]);
    expect([l[2].name, l[2].groups, l[2].headers.isEmpty], ['My Film', ['Other'], true]);
    expect(isVideoFile(l[2].url), true);
  });

  test('one bad line does not stop the whole list', () {
    final l = parseM3u('#EXTM3U\nhttp://x/100%25.mp4\nhttp://x/%FF.mp4\nhttp://x:port/a\n#EXTINF:-1,Good\nhttp://x/good');
    expect(l.map((c) => c.name), ['100%', 'x', 'Good']);
  });

  test('a link that is itself a stream becomes one channel', () {
    expect(readList('https://x/live.m3u8', '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow.m3u8').single.url, 'https://x/live.m3u8');
    expect(readList('https://x/page', '<html>hello</html>'), isEmpty);
  });

  test('puts lists together without showing a stream twice', () {
    final a = Channel('A', 'http://x/1', groups: ['News']), b = Channel('B', 'http://x/2', groups: ['Other']);
    final all = mergeLists([('One', [a]), ('Two', [a, b])]);
    expect(all.map((c) => (c.name, c.groups.single)), [('A', 'News'), ('B', 'Two')]);
  });

  test('takes the picture size out of the name', () {
    (String, String) look(String n) => (Channel(n, 'x').title, Channel(n, 'x').quality);
    expect(look('Aaj Tak (1080p)'), ('Aaj Tak', 'Full HD'));
    expect(look('DD News (720p) [Not 24/7]'), ('DD News [Not 24/7]', 'HD'));
    expect(look('ABC News (India) (576i)'), ('ABC News (India)', 'SD'));
    expect(look('Channel (2024)'), ('Channel (2024)', ''));
    expect(look('(720p)'), ('(720p)', 'HD'));
  });

  test('checks typed links', () {
    expect(cleanLink(' example.com/a.m3u '), 'https://example.com/a.m3u');
    expect(cleanLink('http://192.168.1.2:80/x'), 'http://192.168.1.2:80/x');
    for (final bad in ['', 'https://', 'hello', 'two words.com', 'file:///etc/hosts', 'javascript://a.b']) {
      expect(cleanLink(bad), null, reason: bad);
    }
  });

  test('starts with the 3 links and remembers links after a restart', () async {
    final dir = await Directory.systemTemp.createTemp('m3u');
    addTearDown(() => dir.delete(recursive: true));
    var s = Store(dir);
    await s.load();
    expect(s.currentLink, s.all);
    expect(s.links.map((l) => l.name), ['India', 'Hindi', 'Samsung TV Plus India']);
    s.forget(s.links[2]); // a removed link must not come back
    final a = s.remember('https://x.com/a.m3u', 'Mine');
    s.remember('https://x.com/a.m3u', ''); // the same link is not saved twice
    s.current = a.url;
    s.favourites.add('https://x.com/1');
    await Future.wait([s.save(), s.save(), s.cache(a.url, 'list')]);

    s = Store(dir);
    await s.load();
    expect(s.links.map((l) => l.name), ['Mine', 'India', 'Hindi']);
    expect([s.currentLink.name, s.favourites.single, await s.cached(a.url), await s.cached(defaultLink)], ['All links', 'https://x.com/1', 'list', null]);
    s.current = a.url;
    s.forget(s.currentLink);
    expect(s.currentLink, s.all);
    s.forget(s.links.first); // India can go too, and stays away after a restart
    s.forget(s.links.first); // but the last link stays
    await s.save();
    s = Store(dir);
    await s.load();
    expect(s.links.map((l) => l.name), ['Hindi']);

    // a file from version 1.2 keeps its links and now opens all of them
    await File('${dir.path}/player.json').writeAsString('{"current":"$defaultLink","favourites":[],"links":[{"name":"India","url":"$defaultLink","count":5}]}');
    s = Store(dir);
    await s.load();
    expect([s.currentLink, s.links.single.count], [s.all, 5]);

    await File('${dir.path}/player.json').writeAsString('{broken');
    s = Store(dir);
    await s.load();
    expect([s.currentLink.url, s.links.length], [allLinks, 3]);
  });

  test('a logo is downloaded once and then kept on the TV', () async {
    final dir = await Directory.systemTemp.createTemp('logos');
    var asked = 0;
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((r) {
      asked++;
      if (r.uri.path != '/ok') r.response.statusCode = 404;
      r.response.write('picture');
      r.response.close();
    });
    addTearDown(() async {
      Logos.dir = null;
      await server.close(force: true);
      await dir.delete(recursive: true);
    });
    Logos.dir = Directory('${dir.path}/logos');
    final host = 'http://127.0.0.1:${server.port}';
    expect(utf8.decode(await Logos.load('$host/ok')), 'picture');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(utf8.decode(await Logos.load('$host/ok')), 'picture');
    expect(asked, 1);
    // A logo that is missing is not asked for on every key press, only after Refresh.
    await expectLater(Logos.load('$host/no'), throwsA(anything));
    await expectLater(Logos.load('$host/no'), throwsA(anything));
    expect(asked, 2);
    Logos.retry();
    await expectLater(Logos.load('$host/no'), throwsA(anything));
    expect(asked, 3);
    // More at once than the limit still all finish.
    await Future.wait([for (var i = 0; i < 20; i++) Logos.load('$host/ok?$i')]);
    expect(asked, 23);
  });

  test('the phone page sends a link, and only with the right code', () async {
    final got = <String>[];
    final page = (await PhonePage.start((u, n) => got.addAll([u, n])))!;
    addTearDown(page.stop);
    final http = HttpClient();
    addTearDown(http.close);
    final home = Uri.parse(page.address);
    Future<int> post(Uri to, String body) async {
      final q = await http.postUrl(to);
      q.write(body);
      final r = await q.close();
      await r.drain<void>();
      return r.statusCode;
    }

    final r = await (await http.getUrl(home)).close();
    expect(await utf8.decodeStream(r), contains('Send to TV'));
    expect(await post(home.replace(path: '/wrong'), 'url=https://x.com/a.m3u'), 404);
    expect(await post(home, 'url=hello'), 200);
    expect(got, isEmpty);
    await post(home, 'url=https%3A%2F%2Fx.com%2Fa.m3u%3Fa%3D1&name=My+list');
    expect(got, ['https://x.com/a.m3u?a=1', 'My list']);
  });
}
