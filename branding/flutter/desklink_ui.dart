// DESKLINK-BRAND: shared DeskLink look (desktop + Android): palette, glass, peer cards with
// screen previews, filter chips, page header, connection history.

export 'desklink_wol.dart';
import 'desklink_wol.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as img2;
import 'package:path_provider/path_provider.dart';

// ---------------------------------------------------------------- palette

class DLC {
  static const accent = Color(0xFF14A89B);
  static bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color bg(BuildContext c) =>
      dark(c) ? const Color(0xFF0A0F10) : const Color(0xFFE8F0EE);
  static Color glass(BuildContext c) =>
      dark(c) ? const Color(0x0EFFFFFF) : const Color(0x8CFFFFFF);
  static Color glass2(BuildContext c) =>
      dark(c) ? const Color(0x16FFFFFF) : const Color(0xBDFFFFFF);
  static Color stroke(BuildContext c) =>
      dark(c) ? const Color(0x1AFFFFFF) : const Color(0xF2FFFFFF);
  static Color tile(BuildContext c) =>
      dark(c) ? const Color(0x10FFFFFF) : const Color(0xB3FFFFFF);
  static Color text(BuildContext c) =>
      dark(c) ? const Color(0xFFEAF1F0) : const Color(0xFF11201F);
  static Color sub(BuildContext c) =>
      dark(c) ? const Color(0xFFAEBBBB) : const Color(0xFF425456);
  static Color mute(BuildContext c) =>
      dark(c) ? const Color(0xFF8B9A9B) : const Color(0xFF56676A);
  static Color soft(BuildContext c) =>
      dark(c) ? const Color(0x3314A89B) : const Color(0x2414A89B);
  static Color acc(BuildContext c) =>
      dark(c) ? const Color(0xFF5FE0D2) : const Color(0xFF0A6F66);
  static Color input(BuildContext c) =>
      dark(c) ? const Color(0x47000000) : const Color(0xD9FFFFFF);
  static const online = Color(0xFF22C58B);
  static const walls = [
    [Color(0xFF1F6F6A), Color(0xFF0F2B3A)],
    [Color(0xFF2C5D8F), Color(0xFF14243F)],
    [Color(0xFF5A4A8A), Color(0xFF1D1830)],
    [Color(0xFF8F5A2C), Color(0xFF2B1A12)],
    [Color(0xFF3B6B4A), Color(0xFF122219)],
    [Color(0xFF7A3D5C), Color(0xFF25121C)],
  ];
}

bool get dlFa {
  final l = bind.mainGetLocalOption(key: 'lang');
  if (l == 'fa') return true;
  if (l.isNotEmpty && l != 'default') return false;
  return !kIsWeb && Platform.localeName.toLowerCase().startsWith('fa');
}

String dlT(String fa, String en) => dlFa ? fa : en;

TextDirection get dlDir => dlFa ? TextDirection.rtl : TextDirection.ltr;

String dlNum(String s) {
  if (!dlFa) return s;
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  return s.replaceAllMapped(RegExp(r'[0-9]'), (m) => fa[int.parse(m[0]!)]);
}

class DLGlass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool strong;
  final Color? border;
  const DLGlass(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18),
      this.radius = 18,
      this.strong = false,
      this.border});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: strong ? DLC.glass2(context) : DLC.glass(context),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
                color: border ?? DLC.stroke(context),
                width: border == null ? 1 : 1.5),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- filters

/// Chip filter for the peer grids: '', 'online', 'fav', 'windows', 'android', 'linux'.
final dlPeerChip = ''.obs;
final RxSet<String> dlFavIds = <String>{}.obs;
DateTime _dlFavAt = DateTime.fromMillisecondsSinceEpoch(0);

Future<void> dlRefreshFavs({bool force = false}) async {
  if (!force && DateTime.now().difference(_dlFavAt).inSeconds < 3) return;
  _dlFavAt = DateTime.now();
  try {
    final favs = await bind.mainGetFav();
    dlFavIds
      ..clear()
      ..addAll(favs.map((e) => e.toString()));
  } catch (e) {
    debugPrint('DeskLink favs: $e');
  }
}

bool dlPeerFilter(Peer p) {
  final pl = p.platform.toLowerCase();
  switch (dlPeerChip.value) {
    case 'online':
      return p.online;
    case 'fav':
      return dlFavIds.contains(p.id);
    case 'windows':
      return pl.contains('windows');
    case 'android':
      return pl.contains('android');
    case 'linux':
      return pl.contains('linux');
    default:
      return true;
  }
}

