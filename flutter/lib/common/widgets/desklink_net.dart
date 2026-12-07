// DESKLINK-BRAND: server connection state for the home screens (status dot + ping) and the
// server picker. Every DeskLink server is measured; in automatic mode the app stays on the
// server in use while it answers, moves to the quickest server that answers when it doesn't,
// and goes back to the main server once it answers again. The list of servers is built in
// and refreshed from https://<server>/servers.json, so new servers need no new app version.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/desklink_ui.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:url_launcher/url_launcher.dart';

/// [host, Persian label, English label]: the main server first, then the backup servers.
const List<List<String>> _dlNetBuiltIn = [['panel.desklink.ir', 'ایران', 'Iran'], ['sg.desklink.ir', 'سنگاپور', 'Singapore']];
final List<List<String>> dlNetServers = _dlNetLoadServers();
final String dlNetBrandHost = _dlNetBuiltIn.first[0];
const _dlNetKey = '8MOpzBglQj8J5hVIf1R2KRqJLrfFhyK1ERU0H0Dixgo=';
const _kGateway = 'desklink-gateway'; // backup host in use ('' / 'N' = main server)
const _kUdpOff = 'disable-udp'; // built-in option: talk to the ID server over TCP
const _kUdpAuto = 'desklink-udp-auto'; // we turned UDP off ourselves
const _kRoute = 'desklink-route'; // '' = automatic, or the host chosen by hand
const _kList = 'desklink-server-list'; // last servers.json seen
const _kPersonal = 'desklink-servers'; // the user's own servers (home pages)

final String dlNetGatewayHost = _dlNetBuiltIn.length > 1 ? _dlNetBuiltIn[1][0] : '';

String dlNetRoute() => bind.mainGetLocalOption(key: _kRoute);
bool dlNetIsOurs(String host) => dlNetServers.any((e) => e[0] == host);

/// 1 = connected, 0 = connecting, -1 = not connected.
final RxInt dlNetStatus = 0.obs;

/// Round trip to the active server in ms (-1 = no answer, -2 = not measured yet).
final RxInt dlNetPing = (-2).obs;

/// Round trip per server (same meaning as [dlNetPing]).
final RxMap<String, int> dlNetPings = <String, int>{}.obs;

/// True while the app is using a server other than the main one.
final RxBool dlNetViaGateway = false.obs;

/// Bumped when the server list changes.
final RxInt dlNetListVersion = 0.obs;

Timer? _netTimer;
int _netTick = 0;
int _missed = 0;
int _mainGood = 0;
int _notReadySince = 0;
bool _switching = false;
bool _netVpnLike = false;

List<List<String>> _dlNetParse(String raw) {
  final out = <List<String>>[];
  try {
    for (final e in jsonDecode(raw) as List) {
      final m = e as Map;
      final host = '${m['host'] ?? ''}'.trim();
      if (host.isEmpty || host.contains('/') || host.contains(' ')) continue;
      final fa = '${m['fa'] ?? host}'.trim();
      out.add([host, fa, '${m['en'] ?? fa}'.trim()]);
    }
  } catch (_) {}
  return out;
}

List<List<String>> _dlNetLoadServers() {
  final list = _dlNetBuiltIn.map((e) => List<String>.from(e)).toList();
  try {
    for (final e in _dlNetParse(bind.mainGetLocalOption(key: _kList))) {
      final i = list.indexWhere((x) => x[0] == e[0]);
      if (i >= 0) {
        list[i] = e;
      } else {
        list.add(e);
      }
    }
  } catch (_) {}
  return list;
}

Future<void> _dlNetRefreshList() async {
  for (final h in [dlNetActiveHost(), dlNetBrandHost, ...dlNetServers.map((e) => e[0])].toSet()) {
    if (!dlNetIsOurs(h)) continue;
    try {
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final req = await c.getUrl(Uri.parse('https://$h/servers.json'));
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) {
        c.close(force: true);
        continue;
      }
      final raw = await res.transform(utf8.decoder).join();
      c.close(force: true);
      final got = _dlNetParse(raw);
      if (got.isEmpty) continue;
      await bind.mainSetLocalOption(key: _kList, value: raw);
      final next = _dlNetLoadServers();
      if (jsonEncode(next) != jsonEncode(dlNetServers)) {
        dlNetServers
          ..clear()
          ..addAll(next);
        dlNetListVersion.value++;
      }
      return;
    } catch (_) {}
  }
}

