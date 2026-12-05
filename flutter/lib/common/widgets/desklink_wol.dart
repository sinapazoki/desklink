// DeskLink remote wake: turn on a switched-off computer through a "waker" device
// (a PC or phone left on in the same network). The server pairs them by public IP:
// https://panel.desklink.ir/wol (server/wol-broker.py).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/desklink_ui.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:settings_ui/settings_ui.dart';

const _wolBase = 'https://panel.desklink.ir/wol';
const _kTarget = 'desklink-wol-target';
const _kWaker = 'desklink-wol-waker';
const _kToken = 'desklink-wol-token';
const _kMacs = 'desklink-wol-macs';
const _kNicOk = 'desklink-wol-nic-ok';

final RxSet<String> dlWolReady = <String>{}.obs;
final RxSet<String> dlWolWaking = <String>{}.obs;
final RxList<String> dlWolGroup = <String>[].obs;
final Set<String> _watched = {};
Timer? _wolTimer;
int _wolTick = 0;

String _opt(String k) => bind.mainGetLocalOption(key: k);
bool get dlWolTarget => _opt(_kTarget) == 'Y';
bool get dlWolWaker => _opt(_kWaker) == 'Y';

String _token() {
  var t = _opt(_kToken);
  if (t.length < 16) {
    const c = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final r = Random.secure();
    t = List.generate(40, (_) => c[r.nextInt(c.length)]).join();
    bind.mainSetLocalOption(key: _kToken, value: t);
  }
  return t;
}