void dlSetChip(String v) {
  dlPeerChip.value = v;
  if (v == 'fav') dlRefreshFavs(force: true);
  peerSort.refresh();
}

// ---------------------------------------------------------------- previews

const _dlThumbOption = 'desklink-thumbs';
final dlThumbTick = 0.obs;
final Map<String, String> _dlThumbPending = {};
String? _dlThumbDir;

bool get dlThumbsEnabled =>
    bind.mainGetLocalOption(key: _dlThumbOption) != 'N';

Future<String> _dlThumbsDir() async {
  if (_dlThumbDir != null) return _dlThumbDir!;
  final base = await getApplicationSupportDirectory();
  final d = Directory('${base.path}${Platform.pathSeparator}desklink_thumbs');
  if (!d.existsSync()) d.createSync(recursive: true);
  _dlThumbDir = d.path;
  return d.path;
}

String _dlSafe(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

/// Preview file for [id], or null when there is none yet.
File? dlThumbFile(String id) {
  final dir = _dlThumbDir;
  if (dir == null) {
    _dlThumbsDir().then((_) => dlThumbTick.value++);
    return null;
  }
  final f = File('$dir${Platform.pathSeparator}${_dlSafe(id)}.jpg');
  return f.existsSync() ? f : null;
}

/// Called when a remote-control session shows its first frame: takes a small
/// preview of the remote screen after a few seconds and again every few minutes.
void dlScheduleThumb(FFI ffi, String id) {
  if (kIsWeb || !isDesktop || !dlThumbsEnabled) return;
  Timer? periodic;
  void shoot() {
    if (ffi.closed) {
      periodic?.cancel();
      return;
    }
    try {
      final ok = bind.sessionGetCommonSync(
          sessionId: ffi.sessionId, key: 'is_screenshot_supported', param: '');
      final display = ffi.ffiModel.pi.currentDisplay;
      if (ok != 'true' ||
          display == kAllDisplayValue ||
          ffi.ffiModel.timerScreenshot != null) {
        return;
      }
      _dlThumbPending[ffi.sessionId.toString()] = id;
      bind.sessionTakeScreenshot(sessionId: ffi.sessionId, display: display);
    } catch (e) {
      debugPrint('DeskLink preview: $e');
    }
  }

  Timer(const Duration(seconds: 8), () {
    shoot();
    periodic = Timer.periodic(const Duration(minutes: 5), (_) => shoot());
  });
}

/// Handles a screenshot event that DeskLink asked for (returns false otherwise,
/// so the normal "take screenshot" dialog still works).
bool dlHandleThumbScreenshot(Map<String, dynamic> evt, SessionID sessionId) {
  final id = _dlThumbPending.remove(sessionId.toString());
  if (id == null) return false;
  final msg = evt['msg'] ?? '';
  if (msg.toString().isNotEmpty) return true;
  () async {
    try {
      final dir = await _dlThumbsDir();
      final full = '$dir${Platform.pathSeparator}${_dlSafe(id)}.full.png';
      final res = await bind.sessionHandleScreenshot(
          sessionId: sessionId, action: '0:$full');
      if (res.isNotEmpty) return;
      final out = '$dir${Platform.pathSeparator}${_dlSafe(id)}.jpg';
      await compute(_dlShrink, [full, out]);
      dlThumbTick.value++;
    } catch (e) {
      debugPrint('DeskLink preview save: $e');
    }
  }();
  return true;
}

Future<void> _dlShrink(List<String> paths) async {
  final src = File(paths[0]);
  try {
    final im = img2.decodeImage(await src.readAsBytes());
    if (im == null) return;
    final small = img2.copyResize(im, width: 480);
    await File(paths[1]).writeAsBytes(img2.encodeJpg(small, quality: 80));
  } finally {
    if (src.existsSync()) src.deleteSync();
  }
}

/// Android: show the whole remote screen, fitted and centered, when a session starts.
void dlMobileFit(FFI ffi) {
  if (!isMobile) return;
  // Wait for the password keyboard to close and for upstream to restore its saved
  // canvas, then fit the whole remote screen and center it (so one-finger moves
  // only the mouse; the picture stays put unless the user zooms in).
  for (final ms in [400, 1200]) {
    Future.delayed(Duration(milliseconds: ms), () => dlFitNow(ffi));
  }
  showToast(
      dlT('یک انگشت: حرکت ماوس · ضربه: کلیک · دو انگشت: زوم و جابه‌جایی',
          'One finger: move mouse · Tap: click · Two fingers: zoom and pan'),
      timeout: const Duration(seconds: 5));
}

void dlFitNow(FFI ffi) {
  try {
    final c = ffi.canvasModel;
    c.updateSize();
    final w = c.getDisplayWidth().toDouble();
    final h = c.getDisplayHeight().toDouble();
    final sz = c.size;
    if (w <= 0 || h <= 0 || sz.width <= 0 || sz.height <= 0) return;
    final s = sz.width / w < sz.height / h ? sz.width / w : sz.height / h;
    c.update((sz.width - w * s) / 2, (sz.height - h * s) / 2, s);
    debugPrint('DLFIT display=${w}x$h canvas=${sz.width}x${sz.height} scale=$s '
        'image=${ffi.imageModel.image?.width}x${ffi.imageModel.image?.height}');
    Future.delayed(const Duration(seconds: 3), () => debugPrint(
        'DLFIT later x=${c.x} y=${c.y} scale=${c.scale} canvas=${c.size}'));
  } catch (e) {
    debugPrint('DeskLink fit: $e');
  }
}

// ---------------------------------------------------------------- history

const _dlHistoryKey = 'desklink-history';

class DLHistoryItem {
  final String id;
  final int start; // ms since epoch
  int dur; // seconds
  DLHistoryItem(this.id, this.start, this.dur);
}

List<DLHistoryItem> dlHistory() {
  try {
    final raw = bind.mainGetLocalOption(key: _dlHistoryKey);
    if (raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map((e) => DLHistoryItem('${e['id']}', e['s'] as int, e['d'] as int))
        .toList();
  } catch (e) {
    debugPrint('DeskLink history: $e');
    return [];
  }
}

Future<void> _dlSaveHistory(List<DLHistoryItem> l) => bind.mainSetLocalOption(
    key: _dlHistoryKey,
    value: jsonEncode(l
        .take(200)
        .map((e) => {'id': e.id, 's': e.start, 'd': e.dur})
        .toList()));

void dlSessionStarted(String id) {
  if (id.isEmpty) return;
  final l = dlHistory();
  l.insert(0, DLHistoryItem(id, DateTime.now().millisecondsSinceEpoch, -1));
  _dlSaveHistory(l);
}

void dlSessionEnded(String id) {
  if (id.isEmpty) return;
  final l = dlHistory();
  for (final e in l) {
    if (e.id == id && e.dur < 0) {
      e.dur =
          (DateTime.now().millisecondsSinceEpoch - e.start) ~/ 1000;
      break;
    }
  }
  _dlSaveHistory(l);
}

String dlDuration(int sec) {
  if (sec < 0) return dlT('در حال اتصال', 'Active');
  if (sec < 60) return dlT('کمتر از ۱ دقیقه', '< 1 min');
  final m = sec ~/ 60;
  if (m < 60) return dlNum(dlT('$m دقیقه', '$m min'));
  final h = m ~/ 60, r = m % 60;
  return dlNum(dlT(r == 0 ? '$h ساعت' : '$h ساعت و $r دقیقه',
      r == 0 ? '$h h' : '$h h $r min'));
}

// ---------------------------------------------------------------- peer card

class DLPeerCard extends StatefulWidget {
  final Peer peer;
  final VoidCallback onConnect;
  final VoidCallback? onFile;
  final void Function(Offset globalPos)? onMore;
  final String meta;
  final String? tag;
  final Color? tagColor;
  final bool? selected; // null: not in multi-select mode
  const DLPeerCard(
      {super.key,
      required this.peer,
      required this.onConnect,
      this.onFile,
      this.onMore,
      this.meta = '',
      this.tag,
      this.tagColor,
      this.selected});

  @override
  State<DLPeerCard> createState() => _DLPeerCardState();
}

class _DLPeerCardState extends State<DLPeerCard> {
  bool _hover = false;

  String get _name {
    final p = widget.peer;
    if (p.alias.isNotEmpty) return p.alias;
    if (p.hostname.isNotEmpty) return p.hostname;
    return formatID(p.id);
  }

  Widget _osBadge() {
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: const Color(0x59000000),
          borderRadius: BorderRadius.circular(8)),
      child: widget.peer.platform.isEmpty
          ? const Icon(Icons.computer_rounded, size: 14, color: Colors.white)
          : ColorFiltered(
              colorFilter:
                  const ColorFilter.mode(Colors.white, BlendMode.srcIn),
              child: getPlatformImage(widget.peer.platform, size: 15)),
    );
  }

  Widget _preview() {
    final p = widget.peer;
    final w = DLC.walls[p.id.hashCode.abs() % DLC.walls.length];
    return Obx(() {
      dlThumbTick.value; // rebuild when a new preview is saved
      final f = dlThumbFile(p.id);
      if (f != null) {
        return Image.file(f,
            key: ValueKey('${p.id}-${f.lastModifiedSync()}'),
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _placeholder(w));
      }
      return _placeholder(w);
    });
  }

  Widget _placeholder(List<Color> w) => Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
              center: const Alignment(0.4, -0.8), radius: 1.3, colors: w),
        ),
        alignment: Alignment.center,
        child: Opacity(
          opacity: 0.35,
          child: widget.peer.platform.isEmpty
              ? const Icon(Icons.desktop_windows_rounded,
                  size: 38, color: Colors.white)
              : ColorFiltered(
                  colorFilter:
                      const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                  child: getPlatformImage(widget.peer.platform, size: 40)),
        ),
      );

  Widget _square(IconData icon, VoidCallback? onTap,
      {void Function(Offset)? onTapAt}) {
    return GestureDetector(
      onTapUp: (d) {
        if (onTapAt != null) {
          onTapAt(d.globalPosition);
        } else {
          onTap?.call();
        }
      },
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: const Color(0x29FFFFFF),
            borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 18, color: Colors.white),
      ),
    );
  }

  Widget _overlay() {
    return Container(
      color: const Color(0x8C060E10),
      alignment: Alignment.center,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          onTap: widget.onConnect,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: DLC.accent,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(color: Color(0x6614A89B), blurRadius: 18, offset: Offset(0, 6))
              ],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.link_rounded, size: 17, color: Colors.white),
              const SizedBox(width: 7),
              Text(dlT('اتصال', 'Connect'),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5)),
            ]),
          ),
        ),
        if (widget.onFile != null) ...[
          const SizedBox(width: 10),
          _square(Icons.folder_outlined, widget.onFile),
        ],
        if (widget.onMore != null) ...[
          const SizedBox(width: 10),
          _square(Icons.more_vert_rounded, null, onTapAt: widget.onMore),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.peer;
    final sel = widget.selected;
    final hover = _hover && sel == null && !isMobile;
    final fav = dlFavIds.contains(p.id);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        transform: Matrix4.translationValues(0, hover ? -3 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: hover
              ? const [
                  BoxShadow(
                      color: Color(0x3314A89B),
                      blurRadius: 40,
                      offset: Offset(0, 14))
                ]
              : const [],
        ),
        child: DLGlass(
          padding: EdgeInsets.zero,
          border: hover || sel == true ? const Color(0xAA14A89B) : null,
          child: Column(children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(fit: StackFit.expand, children: [
                    _preview(),
                    Positioned(left: 7, top: 7, child: _osBadge()),
                    if (fav)
                      const Positioned(
                          right: 7,
                          top: 7,
                          child: Icon(Icons.star_rounded,
                              size: 19, color: Color(0xFFF5C542))),
                    if (widget.tag != null && widget.tag!.isNotEmpty)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                              color: const Color(0x73000000),
                              borderRadius: BorderRadius.circular(10)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (widget.tagColor != null) ...[
                              Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                      color: widget.tagColor,
                                      borderRadius: BorderRadius.circular(2))),
                              const SizedBox(width: 5),
                            ],
                            Text(widget.tag!,
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.white)),
                          ]),
                        ),
                      ),
                    dlWolCardLayer(
                        peer: p, hover: hover, hoverOverlay: _overlay),
                    if (sel != null)
                      Positioned(
                        right: 7,
                        top: 7,
                        child: Icon(
                            sel
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 22,
                            color: sel ? DLC.accent : Colors.white70),
                      ),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 10, 13, 11),
              child: Row(children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: p.online ? DLC.online : const Color(0xFF8A9496),
                    shape: BoxShape.circle,
                    boxShadow: p.online
                        ? const [
                            BoxShadow(color: Color(0x3322C58B), spreadRadius: 3)
                          ]
                        : null,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: DLC.text(context))),
                      Text(formatID(p.id),
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: 12, color: DLC.mute(context))),
                    ],
                  ),
                ),
                if (widget.meta.isNotEmpty)
                  Text(widget.meta,
                      textAlign: TextAlign.end,
                      style:
                          TextStyle(fontSize: 11.5, color: DLC.mute(context))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- page parts

class DLChips extends StatelessWidget {
  final List<MapEntry<String, String>> items; // value -> label
  final String selected;
  final ValueChanged<String> onTap;
  const DLChips(
      {super.key,
      required this.items,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final e in items)
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => onTap(e.key),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: e.key == selected
                  ? DLC.soft(context)
                  : DLC.tile(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: e.key == selected
                      ? const Color(0x5514A89B)
                      : DLC.stroke(context)),
            ),
            child: Text(e.value,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        e.key == selected ? FontWeight.w600 : FontWeight.w400,
                    color: e.key == selected
                        ? DLC.acc(context)
                        : DLC.sub(context))),
          ),
        ),
    ]);
  }
}

