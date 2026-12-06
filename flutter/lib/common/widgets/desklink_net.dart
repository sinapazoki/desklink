// DESKLINK-BRAND: server connection state for the home screens (status dot + ping) and
// the automatic second way in: when the main server can't be reached (for example behind
// a VPN), the app switches to the gateway server abroad, which forwards to the same main
// server, so devices and IDs stay the same. It returns when the main server answers again.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/desklink_ui.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

/// [host, Persian label, English label] for the main server, then the backup servers
/// in priority order (branding/brand.env: SERVER_HOST, GATEWAY_HOST).
const List<List<String>> dlNetServers = [['panel.desklink.ir', 'ایران', 'Iran'], ['sg.desklink.ir', 'سنگاپور', 'Singapore']];
final String dlNetBrandHost = dlNetServers.first[0];
const _dlNetKey = '8MOpzBglQj8J5hVIf1R2KRqJLrfFhyK1ERU0H0Dixgo=';
const _kGateway = 'desklink-gateway'; // backup host in use ('' / 'N' = main server)
const _kUdpOff = 'disable-udp'; // built-in option: talk to the ID server over TCP
const _kUdpAuto = 'desklink-udp-auto'; // we turned UDP off ourselves
const _kRoute = 'desklink-route'; // '' = automatic, or the host chosen by hand

/// First backup server ('' if none), kept for older callers.
final String dlNetGatewayHost = dlNetServers.length > 1 ? dlNetServers[1][0] : '';

String dlNetRoute() => bind.mainGetLocalOption(key: _kRoute);
bool dlNetIsOurs(String host) => dlNetServers.any((e) => e[0] == host);

/// 1 = connected, 0 = connecting, -1 = not connected.
final RxInt dlNetStatus = 0.obs;

/// Round trip to the active server in ms (-1 = no answer, -2 = not measured yet).
final RxInt dlNetPing = (-2).obs;

/// True while the app is using a backup server.
final RxBool dlNetViaGateway = false.obs;

Timer? _netTimer;
int _netTick = 0;
int _badSince = 0;
int _readySince = 0;
int _nextBackupTry = 0;
final Map<String, int> _goodCount = {};
int _switchedAt = 0;
int _returnBlockedUntil = 0;
int _returnFails = 0;
bool _switching = false;
// Set once TCP-only was needed in this run of the app: don't keep re-testing UDP.
bool _netVpnLike = false;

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

void dlNetStart() {
  if (_netTimer != null) return;
  _netTimer = Timer.periodic(const Duration(seconds: 3), (_) => _netLoop());
  _netLoop();
}

Future<int> dlNetMeasure(String host) async {
  final sw = Stopwatch()..start();
  try {
    final s = await Socket.connect(host, 21116,
        timeout: const Duration(seconds: 3));
    final ms = sw.elapsedMilliseconds;
    s.destroy();
    return max(1, ms);
  } catch (_) {
    return -1;
  }
}

Future<void> _netLoop() async {
  _netTick++;
  int st = 0, conns = 0;
  try {
    final m = jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
    st = (m['status_num'] as num?)?.toInt() ?? 0;
    conns = (m['video_conn_count'] as num?)?.toInt() ?? 0;
  } catch (_) {}
  final changed = dlNetStatus.value != st;
  dlNetStatus.value = st == 1 ? 1 : (st == 0 ? 0 : -1);
  if (changed || _netTick % 4 == 1) {
    dlNetPing.value = await dlNetMeasure(dlNetActiveHost());
  }
  try {
    await _failover(st, conns);
  } catch (e) {
    debugPrint('DeskLink net: $e');
  }
}

int _rank(String host) {
  final i = dlNetServers.indexWhere((e) => e[0] == host);
  return i < 0 ? 999 : i;
}

Future<void> _failover(int st, int conns) async {
  if (dlNetServers.length < 2 || _switching) return;
  final active = dlNetActiveHost();
  if (!dlNetIsOurs(active)) {
    // The user chose their own server: no automatic switching.
    final g = bind.mainGetOptionSync(key: _kGateway);
    if (g.isNotEmpty && g != 'N') await bind.mainSetOption(key: _kGateway, value: 'N');
    dlNetViaGateway.value = false;
    return;
  }
  dlNetViaGateway.value = active != dlNetBrandHost;
  final now = DateTime.now().millisecondsSinceEpoch;

  // Chosen by hand in the server picker.
  final route = dlNetRoute();
  if (route.isNotEmpty && dlNetIsOurs(route)) {
    if (active != route) await _useServer(route);
    if (st != 1) await _tcpStep(now);
    return;
  }

  if (st == 1) {
    _badSince = 0;
    _readySince = _readySince == 0 ? now : _readySince;
    // UDP was turned off by us: after 10 calm minutes (in a later run) try it again.
    if (bind.mainGetOptionSync(key: _kUdpAuto) == 'Y' &&
        now - _readySince > 600000 &&
        conns == 0 &&
        !_netVpnLike) {
      await _restoreUdp();
    }
    if (_switchedAt > 0 && now - _switchedAt > 180000) {
      _returnFails = 0; // the server held: forget earlier failed switches
      _switchedAt = 0;
    }
    // On a backup: go back to a higher-priority server once it answers again for a
    // few minutes, and only while no session is running.
    if (active != dlNetBrandHost && _netTick % 20 == 0 && now >= _returnBlockedUntil) {
      for (final e in dlNetServers) {
        final h = e[0];
        if (_rank(h) >= _rank(active)) break;
        if (conns == 0 && await dlNetMeasure(h) >= 0) {
          _goodCount[h] = (_goodCount[h] ?? 0) + 1;
          if (_goodCount[h]! >= 3) {
            _goodCount.clear();
            _switchedAt = now;
            await _useServer(h);
            return;
          }
        } else {
          _goodCount[h] = 0;
        }
      }
    }
    return;
  }

  _readySince = 0;
  if (_badSince == 0) _badSince = now;
  // Step 1: many VPNs carry only TCP. Talk to the same server over TCP first.
  if (await _tcpStep(now)) return;
  // Step 2: still nothing: the next server in priority order that answers.
  if (now - _badSince < 25000 || now < _nextBackupTry) return;
  if (_switchedAt > 0 && now - _switchedAt < 180000) {
    _returnFails++;
    _returnBlockedUntil = now + min(30, 5 * (1 << min(_returnFails, 3))) * 60000;
  }
  final order = [
    ...dlNetServers.where((e) => _rank(e[0]) > _rank(active)),
    ...dlNetServers.where((e) => _rank(e[0]) < _rank(active)),
  ];
  for (final e in order) {
    if (await dlNetMeasure(e[0]) >= 0) {
      _switchedAt = now;
      await _useServer(e[0]);
      return;
    }
  }
  _nextBackupTry = now + 60000;
}

