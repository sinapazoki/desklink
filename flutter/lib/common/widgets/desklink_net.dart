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

const dlNetBrandHost = 'panel.desklink.ir';
const dlNetGatewayHost = 'sg.desklink.ir';
const _dlNetKey = '8MOpzBglQj8J5hVIf1R2KRqJLrfFhyK1ERU0H0Dixgo=';
const _kGateway = 'desklink-gateway';
const _kUdpOff = 'disable-udp'; // built-in option: talk to the ID server over TCP
const _kUdpAuto = 'desklink-udp-auto'; // we turned UDP off ourselves
const _kRoute = 'desklink-route'; // '' = automatic, 'iran', 'sg'

String dlNetRoute() => bind.mainGetLocalOption(key: _kRoute);

/// 1 = connected, 0 = connecting, -1 = not connected.
final RxInt dlNetStatus = 0.obs;

/// Round trip to the active server in ms (-1 = no answer, -2 = not measured yet).
final RxInt dlNetPing = (-2).obs;

/// True while the app is using the gateway server.
final RxBool dlNetViaGateway = false.obs;

Timer? _netTimer;
int _netTick = 0;
int _badSince = 0;
int _nextGatewayTry = 0;
int _goodPrimary = 0;
int _switchedBackAt = 0;
int _returnBlockedUntil = 0;
int _returnFails = 0;
bool _switching = false;
int _readySince = 0;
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

bool get _onGateway =>
    dlNetGatewayHost.isNotEmpty &&
    bind.mainGetOptionSync(key: _kGateway) == 'Y' &&
    dlNetActiveHost() == dlNetGatewayHost;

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

Future<void> _failover(int st, int conns) async {
  if (dlNetGatewayHost.isEmpty || _switching) return;
  final active = dlNetActiveHost();
  final personal = active != dlNetBrandHost && active != dlNetGatewayHost;
  if (personal) {
    // The user chose their own server: no automatic switching.
    if (bind.mainGetOptionSync(key: _kGateway) == 'Y') {
      await bind.mainSetOption(key: _kGateway, value: 'N');
    }
    dlNetViaGateway.value = false;
    return;
  }
  final onGw = _onGateway;
  dlNetViaGateway.value = onGw;
  final now = DateTime.now().millisecondsSinceEpoch;
  // Chosen by hand in the server picker.
  final route = dlNetRoute();
  if (route == 'sg') {
    if (!onGw) await _useGateway(true);
    return;
  }
  if (route == 'iran' && onGw) {
    await _useGateway(false);
    return;
  }
  if (!onGw) {
    if (st == 1) {
      _badSince = 0;
      _readySince = _readySince == 0 ? now : _readySince;
      // UDP was turned off by us: after 10 calm minutes try it again (if that fails,
      // step 1 turns it off again within ~20 s).
      if (bind.mainGetOptionSync(key: _kUdpAuto) == 'Y' &&
          now - _readySince > 600000 &&
          conns == 0 &&
          !_netVpnLike) {
        await _restoreUdp();
      }
      if (_switchedBackAt > 0 && now - _switchedBackAt > 180000) {
        _returnFails = 0; // the main server held: forget earlier failed returns
        _switchedBackAt = 0;
      }
      return;
    }
    _readySince = 0;
    if (_badSince == 0) _badSince = now;
    // Step 1: many VPNs carry only TCP. Talk to the same server over TCP first.
    if (now - _badSince >= 20000 &&
        bind.mainGetOptionSync(key: _kUdpOff) != 'Y') {
      await bind.mainSetOption(key: _kUdpOff, value: 'Y');
      await bind.mainSetOption(key: _kUdpAuto, value: 'Y');
      _netVpnLike = true;
      _badSince = now; // give it a fresh 20-25 s before trying the gateway
      return;
    }
    // Step 2: still nothing: go through the gateway (over TCP as well).
    if (route == 'iran') return;
    if (now - _badSince < 25000 || now < _nextGatewayTry) return;
    if (await dlNetMeasure(dlNetGatewayHost) < 0) {
      _nextGatewayTry = now + 60000;
      return;
    }
    if (_switchedBackAt > 0 && now - _switchedBackAt < 180000) {
      _returnFails++;
      _returnBlockedUntil =
          now + min(30, 5 * (1 << min(_returnFails, 3))) * 60000;
    }
    await _useGateway(true);
    return;
  }
  // On the gateway: go back once the main server answers again for a few minutes,
  // and only while no session is running.
  if (_netTick % 20 != 0 || now < _returnBlockedUntil) return;
  if (conns == 0 && await dlNetMeasure(dlNetBrandHost) >= 0) {
    _goodPrimary++;
  } else {
    _goodPrimary = 0;
  }
  if (_goodPrimary >= 3) {
    _goodPrimary = 0;
    _switchedBackAt = now;
    await _useGateway(false);
  }
}

Future<void> _useGateway(bool on) async {
  _switching = true;
  try {
    await bind.mainSetOption(key: _kGateway, value: on ? 'Y' : 'N');
    await setServerConfig(
        null,
        null,
        on
            ? ServerConfig(
                idServer: dlNetGatewayHost,
                relayServer: dlNetGatewayHost,
                apiServer: 'https://$dlNetGatewayHost',
                key: _dlNetKey)
            : ServerConfig());
    _badSince = 0;
    dlNetViaGateway.value = on;
    dlNetPing.value = -2;
  } finally {
    _switching = false;
  }
}

Future<void> _restoreUdp() async {
  await bind.mainSetOption(key: _kUdpOff, value: 'N');
  await bind.mainSetOption(key: _kUdpAuto, value: 'N');
}

/// Before the user picks a server by hand: leave gateway mode cleanly.
Future<void> dlNetLeaveGateway() async {
  if (bind.mainGetOptionSync(key: _kUdpAuto) == 'Y') await _restoreUdp();
  if (bind.mainGetOptionSync(key: _kGateway) == 'Y') {
    await bind.mainSetOption(key: _kGateway, value: 'N');
  }
  dlNetViaGateway.value = false;
}

Color dlNetColor() => dlNetStatus.value == 1
    ? const Color(0xFF22C58B)
    : (dlNetStatus.value == 0 ? const Color(0xFFE8B44C) : const Color(0xFFEB5050));

/// Which DeskLink server is in use: Iran (main) or Singapore (gateway). Empty for a
/// personal server.
String dlNetPlace() {
  final h = dlNetActiveHost();
  if (dlNetGatewayHost.isNotEmpty && h == dlNetGatewayHost) {
    return dlT('سنگاپور', 'Singapore');
  }
  return h == dlNetBrandHost ? dlT('ایران', 'Iran') : '';
}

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
    if (r == 'sg') await _useGateway(true);
    if (r == 'iran' && _onGateway) await _useGateway(false);
  }

  @override
  Widget build(BuildContext context) {
    if (dlNetGatewayHost.isEmpty) return const SizedBox.shrink();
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
            seg('iran', 'ایران', 'Iran'),
            seg('sg', 'سنگاپور', 'Singapore'),
          ]),
        ),
        const SizedBox(height: 4),
        Text(
            _route == ''
                ? dlT('اگر سرور ایران در دسترس نباشد (مثلاً با VPN)، خودکار از سنگاپور وصل می‌شود.',
                    'Uses Singapore by itself when the Iran server can\'t be reached (e.g. with a VPN).')
                : dlT('دستگاه‌ها و ID در هر دو مسیر یکی است.',
                    'Devices and IDs are the same on both routes.'),
            style: TextStyle(fontSize: 11.5, height: 1.5, color: DLC.mute(context))),
      ]),
    );
  }
}