Future<Map<String, dynamic>?> _post(String path, Map<String, dynamic> body) async {
  try {
    final r = await http
        .post(Uri.parse('$_wolBase/$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body))
        .timeout(const Duration(seconds: 12));
    final m = jsonDecode(r.body);
    if (m is Map<String, dynamic>) return m..['_code'] = r.statusCode;
  } catch (e) {
    debugPrint('DeskLink wol $path: $e');
  }
  return null;
}

/// Start the background loop (status of watched devices; jobs when this is a waker).
void dlWolStart() {
  if (_wolTimer != null) return;
  _wolTimer = Timer.periodic(const Duration(seconds: 15), (_) => _wolLoop());
  Future.delayed(const Duration(seconds: 3), () {
    dlWolRegister();
    _wolLoop();
  });
}

/// Devices shown on screen ask the server whether they can be woken.
void dlWolWatch(String id) {
  if (_watched.add(id)) {
    dlWolStart();
    if (_watched.length == 1 || _wolTick > 0) _wolStatus();
  }
}

Future<void> dlWolRegister() async {
  if (!dlWolTarget && !dlWolWaker) return;
  final id = await bind.mainGetMyId();
  if (id.isEmpty) return;
  final macs = _opt(_kMacs).split(',').where((m) => m.isNotEmpty).toList();
  await _post('register', {
    'id': id,
    'token': _token(),
    'macs': dlWolTarget ? macs : <String>[],
    'target': dlWolTarget,
    'waker': dlWolWaker,
  });
}

Future<void> _wolStatus() async {
  if (_watched.isEmpty) return;
  final m = await _post('status', {'ids': _watched.take(200).toList()});
  final ready = (m?['ready'] as List?)?.map((e) => '$e').toSet();
  if (ready == null) return;
  if (!setEquals(ready, dlWolReady.toSet())) {
    dlWolReady
      ..clear()
      ..addAll(ready);
  }
}

Future<void> _wolLoop() async {
  _wolTick++;
  if (_wolTick % 40 == 0) dlWolRegister();
  if (_wolTick % 2 == 1) _wolStatus();
  if (!dlWolWaker) return;
  final id = await bind.mainGetMyId();
  final m = await _post('poll', {'id': id, 'token': _token()});
  if (m == null) return;
  for (final mac in (m['macs'] as List? ?? [])) {
    await dlWolSend('$mac');
  }
  final g = (m['targets'] as List? ?? []).map((e) => '$e').toList();
  if (!listEquals(g, dlWolGroup.toList())) dlWolGroup.assignAll(g);
}

Future<void> dlWolSend(String mac) async {
  final b = mac.split(':').map((h) => int.tryParse(h, radix: 16) ?? 0).toList();
  if (b.length != 6) return;
  final pkt = <int>[...List.filled(6, 0xFF), for (var i = 0; i < 16; i++) ...b];
  try {
    final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    s.broadcastEnabled = true;
    for (var i = 0; i < 3; i++) {
      s.send(pkt, InternetAddress('255.255.255.255'), 9);
      s.send(pkt, InternetAddress('255.255.255.255'), 7);
    }
    s.close();
  } catch (e) {
    debugPrint('DeskLink wol send: $e');
  }
}

String dlWolName(String id) {
  for (final p in gFFI.recentPeersModel.peers) {
    if (p.id == id) {
      if (p.alias.isNotEmpty) return p.alias;
      if (p.hostname.isNotEmpty) return p.hostname;
    }
  }
  return formatID(id);
}

// ---------------------------------------------------------------- wake flow

Future<void> dlWolWake(BuildContext context, String id) async {
  if (dlWolWaking.contains(id)) return;
  dlWolWaking.add(id);
  final m = await _post('wake', {'id': id});
  if (m == null || m['ok'] != true) {
    dlWolWaking.remove(id);
    dlWolReady.remove(id);
    showToast(m?['error'] == 'nowaker'
        ? dlT('الان هیچ دستگاه بیدارکننده‌ای در شبکه‌ی این سیستم روشن نیست.',
            'No waker device is on in that network right now.')
        : dlT('سرور جواب نداد. دوباره امتحان کنید.',
            'The server did not answer. Try again.'));
    return;
  }
  if (!context.mounted) return;
  final body = _DLWolProgress(id: id, via: dlWolName('${m['via']}'));
  if (isMobile) {
    showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (_) => body);
  } else {
    showDialog(
        context: context,
        barrierColor: Colors.transparent,
        builder: (_) => Align(
            alignment: AlignmentDirectional.bottomEnd,
            child: Padding(padding: const EdgeInsets.all(26), child: body)));
  }
}

class _DLWolProgress extends StatefulWidget {
  final String id;
  final String via;
  const _DLWolProgress({required this.id, required this.via});
  @override
  State<_DLWolProgress> createState() => _DLWolProgressState();
}

class _DLWolProgressState extends State<_DLWolProgress> {
  static const _key = 'DLWolProgress';
  static const _limit = 240;
  int _sec = 0;
  bool _online = false;
  bool _auto = true;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    platformFFI.registerEventHandler('callback_query_onlines', _key, (evt) async {
      final on = '${evt['onlines'] ?? ''}'.split(',');
      if (on.contains(widget.id) && !_online) _done();
    });
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _online) return;
      setState(() => _sec++);
      if (_sec % 5 == 0 && _sec <= _limit) {
        bind.queryOnlines(ids: [widget.id]);
      }
      if (_sec == _limit) dlWolWaking.remove(widget.id);
    });
  }

  void _done() {
    dlWolWaking.remove(widget.id);
    if (!mounted) return;
    setState(() => _online = true);
    if (_auto) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        final ctx = context;
        Navigator.of(ctx).pop();
        connect(ctx, widget.id);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    platformFFI.unregisterEventHandler('callback_query_onlines', _key);
    super.dispose();
  }

  String _clock(int s) =>
      dlNum('${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}');

  Widget _step(String state, String text, [String? sub]) {
    final done = state == 'done', now = state == 'now', fail = state == 'fail';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? DLC.accent : (fail ? Colors.orange : null),
            border: done || fail
                ? null
                : Border.all(
                    color: now ? DLC.accent : DLC.stroke(context),
                    width: now ? 2.5 : 1.5),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : fail
                  ? const Icon(Icons.priority_high_rounded,
                      size: 16, color: Colors.white)
                  : now
                      ? Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                              color: DLC.accent, shape: BoxShape.circle))
                      : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text,
                style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    fontWeight:
                        state == 'todo' ? FontWeight.w500 : FontWeight.w700,
                    color: state == 'todo'
                        ? DLC.mute(context)
                        : DLC.text(context))),
            if (sub != null)
              Text(sub,
                  style: TextStyle(
                      fontSize: 12, height: 1.5, color: DLC.mute(context))),
          ]),
        ),
      ]),
    );
  }

  Widget _btn(String label, VoidCallback onTap, {bool on = false}) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? DLC.accent.withOpacity(0.18) : DLC.tile(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: on ? DLC.accent.withOpacity(0.5) : DLC.stroke(context)),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: on ? DLC.acc(context) : DLC.text(context))),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final timeout = !_online && _sec >= _limit;
    final name = dlWolName(widget.id);
    return Directionality(
      textDirection: dlDir,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: isMobile ? double.infinity : 430,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(
            color: DLC.bg(context),
            borderRadius: isMobile
                ? const BorderRadius.vertical(top: Radius.circular(24))
                : BorderRadius.circular(20),
            border: Border.all(color: DLC.stroke(context)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x59000000), blurRadius: 40, offset: Offset(0, 14))
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: DLC.accent.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.power_settings_new_rounded,
                    size: 20, color: DLC.acc(context)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(dlT('روشن کردن «$name»', 'Turning on "$name"'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: DLC.text(context))),
                      Text(dlT('معمولاً کمتر از ۱ دقیقه', 'Usually under a minute'),
                          style: TextStyle(
                              fontSize: 12, color: DLC.mute(context))),
                    ]),
              ),
            ]),
            const SizedBox(height: 6),
            _step('done', dlT('پیام روشن شدن فرستاده شد', 'Wake signal sent'),
                dlT('از طریق «${widget.via}» که در همان شبکه روشن است',
                    'Through "${widget.via}", which is on in the same network')),
            _step(
                _online ? 'done' : (timeout ? 'fail' : 'now'),
                timeout
                    ? dlT('روشن نشد', 'It did not turn on')
                    : dlT('منتظر بالا آمدن سیستم… ${_clock(_sec)}',
                        'Waiting for the system… ${_clock(_sec)}'),
                timeout
                    ? dlT(
                        'برق و کابل شبکه‌ی سیستم را چک کنید و ببینید Wake on LAN در BIOS روشن باشد.',
                        'Check its power and network cable, and that Wake on LAN is on in BIOS.')
                    : null),
            _step(_online ? 'done' : 'todo',
                _auto
                    ? dlT('آنلاین شد ← اتصال خودکار', 'Online → connect')
                    : dlT('آنلاین شد', 'Online')),
            const SizedBox(height: 8),
            Row(children: [
              _btn(dlT('پنهان کن', 'Hide'), () => Navigator.of(context).pop()),
              const SizedBox(width: 8),
              _btn(dlT('اتصال خودکار', 'Auto-connect') + (_auto ? ' ✓' : ''),
                  () => setState(() => _auto = !_auto),
                  on: _auto),
            ]),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- device card / row