String _hostOnly(String s) {
  final h = s.trim();
  if (h.startsWith('[')) return h;
  final i = h.lastIndexOf(':');
  return i > 0 ? h.substring(0, i) : h;
}

String dlNetActiveHost() {
  final h = _hostOnly(bind.mainGetOptionSync(key: 'custom-rendezvous-server'));
  return h.isEmpty ? dlNetBrandHost : h;
}

/// Version 18 kept servers.json under the personal-servers key: take those entries out.
Future<void> _dlNetCleanPersonal() async {
  try {
    final raw = bind.mainGetLocalOption(key: _kPersonal);
    if (raw.isEmpty) return;
    final list = jsonDecode(raw) as List;
    final keep = list
        .where((e) => e is Map && !e.containsKey('fa') && !(dlNetIsOurs('${e['host']}') && '${e['key'] ?? ''}'.isEmpty))
        .toList();
    if (keep.length != list.length) {
      await bind.mainSetLocalOption(key: _kPersonal, value: jsonEncode(keep));
    }
  } catch (_) {}
}

/// Each start begins on the main server, chosen automatically (unless a personal server
/// is in use); it moves on only if the main server doesn't answer.
Future<void> _dlNetStartOnMain() async {
  await _dlNetCleanPersonal();
  if (!dlNetIsOurs(dlNetActiveHost())) return;
  if (dlNetRoute().isNotEmpty) await bind.mainSetLocalOption(key: _kRoute, value: '');
  if (dlNetActiveHost() != dlNetBrandHost) await _useServer(dlNetBrandHost);
}

void dlNetStart() {
  if (_netTimer != null) return;
  _dlNetStartOnMain();
  _dlPolicyLoad();
  _dlPolicyFetch();
  _netTimer = Timer.periodic(const Duration(seconds: 3), (_) => _netLoop());
  _netLoop();
  _dlNetRefreshList();
}

Future<int> dlNetMeasure(String host) async {
  final sw = Stopwatch()..start();
  try {
    final s = await Socket.connect(host, 21116, timeout: const Duration(seconds: 3));
    final ms = sw.elapsedMilliseconds;
    s.destroy();
    return max(1, ms);
  } catch (_) {
    return -1;
  }
}

/// Measures every DeskLink server at once.
Future<void> dlNetMeasureAll() async {
  final hosts = dlNetServers.map((e) => e[0]).toList();
  final active = dlNetActiveHost();
  if (!hosts.contains(active)) hosts.add(active);
  final res = await Future.wait(hosts.map(dlNetMeasure));
  for (var i = 0; i < hosts.length; i++) {
    dlNetPings[hosts[i]] = res[i];
  }
  dlNetPing.value = dlNetPings[active] ?? -1;
}

Future<void> _netLoop() async {
  _netTick++;
  int st = 0, conns = 0;
  try {
    final m = jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
    st = (m['status_num'] as num?)?.toInt() ?? 0;
    conns = (m['video_conn_count'] as num?)?.toInt() ?? 0;
  } catch (_) {}
  if (_netTick % 2 == 1 || dlNetPing.value == -2) await dlNetMeasureAll();
  if (_netTick % 200 == 0) _dlNetRefreshList();
  if (_netTick % 200 == 0) _dlPolicyFetch();
  _dlPolicyApply();
  // Connected when the ID server says so, or when the server in use answers: on phones
  // the ID server is only used while screen sharing is on, but connecting out still works.
  final p = dlNetPing.value;
  if (isDesktop) {
    // A computer must be registered with the ID server to be reachable.
    dlNetStatus.value = st == 1 ? 1 : (p == -1 ? -1 : 0);
  } else {
    dlNetStatus.value = (st == 1 || p >= 0) ? 1 : (p == -2 ? 0 : -1);
  }
  try {
    await _choose(st, conns);
  } catch (e) {
    debugPrint('DeskLink net: $e');
  }
}