class DLSearchBox extends StatelessWidget {
  final double width;
  const DLSearchBox({super.key, this.width = 270});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 40,
      child: TextField(
        controller: peerSearchTextController,
        onChanged: (v) => peerSearchText.value = v,
        style: TextStyle(fontSize: 13.5, color: DLC.text(context)),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          hintText: dlT('جستجوی نام یا ID', 'Search name or ID'),
          hintStyle: TextStyle(fontSize: 13, color: DLC.mute(context)),
          prefixIcon:
              Icon(Icons.search_rounded, size: 18, color: DLC.mute(context)),
          filled: true,
          fillColor: DLC.tile(context),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: DLC.stroke(context))),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: DLC.stroke(context))),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: DLC.accent, width: 1.4)),
        ),
      ),
    );
  }
}

class DLViewToggle extends StatelessWidget {
  const DLViewToggle({super.key});

  @override
  Widget build(BuildContext context) {
    Widget b(PeerUiType t, IconData icon) => Obx(() {
          final on = peerCardUiType.value == t ||
              (t == PeerUiType.grid && peerCardUiType.value == PeerUiType.tile);
          return InkWell(
            onTap: () {
              peerCardUiType.value = t;
              bind.setLocalFlutterOption(
                  k: kOptionPeerCardUiType, v: t.index.toString());
            },
            child: Container(
              width: 40,
              height: 38,
              alignment: Alignment.center,
              color: on ? DLC.soft(context) : DLC.tile(context),
              child: Icon(icon,
                  size: 18, color: on ? DLC.acc(context) : DLC.mute(context)),
            ),
          );
        });
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DLC.stroke(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b(PeerUiType.grid, Icons.grid_view_rounded),
        b(PeerUiType.list, Icons.view_list_rounded),
      ]),
    );
  }
}