/// Desktop card layer: "Turn on" for an offline device that can be woken.
Widget dlWolCardLayer(
    {required Peer peer,
    required bool hover,
    required Widget Function() hoverOverlay}) {
  if (!peer.online) dlWolWatch(peer.id);
  return Obx(() {
    final waking = dlWolWaking.contains(peer.id);
    final ready = !peer.online && dlWolReady.contains(peer.id);
    if (!waking && !ready) return hover ? hoverOverlay() : const SizedBox.shrink();
    if (hover && !waking) return hoverOverlay();
    return Builder(
      builder: (context) => Container(
        color: const Color(0x9E060C0E),
        alignment: Alignment.center,
        child: waking
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(
                    width: 30,
                    height: 30,
                    child: CircularProgressIndicator(
                        strokeWidth: 3, color: DLC.accent)),
                const SizedBox(height: 8),
                Text(dlT('در حال روشن شدن…', 'Turning on…'),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ])
            : GestureDetector(
                onTap: () => dlWolWake(context, peer.id),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0x24FFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x4DFFFFFF)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.power_settings_new_rounded,
                        size: 17, color: Colors.white),
                    const SizedBox(width: 7),
                    Text(dlT('روشن کن', 'Turn on'),
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5)),
                  ]),
                ),
              ),
      ),
    );
  });
}