Future<void> _choose(int st, int conns) async {
  if (_switching) return;
  final active = dlNetActiveHost();
  if (!dlNetIsOurs(active)) {
    // The user's own server: leave it alone.
    final g = bind.mainGetOptionSync(key: _kGateway);
    if (g.isNotEmpty && g != 'N') await bind.mainSetOption(key: _kGateway, value: 'N');
    dlNetViaGateway.value = false;
    return;
  }
  dlNetViaGateway.value = active != dlNetBrandHost;
  await _udpCheck(st, conns);
  if (dlNetServers.length < 2) return;

  final route = dlNetRoute();
  if (route.isNotEmpty && dlNetIsOurs(route)) {
    if (active != route) await _useServer(route);
    return;
  }

  final pa = dlNetPings[active] ?? -2;
  if (pa == -2) return;
  if (pa >= 0) {
    _missed = 0;
    if (active != dlNetBrandHost) {
      // Back to the main server once it has answered for about a minute, between sessions.
      if ((dlNetPings[dlNetBrandHost] ?? -1) >= 0) {
        _mainGood++;
        if (_mainGood >= 10 && conns == 0) {
          _mainGood = 0;
          await _useServer(dlNetBrandHost);
        }
      } else {
        _mainGood = 0;
      }
    }
    return;
  }
  // The server in use stopped answering: after two missed measurements, the quickest
  // server that answers.
  if (++_missed < 2) return;
  String? best;
  var bestMs = 1 << 30;
  for (final e in dlNetServers) {
    final ms = dlNetPings[e[0]] ?? -1;
    if (ms >= 0 && ms < bestMs) {
      best = e[0];
      bestMs = ms;
    }
  }
  if (best != null && best != active) {
    _missed = 0;
    await _useServer(best);
  }
}