class DLPageHeader extends StatelessWidget {
  final String title;
  final Widget? subtitle;
  final List<Widget> actions;
  const DLPageHeader(
      {super.key, required this.title, this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 14),
      child: Row(children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title,
                style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: DLC.text(context))),
            if (subtitle != null)
              DefaultTextStyle.merge(
                  style: TextStyle(fontSize: 12.5, color: DLC.mute(context)),
                  child: subtitle!),
          ],
        ),
        const Spacer(),
        for (final a in actions) ...[const SizedBox(width: 10), a],
      ]),
    );
  }
}

/// Copies [text] and shows the usual toast.
void dlCopy(String text) {
  Clipboard.setData(ClipboardData(text: text));
  showToast(translate('Copied'));
}

/// 40x23 switch from the DeskLink design (knob moves to the end when on).
class DLToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const DLToggle({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return GestureDetector(
      onTap: enabled ? () => onChanged!(!value) : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 40,
          height: 23,
          padding: const EdgeInsets.all(3.5),
          decoration: BoxDecoration(
            color: value ? DLC.accent : const Color(0x738090A0),
            borderRadius: BorderRadius.circular(12),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 150),
            alignment: value
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: Color(0x4D000000),
                      blurRadius: 3,
                      offset: Offset(0, 1))
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