/// Mobile row button: power button instead of "connect" for a device that can be woken.
Widget dlWolRowButton(BuildContext context, Peer peer, Widget connectButton) {
  if (!peer.online) dlWolWatch(peer.id);
  return Obx(() {
    final waking = dlWolWaking.contains(peer.id);
    final ready = !peer.online && dlWolReady.contains(peer.id);
    if (waking) {
      return const SizedBox(
          width: 38,
          height: 38,
          child: Padding(
              padding: EdgeInsets.all(8),
              child: CircularProgressIndicator(
                  strokeWidth: 2.5, color: DLC.accent)));
    }
    if (!ready) return connectButton;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: () => dlWolWake(context, peer.id),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
            color: DLC.accent.withOpacity(0.18),
            borderRadius: BorderRadius.circular(11)),
        child: Icon(Icons.power_settings_new_rounded,
            size: 19, color: DLC.acc(context)),
      ),
    );
  });
}

// ---------------------------------------------------------------- Windows checks

class DLWolCheck {
  final List<Map<String, dynamic>> adapters;
  final int? fastStartup; // 1 = on, 0 = off, null = unknown
  DLWolCheck(this.adapters, this.fastStartup);
  List<String> get macs => adapters
      .map((a) => '${a['mac'] ?? ''}'.toUpperCase().replaceAll('-', ':'))
      .where((m) => m.length == 17)
      .toList();
  bool get wired => adapters.isNotEmpty;
  bool get cableUp => adapters.any((a) => a['up'] == true);
  bool? get wolOn {
    final v = adapters.map((a) => '${a['wol'] ?? ''}').where((s) => s.isNotEmpty);
    if (v.isEmpty) return _opt(_kNicOk) == 'Y' ? true : null;
    return v.any((s) => s.toLowerCase() == 'enabled');
  }
}

const _psCheck = r'''
$a = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.MediaType -eq '802.3' } | ForEach-Object {
  $w = $null; try { $w = [string](Get-NetAdapterPowerManagement -Name $_.Name -ErrorAction Stop).WakeOnMagicPacket } catch {}
  [pscustomobject]@{ name = $_.Name; mac = $_.MacAddress; up = ($_.Status -eq 'Up'); wol = $w } })
$f = $null; try { $f = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -ErrorAction Stop).HiberbootEnabled } catch {}
@{ adapters = $a; fast = $f } | ConvertTo-Json -Compress -Depth 3
''';

const _psFix = r'''
param([string]$Out)
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power" /v HiberbootEnabled /t REG_DWORD /d 0 /f | Out-Null
$nics = @(Get-NetAdapter -Physical | Where-Object { $_.MediaType -eq '802.3' })
foreach ($n in $nics) {
  try { Enable-NetAdapterPowerManagement -Name $n.Name -WakeOnMagicPacket -ErrorAction Stop } catch {}
  try { Set-NetAdapterAdvancedProperty -Name $n.Name -RegistryKeyword '*WakeOnMagicPacket' -RegistryValue 1 -ErrorAction Stop } catch {}
  try { powercfg /deviceenablewake "$($n.InterfaceDescription)" | Out-Null } catch {}
}
$a = @($nics | ForEach-Object {
  $w = $null; try { $w = [string](Get-NetAdapterPowerManagement -Name $_.Name -ErrorAction Stop).WakeOnMagicPacket } catch {}
  $v = $null; try { $v = [string](Get-NetAdapterAdvancedProperty -Name $_.Name -RegistryKeyword '*WakeOnMagicPacket' -ErrorAction Stop).RegistryValue } catch {}
  [pscustomobject]@{ mac = $_.MacAddress; wol = $w; adv = $v } })
$f = $null; try { $f = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -ErrorAction Stop).HiberbootEnabled } catch {}
@{ adapters = $a; fast = $f } | ConvertTo-Json -Compress -Depth 3 | Set-Content -Path $Out -Encoding ASCII
''';