/// The server answers but the ID server never confirms the device (a network that only
/// carries TCP): try TCP. If that doesn't register it within a minute either, go back to
/// UDP and don't try again in this run. Only where this device can be reached (desktop).
int _tcpSince = 0;
bool _udpStartChecked = false;
Future<void> _udpCheck(int st, int conns) async {
  if (!isDesktop) return;
  if (!_udpStartChecked) {
    _udpStartChecked = true;
    // Every run starts with UDP again; TCP is only a fallback for this run.
    if (bind.mainGetOptionSync(key: _kUdpAuto) == 'Y') await _restoreUdp();
    return;
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  final tcpByUs = bind.mainGetOptionSync(key: _kUdpAuto) == 'Y';
  if (st == 1) {
    _notReadySince = 0;
    _tcpSince = 0;
    return;
  }
  if (tcpByUs) {
    if (_tcpSince == 0) _tcpSince = now;
    if (now - _tcpSince >= 60000) {
      await _restoreUdp();
      _tcpSince = 0;
      _notReadySince = 0;
    }
    return;
  }
  if (_netVpnLike || dlNetPing.value < 0) {
    _notReadySince = 0;
    return;
  }
  if (_notReadySince == 0) _notReadySince = now;
  if (now - _notReadySince >= 20000 && bind.mainGetOptionSync(key: _kUdpOff) != 'Y') {
    await bind.mainSetOption(key: _kUdpOff, value: 'Y');
    await bind.mainSetOption(key: _kUdpAuto, value: 'Y');
    _netVpnLike = true; // tried once in this run
    _notReadySince = 0;
    _tcpSince = now;
  }
}

Future<void> _useServer(String host) async {
  _switching = true;
  try {
    final main = host == dlNetBrandHost;
    await bind.mainSetOption(key: _kGateway, value: main ? 'N' : host);
    // Set the options directly: setServerConfig() signs the user out when the API server
    // changes, but every DeskLink server reaches the same panel, so the sign-in stays valid.
    await bind.mainSetOption(key: 'custom-rendezvous-server', value: main ? '' : host);
    await bind.mainSetOption(key: 'relay-server', value: main ? '' : host);
    await bind.mainSetOption(key: 'api-server', value: main ? '' : 'https://$host');
    await bind.mainSetOption(key: 'key', value: main ? '' : _dlNetKey);
    _missed = 0;
    _mainGood = 0;
    dlNetViaGateway.value = !main;
    dlNetPing.value = dlNetPings[host] ?? -2;
  } finally {
    _switching = false;
  }
}

Future<void> _restoreUdp() async {
  await bind.mainSetOption(key: _kUdpOff, value: 'N');
  await bind.mainSetOption(key: _kUdpAuto, value: 'N');
}

/// Before the user picks a personal server: leave DeskLink switching cleanly.
Future<void> dlNetLeaveGateway() async {
  if (bind.mainGetOptionSync(key: _kUdpAuto) == 'Y') await _restoreUdp();
  final g = bind.mainGetOptionSync(key: _kGateway);
  if (g.isNotEmpty && g != 'N') await bind.mainSetOption(key: _kGateway, value: 'N');
  dlNetViaGateway.value = false;
}

String _label(List<String> e) => dlT(e[1], e[2]);

/// Label of the DeskLink server in use (empty for a personal server).
String dlNetPlace() {
  final h = dlNetActiveHost();
  for (final e in dlNetServers) {
    if (e[0] == h) return _label(e);
  }
  return '';
}

Color dlNetColor() => dlNetStatus.value == 1
    ? const Color(0xFF22C58B)
    : (dlNetStatus.value == 0 ? const Color(0xFFE8B44C) : const Color(0xFFEB5050));

String dlNetText() {
  if (dlNetStatus.value == 1) {
    final p = dlNetPing.value;
    final ms = p > 0 ? ' · ${dlNum('$p')}ms' : '';
    final place = dlNetPlace();
    return dlT('متصل', 'Online') + ms + (place.isEmpty ? '' : ' · $place');
  }
  final place = dlNetPlace();
  final at = place.isEmpty ? '' : ' · $place';
  if (dlNetStatus.value == 0) return dlT('در حال اتصال…', 'Connecting…') + at;
  return dlT('قطع است', 'Offline') + at;
}

/// Status dot that pulses while connecting.
Widget dlNetDot({double size = 8}) => Obx(() => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: dlNetColor(),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: dlNetColor().withOpacity(0.55), blurRadius: 6)
        ],
      ),
    ));


const _dlFlagCodes = {
  'iran': 'IR', 'singapore': 'SG', 'turkey': 'TR', 'türkiye': 'TR', 'germany': 'DE',
  'france': 'FR', 'netherlands': 'NL', 'united kingdom': 'GB', 'uk': 'GB', 'austria': 'AT',
  'united states': 'US', 'usa': 'US', 'finland': 'FI', 'sweden': 'SE', 'uae': 'AE',
  'united arab emirates': 'AE', 'armenia': 'AM', 'iraq': 'IQ', 'canada': 'CA', 'japan': 'JP',
};