/// Returns true when it just turned TCP-only on (then wait before trying more).
Future<bool> _tcpStep(int now) async {
  if (_badSince == 0) _badSince = now;
  if (now - _badSince >= 20000 && bind.mainGetOptionSync(key: _kUdpOff) != 'Y') {
    await bind.mainSetOption(key: _kUdpOff, value: 'Y');
    await bind.mainSetOption(key: _kUdpAuto, value: 'Y');
    _netVpnLike = true;
    _badSince = now; // a fresh 20-25 s before trying another server
    return true;
  }
  return false;
}

Future<void> _useServer(String host) async {
  _switching = true;
  try {
    final main = host == dlNetBrandHost;
    await bind.mainSetOption(key: _kGateway, value: main ? 'N' : host);
    await setServerConfig(
        null,
        null,
        main
            ? ServerConfig()
            : ServerConfig(
                idServer: host,
                relayServer: host,
                apiServer: 'https://$host',
                key: _dlNetKey));
    _badSince = 0;
    dlNetViaGateway.value = !main;
    dlNetPing.value = -2;
  } finally {
    _switching = false;
  }
}

Future<void> _restoreUdp() async {
  await bind.mainSetOption(key: _kUdpOff, value: 'N');
  await bind.mainSetOption(key: _kUdpAuto, value: 'N');
}

/// Before the user picks a server by hand: leave backup mode cleanly.
Future<void> dlNetLeaveGateway() async {
  if (bind.mainGetOptionSync(key: _kUdpAuto) == 'Y') await _restoreUdp();
  final g = bind.mainGetOptionSync(key: _kGateway);
  if (g.isNotEmpty && g != 'N') await bind.mainSetOption(key: _kGateway, value: 'N');
  dlNetViaGateway.value = false;
}

/// Label of the DeskLink server in use (empty for a personal server).
String dlNetPlace() {
  final h = dlNetActiveHost();
  for (final e in dlNetServers) {
    if (e[0] == h) return dlT(e[1], e[2]);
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


/// Under "DeskLink server" in the server pickers: automatic / Iran / Singapore.
class DLNetRoutePicker extends StatefulWidget {
  const DLNetRoutePicker({super.key});
  @override
  State<DLNetRoutePicker> createState() => _DLNetRoutePickerState();
}

class _DLNetRoutePickerState extends State<DLNetRoutePicker> {
  String _route = dlNetRoute();

  Future<void> _set(String r) async {
    setState(() => _route = r);
    await bind.mainSetLocalOption(key: _kRoute, value: r);
    if (r.isNotEmpty) await _useServer(r);
  }

  @override
  Widget build(BuildContext context) {
    if (dlNetServers.length < 2) return const SizedBox.shrink();
    Widget seg(String r, String fa, String en) {
      final on = _route == r;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _set(r),
          child: Container(
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? DLC.accent.withOpacity(0.2) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: on ? DLC.accent.withOpacity(0.6) : Colors.transparent),
            ),
            child: Text(dlT(fa, en),
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: on ? DLC.acc(context) : DLC.sub(context))),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8, end: 8, bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(dlT('مسیر اتصال', 'Route'),
            style: TextStyle(fontSize: 12, color: DLC.mute(context))),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: DLC.tile(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: DLC.stroke(context)),
          ),
          child: Row(children: [
            seg('', 'خودکار', 'Automatic'),
            for (final e in dlNetServers) seg(e[0], e[1], e[2]),
          ]),
        ),
        const SizedBox(height: 4),
        Text(
            _route == ''
                ? dlT('اگر یک سرور در دسترس نباشد (مثلاً با VPN یا قطعی سرور)، خودکار سرور بعدی جایش را می‌گیرد.',
                    'If a server can\'t be reached (VPN, outage), the next one takes over by itself.')
                : dlT('دستگاه‌ها و ID در هر دو مسیر یکی است.',
                    'Devices and IDs are the same on both routes.'),
            style: TextStyle(fontSize: 11.5, height: 1.5, color: DLC.mute(context))),
      ]),
    );
  }
}