Future<DLWolCheck?> dlWolCheck() async {
  if (!Platform.isWindows) return null;
  try {
    final r = await Process.run(
        'powershell', ['-NoProfile', '-NonInteractive', '-Command', _psCheck]);
    final m = jsonDecode('${r.stdout}'.trim());
    var a = m['adapters'];
    if (a is Map) a = [a];
    final list = (a as List? ?? [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final f = m['fast'];
    return DLWolCheck(list, f is num ? f.toInt() : null);
  } catch (e) {
    debugPrint('DeskLink wol check: $e');
    return DLWolCheck([], null);
  }
}

/// Fast Startup off + Wake-on-LAN on for wired adapters (asks for admin once).
/// The elevated script writes what it achieved to a file, because a normal user
/// often cannot read the adapter's power settings afterwards.
Future<bool> dlWolFix() async {
  if (!Platform.isWindows) return false;
  try {
    final dir = await getTemporaryDirectory();
    final sep = Platform.pathSeparator;
    final f = File('${dir.path}${sep}desklink-wol-setup.ps1');
    final out = File('${dir.path}${sep}desklink-wol-result.json');
    if (await out.exists()) await out.delete();
    await f.writeAsString(_psFix);
    await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      "Start-Process -FilePath powershell -Verb RunAs -Wait -WindowStyle Hidden "
          "-ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','\"${f.path}\"','-Out','\"${out.path}\"'"
    ]);
    if (!await out.exists()) return false;
    final m = jsonDecode((await out.readAsString()).replaceAll('\uFEFF', '').trim());
    var a = m['adapters'];
    if (a is Map) a = [a];
    final nicOn = (a as List? ?? []).whereType<Map>().any((e) =>
        '${e['wol']}'.toLowerCase() == 'enabled' || '${e['adv']}' == '1');
    bind.mainSetLocalOption(key: _kNicOk, value: nicOn ? 'Y' : '');
    return true;
  } catch (e) {
    debugPrint('DeskLink wol fix: $e');
    return false;
  }
}

// ---------------------------------------------------------------- settings (desktop)

class DLWolSettings extends StatefulWidget {
  const DLWolSettings({super.key});
  @override
  State<DLWolSettings> createState() => _DLWolSettingsState();
}

class _DLWolSettingsState extends State<DLWolSettings> {
  DLWolCheck? _c;
  bool _busy = false;
  bool _target = dlWolTarget;
  bool _waker = dlWolWaker;

  @override
  void initState() {
    super.initState();
    dlWolStart();
    if (Platform.isWindows) _check();
  }

  Future<void> _check() async {
    final c = await dlWolCheck();
    if (!mounted) return;
    setState(() => _c = c);
    if (c != null && c.macs.isNotEmpty) {
      bind.mainSetLocalOption(key: _kMacs, value: c.macs.join(','));
      if (_target) dlWolRegister();
    }
  }

  Future<void> _fix() async {
    setState(() => _busy = true);
    final ok = await dlWolFix();
    if (!ok) {
      showToast(dlT('انجام نشد. باید اجازه‌ی Admin را تأیید کنید.',
          'Not done: the admin prompt must be accepted.'));
    }
    await _check();
    if (mounted) setState(() => _busy = false);
  }

  void _set(String k, bool v) {
    bind.mainSetLocalOption(key: k, value: v ? 'Y' : '');
    setState(() {
      _target = dlWolTarget;
      _waker = dlWolWaker;
    });
    dlWolRegister();
  }