/// A small flag drawn from shapes (flag emoji don't show on Windows).
Widget dlNetFlag(List<String> e, BuildContext context) {
  final cc = _dlFlagCodes[e[2].toLowerCase()] ?? '';
  Widget stripes(List<Color> c, {bool vertical = false}) => Flex(
      direction: vertical ? Axis.horizontal : Axis.vertical,
      children: [for (final x in c) Expanded(child: Container(color: x))]);
  Widget? f;
  switch (cc) {
    case 'IR':
      f = stripes(const [Color(0xFF239F40), Colors.white, Color(0xFFDA0000)]);
      break;
    case 'SG':
      f = Stack(children: [
        stripes(const [Color(0xFFEF3340), Colors.white]),
        const Positioned(
            left: 3, top: 1.5, child: Icon(Icons.brightness_3, size: 7, color: Colors.white)),
      ]);
      break;
    case 'TR':
      f = Container(
          color: const Color(0xFFE30A17),
          alignment: Alignment.center,
          child: const Icon(Icons.brightness_3, size: 9, color: Colors.white));
      break;
    case 'DE':
      f = stripes(const [Colors.black, Color(0xFFDD0000), Color(0xFFFFCE00)]);
      break;
    case 'FR':
      f = stripes(const [Color(0xFF0055A4), Colors.white, Color(0xFFEF4135)], vertical: true);
      break;
    case 'NL':
      f = stripes(const [Color(0xFFAE1C28), Colors.white, Color(0xFF21468B)]);
      break;
    case 'AT':
      f = stripes(const [Color(0xFFED2939), Colors.white, Color(0xFFED2939)]);
      break;
    case 'FI':
    case 'SE':
    case 'AM':
      f = stripes(cc == 'AM'
          ? const [Color(0xFFD90012), Color(0xFF0033A0), Color(0xFFF2A800)]
          : (cc == 'FI'
              ? const [Colors.white, Color(0xFF003580), Colors.white]
              : const [Color(0xFF006AA7), Color(0xFFFECC00), Color(0xFF006AA7)]));
      break;
  }
  return ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: SizedBox(
      width: 26,
      height: 18,
      child: f ??
          Container(
            alignment: Alignment.center,
            color: DLC.tile(context),
            child: Text(cc.isNotEmpty ? cc : e[2].characters.take(2).toString().toUpperCase(),
                style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: DLC.sub(context))),
          ),
    ),
  );
}

Widget _bars(int ms, BuildContext context) {
  final n = ms < 0 ? 0 : (ms < 120 ? 4 : (ms < 220 ? 3 : (ms < 400 ? 2 : 1)));
  final c = n >= 3 ? const Color(0xFF22C58B) : (n == 2 ? const Color(0xFFE8B44C) : const Color(0xFFEB5050));
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 0; i < 4; i++)
        Container(
          width: 3,
          height: 5.0 + i * 3,
          margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(
              color: i < n ? c : DLC.stroke(context), borderRadius: BorderRadius.circular(1)),
        ),
    ]),
  );
}

/// Under "DeskLink server" in the server pickers: automatic, or one server by hand.
class DLNetRoutePicker extends StatefulWidget {
  const DLNetRoutePicker({super.key});
  @override
  State<DLNetRoutePicker> createState() => _DLNetRoutePickerState();
}

class _DLNetRoutePickerState extends State<DLNetRoutePicker> {
  String _route = dlNetRoute();
  Timer? _t;
  bool _measuring = false;

  @override
  void initState() {
    super.initState();
    _measure();
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _measure());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _measure() async {
    if (_measuring) return;
    if (mounted) setState(() => _measuring = true);
    await dlNetMeasureAll();
    if (mounted) setState(() => _measuring = false);
  }

  Future<void> _set(String r) async {
    setState(() => _route = r);
    await bind.mainSetLocalOption(key: _kRoute, value: r);
    if (r.isNotEmpty) await _useServer(r);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      dlNetListVersion.value;
      final pings = Map<String, int>.from(dlNetPings);
      if (dlNetServers.length < 2) return const SizedBox.shrink();
      final active = dlNetActiveHost();
      List<String>? cur;
      for (final e in dlNetServers) {
        if (e[0] == active) cur = e;
      }
      final divider = Divider(height: 1, thickness: 0.5, color: DLC.stroke(context));

      Widget row({required Widget lead, required String title, Widget? trail, required bool on,
          required VoidCallback onTap, bool dim = false}) {
        return InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: dim ? 0.5 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(children: [
                SizedBox(width: 26, child: Center(child: lead)),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(title,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                            color: DLC.text(context)))),
                if (on) ...[Icon(Icons.check_rounded, size: 18, color: DLC.acc(context)), const SizedBox(width: 8)],
                if (trail != null) trail,
              ]),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsetsDirectional.only(start: 8, end: 8, bottom: 10),
        child: Container(
          decoration: BoxDecoration(
            color: DLC.tile(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: DLC.stroke(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(children: [
                if (cur != null) dlNetFlag(cur!, context) else dlNetDot(size: 10),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                        dlNetStatus.value == 1
                            ? dlT('متصل به ${dlNetPlace()}', 'Connected to ${dlNetPlace()}')
                            : dlNetText(),
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: DLC.text(context))),
                    const SizedBox(height: 2),
                    Text(
                        _route.isEmpty
                            ? dlT('خودکار انتخاب شد · هر سروری که جواب بدهد', 'Chosen for you · any server that answers')
                            : dlT('انتخاب دستی', 'Chosen by hand'),
                        style: TextStyle(fontSize: 11.5, color: DLC.mute(context))),
                  ]),
                ),
              ]),
            ),
            divider,
            row(
                lead: Icon(Icons.bolt_rounded, size: 20, color: DLC.acc(context)),
                title: dlT('خودکار', 'Automatic'),
                on: _route.isEmpty,
                onTap: () => _set('')),
            for (final e in dlNetServers) ...[
              divider,
              () {
                final ms = pings[e[0]] ?? -2;
                return row(
                  lead: dlNetFlag(e, context),
                  title: _label(e),
                  on: _route == e[0],
                  dim: ms == -1,
                  onTap: () => _set(e[0]),
                  trail: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (ms != -1) _bars(ms, context),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 72,
                      child: Text(
                        ms == -1 ? dlT('جواب نمی‌دهد', 'No answer') : (ms == -2 ? '…' : '${dlNum('$ms')} ms'),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                            fontSize: 11.5,
                            color: ms == -1 ? const Color(0xFFEB5050) : DLC.sub(context)),
                      ),
                    ),
                  ]),
                );
              }(),
            ],
            divider,
            InkWell(
              onTap: _measure,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(children: [
                  Expanded(
                      child: Text(dlT('اندازه‌گیری دوباره', 'Measure again'),
                          style: TextStyle(fontSize: 13, color: DLC.sub(context)))),
                  _measuring
                      ? SizedBox(
                          width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: DLC.sub(context)))
                      : Icon(Icons.refresh_rounded, size: 18, color: DLC.sub(context)),
                ]),
              ),
            ),
          ]),
        ),
      );
    });
  }
}


// ---------------------------------------------------------------- account and version rules
// https://<server>/update/config.json (written on the main server with desklink-servers):
//   {"require_login": false, "min_build": 0, "signup_url": "", "update_url": ""}
// require_login: the app can't be used without signing in. min_build: older apps must
// update first. Both are off until the server turns them on; personal servers are exempt.

const int _dlAppBuild = 202612071614;
const _kPolicy = 'desklink-policy';
Map<String, dynamic> _dlPolicy = {};
bool _dlGateShown = false;

void _dlPolicyLoad() {
  try {
    final raw = bind.mainGetLocalOption(key: _kPolicy);
    if (raw.isNotEmpty) _dlPolicy = Map<String, dynamic>.from(jsonDecode(raw) as Map);
  } catch (_) {}
}

Future<void> _dlPolicyFetch() async {
  for (final h in [dlNetActiveHost(), dlNetBrandHost].toSet()) {
    if (!dlNetIsOurs(h)) continue;
    try {
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final req = await c.getUrl(Uri.parse('https://$h/update/config.json'));
      final res = await req.close().timeout(const Duration(seconds: 6));
      final raw = await res.transform(utf8.decoder).join();
      c.close(force: true);
      if (res.statusCode == 404) {
        // No rules on the server: nothing is required.
        _dlPolicy = {};
        await bind.mainSetLocalOption(key: _kPolicy, value: '');
        _dlPolicyApply();
        return;
      }
      if (res.statusCode != 200) continue;
      final m = jsonDecode(raw);
      if (m is! Map) continue;
      _dlPolicy = Map<String, dynamic>.from(m);
      await bind.mainSetLocalOption(key: _kPolicy, value: raw);
      _dlPolicyApply();
      return;
    } catch (_) {}
  }
}

bool _dlSignedIn() =>
    gFFI.userModel.isLogin || bind.mainGetLocalOption(key: 'access_token').isNotEmpty;