  Widget _head(IconData icon, String title, String sub, bool on,
      ValueChanged<bool> onChange) {
    return Row(children: [
      Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: DLC.accent.withOpacity(0.16),
            borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 21, color: DLC.acc(context)),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: DLC.text(context))),
          const SizedBox(height: 2),
          Text(sub,
              style: TextStyle(
                  fontSize: 12.5, height: 1.5, color: DLC.mute(context))),
        ]),
      ),
      const SizedBox(width: 12),
      DLToggle(value: on, onChanged: onChange),
    ]);
  }

  Widget _row(bool? ok, String text, {String? action, VoidCallback? onAction}) {
    final good = ok == true;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
          border: Border(top: BorderSide(color: DLC.stroke(context)))),
      child: Row(children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: good ? const Color(0x2E22C58B) : const Color(0x33E8B44C)),
          child: Text(good ? '✓' : '!',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: good
                      ? const Color(0xFF1FAE7A)
                      : const Color(0xFFC98D16))),
        ),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 13.5, height: 1.5, color: DLC.text(context)))),
        if (action != null)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _busy ? null : onAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                  color: DLC.accent.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(10)),
              child: Text(action,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: DLC.acc(context))),
            ),
          ),
      ]),
    );
  }

  void _biosGuide() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: dlDir,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(dlT('روشن کردن Wake on LAN در BIOS', 'Turn on Wake on LAN in BIOS'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(
            child: Text(
                dlT(
                    '۱. کامپیوتر را Restart کنید و همان اول چند بار کلید Delete یا F2 را بزنید (در بعضی مادربردها F10 یا F12).\n'
                        '۲. در BIOS دنبال یکی از این اسم‌ها بگردید، معمولاً در بخش Power یا Advanced:\n'
                        '   Wake on LAN · Power On By PCI-E · Resume by LAN · Wake Up Event\n'
                        '۳. آن را Enabled کنید.\n'
                        '۴. اگر گزینه‌ی ErP یا Deep Sleep هست، آن را Disabled کنید؛ وگرنه کارت شبکه در حالت خاموش برق ندارد.\n'
                        '۵. با F10 ذخیره کنید و خارج شوید.\n\n'
                        'برای امتحان: سیستم را خاموش کنید (برق و کابل شبکه وصل بماند) و از گوشی یا سیستم دیگر «روشن کن» را بزنید.',
                    '1. Restart and press Delete or F2 right away (F10/F12 on some boards).\n'
                        '2. Look under Power or Advanced for: Wake on LAN, Power On By PCI-E, Resume by LAN or Wake Up Event.\n'
                        '3. Set it to Enabled.\n'
                        '4. If there is ErP or Deep Sleep, set it to Disabled.\n'
                        '5. Save and exit with F10.\n\n'
                        'To test: shut down (keep power and cable in) and press "Turn on" from another device.'),
                style: const TextStyle(fontSize: 13.5, height: 1.8)),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(dlT('باشه', 'OK'))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final cards = <Widget>[];
    if (Platform.isWindows) {
      cards.add(DLGlass(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: Column(children: [
          _head(
              Icons.power_settings_new_rounded,
              dlT('روشن کردن این کامپیوتر از راه دور', 'Turn this computer on remotely'),
              dlT('وقتی خاموش است، از هر جا با «روشن کن» بیدارش کنید',
                  'When it is off, wake it from anywhere with "Turn on"'),
              _target,
              (v) => _set(_kTarget, v)),
          if (_target) ...[
            const SizedBox(height: 10),
            if (c == null)
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5)))
            else ...[
              _row(
                  c.wired && c.cableUp,
                  !c.wired
                      ? dlT('کارت شبکه‌ی کابلی پیدا نشد؛ این قابلیت با Wi-Fi معمولاً کار نمی‌کند.',
                          'No wired network adapter; this rarely works over Wi-Fi.')
                      : c.cableUp
                          ? dlT('کارت شبکه‌ی کابلی پیدا شد · ', 'Wired adapter found · ') +
                              c.macs.first
                          : dlT('کابل شبکه وصل نیست؛ سیستم باید با کابل به مودم وصل باشد.',
                              'The network cable is not connected.')),
              _row(
                  c.wolOn,
                  c.wolOn == true
                      ? dlT('Wake-on-LAN در تنظیمات کارت شبکه روشن است', 'Wake-on-LAN is on for the adapter')
                      : dlT('Wake-on-LAN در تنظیمات کارت شبکه باید روشن شود', 'Wake-on-LAN must be turned on for the adapter'),
                  action: c.wolOn == true ? null : dlT('درستش کن', 'Fix it'),
                  onAction: _fix),
              _row(
                  c.fastStartup == 0,
                  c.fastStartup == 0
                      ? dlT('Fast Startup ویندوز خاموش است', 'Windows Fast Startup is off')
                      : dlT('Fast Startup ویندوز روشن است و جلوی روشن شدن را می‌گیرد',
                          'Windows Fast Startup is on and blocks waking'),
                  action: c.fastStartup == 0 ? null : dlT('خاموشش کن', 'Turn off'),
                  onAction: _fix),
              _row(null, dlT('در BIOS گزینه‌ی Wake on LAN را روشن کنید (فقط یک بار)',
                      'Turn on Wake on LAN in BIOS (once)'),
                  action: dlT('راهنما', 'Guide'), onAction: _biosGuide),
            ],
          ],
        ]),
      ));
      cards.add(const SizedBox(height: 16));
    }
    cards.add(DLGlass(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _head(
            Icons.router_outlined,
            dlT('بیدارکننده‌ی این شبکه', 'Waker for this network'),
            dlT('وقتی این دستگاه روشن و DeskLink باز است، دستگاه‌های خاموشِ همین مودم را روشن می‌کند',
                'While this device is on with DeskLink open, it wakes switched-off devices on the same router'),
            _waker,
            (v) => _set(_kWaker, v)),
        if (_waker)
          Obx(() => Padding(
                padding: const EdgeInsets.only(top: 14),
                child: dlWolGroup.isEmpty
                    ? Text(
                        dlT('هنوز دستگاهی در این شبکه «روشن کردن از راه دور» را روشن نکرده است.',
                            'No device in this network has turned on remote wake yet.'),
                        style: TextStyle(fontSize: 12.5, color: DLC.mute(context)))
                    : Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final id in dlWolGroup)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                                color: DLC.tile(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: DLC.stroke(context))),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.desktop_windows_outlined,
                                  size: 14, color: DLC.mute(context)),
                              const SizedBox(width: 6),
                              Text(dlWolName(id),
                                  style: TextStyle(
                                      fontSize: 12.5, color: DLC.text(context))),
                            ]),
                          ),
                      ]),
              )),
      ]),
    ));
    return Directionality(
      textDirection: dlDir,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(22, 18, 26, 4),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, children: cards),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- settings (Android)

AbstractSettingsSection dlWolMobileSection() {
  return CustomSettingsSection(
    child: StatefulBuilder(
      builder: (context, setState) => SettingsSection(
        title: Text(dlT('روشن کردن سیستم خاموش', 'Remote wake')),
        tiles: [
          SettingsTile.switchTile(
            initialValue: dlWolWaker,
            onToggle: (v) {
              bind.mainSetLocalOption(key: _kWaker, value: v ? 'Y' : '');
              dlWolRegister();
              setState(() {});
            },
            leading: const Icon(Icons.router_outlined),
            title: Text(dlT('بیدارکننده‌ی این شبکه', 'Waker for this network')),
            description: Text(dlT(
                'وقتی این گوشی به Wi-Fi همان مودم وصل است و DeskLink باز است، سیستم‌های خاموش آنجا را روشن می‌کند.',
                'While on that Wi-Fi with DeskLink open, this phone wakes switched-off computers there.')),
          ),
        ],
      ),
    ),
  );
}