/// 'update', 'login' or '' (nothing required).
String _dlGateReason() {
  if (!dlNetIsOurs(dlNetActiveHost())) return '';
  final minBuild = (_dlPolicy['min_build'] as num?)?.toInt() ?? 0;
  if (_dlAppBuild > 0 && minBuild > _dlAppBuild) return 'update';
  if (_dlPolicy['require_login'] == true && !_dlSignedIn()) return 'login';
  return '';
}

void _dlPolicyApply() {
  final reason = _dlGateReason();
  final nav = globalKey.currentState;
  if (nav == null) return;
  if (reason.isNotEmpty && !_dlGateShown) {
    _dlGateShown = true;
    nav
        .push(PageRouteBuilder(
          settings: const RouteSettings(name: '/desklink-gate'),
          opaque: true,
          pageBuilder: (_, __, ___) => const _DLGate(),
        ))
        .whenComplete(() => _dlGateShown = false);
  } else if (reason.isEmpty && _dlGateShown) {
    nav.popUntil((r) => r.settings.name != '/desklink-gate');
  }
}

class _DLGate extends StatefulWidget {
  const _DLGate();
  @override
  State<_DLGate> createState() => _DLGateState();
}

class _DLGateState extends State<_DLGate> {
  String _status = '';
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _update() async {
    final url = '${_dlPolicy['update_url'] ?? ''}'.trim();
    if (isWindows) {
      // Same installer as the update banner.
      setState(() => _status = dlT('در حال دریافت نسخه‌ی جدید…', 'Downloading the new version…'));
      await bind.mainSetCommon(key: 'desklink-update-install', value: '');
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 1), (_) {
        final s = bind.mainGetCommonSync(key: 'desklink-update-status');
        if (!mounted) return;
        if (s.startsWith('error:')) {
          _poll?.cancel();
          setState(() => _status = dlT('دریافت نشد. دوباره امتحان کنید.', 'Download failed. Try again.'));
          if (url.startsWith('https://')) launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        }
      });
      return;
    }
    launchUrl(
        Uri.parse(url.startsWith('https://') ? url : 'https://github.com/sinapazoki/desklink/releases/latest'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final reason = _dlGateReason();
    final update = reason == 'update';
    final signup = '${_dlPolicy['signup_url'] ?? ''}'.trim();
    final msg = '${_dlPolicy[dlFa ? 'message_fa' : 'message_en'] ?? ''}'.trim();
    return WillPopScope(
      onWillPop: () async => false,
      child: Directionality(
        textDirection: dlDir,
        child: Scaffold(
          backgroundColor: DLC.bg(context),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/icon.png', height: 56, errorBuilder: (_, __, ___) => const SizedBox()),
                  const SizedBox(height: 18),
                  Text(
                      update
                          ? dlT('نسخه‌ی جدید لازم است', 'An update is required')
                          : dlT('ورود به حساب', 'Sign in to continue'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: DLC.text(context))),
                  const SizedBox(height: 8),
                  Text(
                      msg.isNotEmpty
                          ? msg
                          : (update
                              ? dlT('این نسخه‌ی DeskLink دیگر پشتیبانی نمی‌شود. برای ادامه، نسخه‌ی جدید را نصب کنید.',
                                  'This version of DeskLink is no longer supported. Install the new version to continue.')
                              : dlT('برای استفاده از DeskLink وارد حساب خود شوید یا حساب بسازید.',
                                  'Sign in or create an account to use DeskLink.')),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, height: 1.6, color: DLC.sub(context))),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: DLC.accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      onPressed: () async {
                        if (update) {
                          await _update();
                        } else {
                          await loginDialog();
                          _dlPolicyApply();
                        }
                      },
                      child: Text(update ? dlT('دریافت نسخه‌ی جدید', 'Get the new version') : dlT('ورود', 'Sign in'),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  if (!update && signup.startsWith('https://')) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => launchUrl(Uri.parse(signup), mode: LaunchMode.externalApplication),
                      child: Text(dlT('ساخت حساب جدید', 'Create an account'),
                          style: TextStyle(fontSize: 14, color: DLC.acc(context))),
                    ),
                  ],
                  if (_status.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(_status, style: TextStyle(fontSize: 12.5, color: DLC.mute(context))),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
