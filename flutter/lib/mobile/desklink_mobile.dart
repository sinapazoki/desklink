// DESKLINK-BRAND: Android screens in the DeskLink style: glass bottom bar, Connect page,
// Devices page, share-screen card, glass cards / switches and settings colors.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/desklink_ui.dart';
export 'package:flutter_hbb/common/widgets/desklink_wol.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:settings_ui/settings_ui.dart';

import 'pages/home_page.dart';
import 'package:flutter_hbb/common/widgets/chat_page.dart';
import 'pages/server_page.dart';
import 'pages/settings_page.dart';

final bool dlMobileOn = true;

// ---------------------------------------------------------------- shell

class DLMobileShell extends StatelessWidget {
  final List<PageShape> pages;
  final int index;
  final ValueChanged<int> onTap;
  final Widget? title;
  final Widget? hiddenNav; // keeps upstream's navigationBarKey lookups working
  const DLMobileShell(
      {super.key,
      required this.pages,
      required this.index,
      required this.onTap,
      this.title,
      this.hiddenNav});

  @override
  Widget build(BuildContext context) {
    final dark = DLC.dark(context);
    final page = pages[index];
    final ownHeader = page is DLMobileConnectPage || page is DLMobileDevicesPage;
    // Chat has no tab of its own: show it full height with a back button, and hide the
    // floating tab bar while typing so it never covers the message box.
    final isChat = page is ChatPage;
    final typing = MediaQuery.of(context).viewInsets.bottom > 0;
    return Directionality(
      textDirection: dlDir,
      child: Scaffold(
        backgroundColor: DLC.bg(context),
        extendBody: true,
        appBar: ownHeader
            ? null
            : AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                centerTitle: false,
                foregroundColor: DLC.text(context),
                leading: isChat
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => onTap(0))
                    : null,
                title: DefaultTextStyle.merge(
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w700),
                    child: title ?? Text(page.title)),
                actions: page.appBarActions,
              ),
        body: Stack(children: [
          PositionedDirectional(
            top: -150,
            end: -120,
            child: _blob(360, dark ? const Color(0x5C14A89B) : const Color(0x4714A89B)),
          ),
          PositionedDirectional(
            bottom: -100,
            start: -120,
            child: _blob(320, dark ? const Color(0x572C5D8F) : const Color(0x425A8CC8)),
          ),
          SafeArea(bottom: isChat, child: page),
          if (hiddenNav != null) Offstage(child: hiddenNav),
        ]),
        bottomNavigationBar: isChat || typing
            ? null
            : SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: DLGlass(
              strong: true,
              radius: 24,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                for (var i = 0; i < pages.length; i++)
                  if (pages[i] is! ChatPage)
                    Expanded(child: _navItem(context, pages[i], i == index, i)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _blob(double size, Color c) => ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 80, sigmaY: 80),
        child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      );

  String _shortLabel(PageShape p) {
    if (p is DLMobileConnectPage) return dlT('اتصال', 'Connect');
    if (p is DLMobileDevicesPage) return dlT('دستگاه‌ها', 'Devices');
    if (p is ServerPage) return dlT('اشتراک', 'Share');
    if (p is SettingsPage) return dlT('تنظیمات', 'Settings');
    return p.title;
  }

  Widget _navItem(BuildContext context, PageShape p, bool on, int i) {
    final icon = p.icon is Icon ? (p.icon as Icon).icon : null;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => onTap(i),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 52,
          height: 30,
          decoration: BoxDecoration(
            color: on ? DLC.soft(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(15),
          ),
          child: icon != null
              ? Icon(icon,
                  size: 20, color: on ? DLC.acc(context) : DLC.mute(context))
              : IconTheme(
                  data: IconThemeData(
                      size: 20,
                      color: on ? DLC.acc(context) : DLC.mute(context)),
                  child: p.icon),
        ),
        const SizedBox(height: 3),
        Text(_shortLabel(p),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 11,
                fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                color: on ? DLC.acc(context) : DLC.mute(context))),
      ]),
    );
  }
}

// ---------------------------------------------------------------- shared bits

void _dlPeerMenu(BuildContext context, Peer peer, VoidCallback refresh) {
  final fav = dlFavIds.contains(peer.id);
  showModalBottomSheet(
    context: context,
    backgroundColor: DLC.bg(context),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => Directionality(
      textDirection: dlDir,
      child: SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.link_rounded),
            title: Text(dlT('اتصال', 'Connect')),
            onTap: () {
              Navigator.pop(ctx);
              connect(context, peer.id);
            },
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(translate('Transfer file')),
            onTap: () {
              Navigator.pop(ctx);
              connect(context, peer.id, isFileTransfer: true);
            },
          ),
          ListTile(
            leading: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded),
            title: Text(fav
                ? translate('Remove from Favorites')
                : translate('Add to Favorites')),
            onTap: () async {
              Navigator.pop(ctx);
              final favs = (await bind.mainGetFav()).toList();
              if (fav) {
                favs.remove(peer.id);
              } else if (!favs.contains(peer.id)) {
                favs.add(peer.id);
              }
              await bind.mainStoreFav(favs: favs);
              await dlRefreshFavs(force: true);
              refresh();
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded),
            title: Text(translate('Remove')),
            onTap: () async {
              Navigator.pop(ctx);
              await bind.mainRemovePeer(id: peer.id);
              bind.mainLoadRecentPeers();
              refresh();
            },
          ),
        ]),
      ),
    ),
  );
}

Widget _dlGrid(BuildContext context, List<Peer> peers, VoidCallback refresh,
    {double thumb = 92}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 110),
    child: Column(children: [
      for (final p in peers) _DLPeerRow(peer: p, refresh: refresh),
    ]),
  );
}

class _DLPeerRow extends StatelessWidget {
  final Peer peer;
  final VoidCallback refresh;
  const _DLPeerRow({required this.peer, required this.refresh});

  @override
  Widget build(BuildContext context) {
    final p = peer;
    final name = p.alias.isNotEmpty
        ? p.alias
        : p.hostname.isNotEmpty
            ? p.hostname
            : formatID(p.id);
    final w = DLC.walls[p.id.hashCode.abs() % DLC.walls.length];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => connect(context, p.id),
        onLongPress: () => _dlPeerMenu(context, p, refresh),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: DLC.tile(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: DLC.stroke(context)),
          ),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 64,
                height: 44,
                child: Obx(() {
                  dlThumbTick.value;
                  final f = dlThumbFile(p.id);
                  if (f != null) {
                    return Image.file(f,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        key: ValueKey('${p.id}-${f.lastModifiedSync()}'));
                  }
                  return Container(
                    decoration: BoxDecoration(
                        gradient: RadialGradient(
                            center: const Alignment(0.4, -0.8),
                            radius: 1.3,
                            colors: w)),
                    alignment: Alignment.center,
                    child: p.platform.isEmpty
                        ? const Icon(Icons.computer_rounded,
                            size: 18, color: Colors.white70)
                        : ColorFiltered(
                            colorFilter: const ColorFilter.mode(
                                Colors.white70, BlendMode.srcIn),
                            child: getPlatformImage(p.platform, size: 20)),
                  );
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: DLC.text(context))),
                  const SizedBox(height: 2),
                  Row(children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.online
                              ? DLC.online
                              : const Color(0xFF8A9496)),
                    ),
                    const SizedBox(width: 6),
                    Text(formatID(p.id),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            fontSize: 12, color: DLC.mute(context))),
                    if (dlFavIds.contains(p.id)) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.star_rounded,
                          size: 14, color: Color(0xFFF5C542)),
                    ],
                  ]),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _dlPeerMenu(context, p, refresh),
              icon: Icon(Icons.more_vert_rounded,
                  size: 20, color: DLC.mute(context)),
            ),
            dlWolRowButton(
                context,
                p,
                InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: () => connect(context, p.id),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: DLC.accent,
                    borderRadius: BorderRadius.circular(11)),
                child: const Icon(Icons.link_rounded,
                    size: 18, color: Colors.white),
              ),
            )),
          ]),
        ),
      ),
    );
  }
}

mixin _DLPeersLoader<T extends StatefulWidget> on State<T> {
  Timer? _onlineTimer;

  void dlStartPeers() {
    gFFI.recentPeersModel.addListener(_changed);
    bind.mainLoadRecentPeers();
    dlRefreshFavs(force: true).then((_) => _changed());
    _onlineTimer = Timer.periodic(const Duration(seconds: 20), (_) => _query());
    Future.delayed(const Duration(seconds: 1), _query);
  }

  void _query() {
    final ids = gFFI.recentPeersModel.peers.map((e) => e.id).toList();
    if (ids.isNotEmpty) bind.queryOnlines(ids: ids);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void dlStopPeers() {
    _onlineTimer?.cancel();
    gFFI.recentPeersModel.removeListener(_changed);
  }
}

// ---------------------------------------------------------------- connect page

class DLMobileConnectPage extends StatefulWidget implements PageShape {
  DLMobileConnectPage({super.key});

  @override
  final icon = const Icon(Icons.link_rounded);
  @override
  final title = dlT('اتصال', 'Connect');
  @override
  final List<Widget> appBarActions = const [];

  @override
  State<DLMobileConnectPage> createState() => _DLMobileConnectPageState();
}

class _DLMobileConnectPageState extends State<DLMobileConnectPage>
    with _DLPeersLoader {
  final _id = TextEditingController();

  @override
  void initState() {
    super.initState();
    dlStartPeers();
    dlAndroidUpdateCheck(context);
    dlWolStart();
    dlNetStart();
  }

  @override
  void dispose() {
    dlStopPeers();
    _id.dispose();
    super.dispose();
  }

  void _go({bool file = false}) {
    final id = _id.text.replaceAll(' ', '').trim();
    if (id.isEmpty) return;
    connect(context, id, isFileTransfer: file);
  }

  @override
  Widget build(BuildContext context) {
    final recent = gFFI.recentPeersModel.peers.take(6).toList();
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Image.asset('assets/icon.png',
                height: 30, errorBuilder: (_, __, ___) => const SizedBox()),
            const SizedBox(width: 10),
            Text('DeskLink',
                style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: DLC.text(context))),
            const Spacer(),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                await dlShowServerSheet(context);
                if (mounted) setState(() {});
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: DLC.tile(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: DLC.stroke(context)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  dlNetDot(size: 8),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Obx(() => Text(
                        dlNetStatus.value == 1 && dlNetPing.value > 0
                            ? '${_dlServerLabel()} · ${dlNum('${dlNetPing.value}')}ms'
                            : '${_dlServerLabel()} · ${dlNetText()}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5, color: DLC.sub(context))))),
                  ),
                  Icon(Icons.expand_more_rounded,
                      size: 15, color: DLC.mute(context)),
                ]),
              ),
            ),
            if (dlOpenChat != null)
              IconButton(
                tooltip: translate('Chat'),
                onPressed: dlOpenChat,
                icon: Icon(Icons.chat_bubble_outline_rounded,
                    color: DLC.sub(context)),
              ),
          ]),
        ),
        DLGlass(
          strong: true,
          radius: 22,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(dlT('اتصال به دستگاه', 'Connect to a device'),
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: DLC.sub(context))),
            const SizedBox(height: 10),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _id,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                inputFormatters: [IDTextInputFormatter()],
                onSubmitted: (_) => _go(),
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: DLC.text(context)),
                decoration: InputDecoration(
                  hintText: dlT('ID دستگاه مقابل', 'Partner ID'),
                  hintStyle: TextStyle(
                      fontSize: 15,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w400,
                      color: DLC.mute(context)),
                  filled: true,
                  fillColor: DLC.input(context),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide(color: DLC.stroke(context))),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide(color: DLC.stroke(context))),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide:
                          const BorderSide(color: DLC.accent, width: 1.5)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _go,
                  icon: const Icon(Icons.link_rounded, size: 19),
                  label: Text(dlT('اتصال', 'Connect'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: DLC.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                borderRadius: BorderRadius.circular(15),
                onTap: () => _go(file: true),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: DLC.tile(context),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: DLC.stroke(context)),
                  ),
                  child: Icon(Icons.folder_outlined, color: DLC.sub(context)),
                ),
              ),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 20, 2, 12),
          child: Text(dlT('دستگاه‌های اخیر', 'Recent devices'),
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: DLC.text(context))),
        ),
        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
                child: Text(dlT('هنوز به دستگاهی وصل نشده‌اید.', 'No devices yet.'),
                    style: TextStyle(color: DLC.mute(context)))),
          )
        else
          _dlGrid(context, recent, () => setState(() {})),
      ],
    );
  }
}

// ---------------------------------------------------------------- devices page

class DLMobileDevicesPage extends StatefulWidget implements PageShape {
  DLMobileDevicesPage({super.key});

  @override
  final icon = const Icon(Icons.devices_rounded);
  @override
  final title = dlT('دستگاه‌ها', 'Devices');
  @override
  final List<Widget> appBarActions = const [];

  @override
  State<DLMobileDevicesPage> createState() => _DLMobileDevicesPageState();
}

class _DLMobileDevicesPageState extends State<DLMobileDevicesPage>
    with _DLPeersLoader {
  String _chip = '';
  String _q = '';

  @override
  void initState() {
    super.initState();
    dlStartPeers();
  }

  @override
  void dispose() {
    dlStopPeers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    List<Peer> peers = _chip == 'book'
        ? gFFI.abModel.currentAbPeers.toList()
        : gFFI.recentPeersModel.peers.toList();
    peers = peers.where((p) {
      switch (_chip) {
        case 'online':
          if (!p.online) return false;
          break;
        case 'fav':
          if (!dlFavIds.contains(p.id)) return false;
          break;
      }
      if (_q.isEmpty) return true;
      final q = _q.toLowerCase();
      return p.id.contains(q.replaceAll(' ', '')) ||
          p.alias.toLowerCase().contains(q) ||
          p.hostname.toLowerCase().contains(q);
    }).toList();
    final chips = [
      MapEntry('', dlT('همه', 'All')),
      MapEntry('online', dlT('آنلاین', 'Online')),
      MapEntry('fav', dlT('علاقه‌مندی', 'Favorites')),
      if (gFFI.userModel.isLogin) MapEntry('book', dlT('دفترچه', 'Address book')),
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(dlT('دستگاه‌ها', 'Devices'),
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: DLC.text(context))),
        ),
        TextField(
          onChanged: (v) => setState(() => _q = v.trim()),
          style: TextStyle(fontSize: 14, color: DLC.text(context)),
          decoration: InputDecoration(
            isDense: true,
            hintText: dlT('جستجوی نام یا ID', 'Search name or ID'),
            hintStyle: TextStyle(fontSize: 13.5, color: DLC.mute(context)),
            prefixIcon:
                Icon(Icons.search_rounded, size: 19, color: DLC.mute(context)),
            filled: true,
            fillColor: DLC.tile(context),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: DLC.stroke(context))),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: DLC.stroke(context))),
          ),
        ),
        const SizedBox(height: 12),
        DLChips(
            items: chips,
            selected: _chip,
            onTap: (v) => setState(() => _chip = v)),
        const SizedBox(height: 14),
        if (peers.isEmpty)
          Padding(
            padding: const EdgeInsets.all(30),
            child: Center(
                child: Text(dlT('دستگاهی پیدا نشد.', 'No devices found.'),
                    style: TextStyle(color: DLC.mute(context)))),
          )
        else
          _dlGrid(context, peers, () => setState(() {})),
      ],
    );
  }
}

// ---------------------------------------------------------------- share screen

Widget dlServerInfoCard(BuildContext context, ServerModel m,
    {required VoidCallback onToggle}) {
  final on = m.mediaOk;
  final showOneTime = m.approveMode != 'click' &&
      m.verificationMethod != kUsePermanentPassword;
  final id = m.serverId.value.text.trim();
  final groups = <String>[];
  final raw = id.replaceAll(' ', '');
  for (var i = 0; i < raw.length; i += 3) {
    groups.add(raw.substring(i, i + 3 > raw.length ? raw.length : i + 3));
  }
  Widget tile(String t, {double size = 22, double spacing = 1}) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: DLC.tile(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: DLC.stroke(context)),
          ),
          child: Text(t,
              style: TextStyle(
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  letterSpacing: spacing,
                  color: DLC.text(context))),
        ),
      );
  Widget square(IconData icon, VoidCallback onTap) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: DLC.tile(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: DLC.stroke(context)),
            ),
            child: Icon(icon, size: 19, color: DLC.sub(context)),
          ),
        ),
      );
  final status = m.connectStatus == -1
      ? dlT('آماده نیست', 'Not ready')
      : m.connectStatus == 0
          ? dlT('در حال اتصال به سرور…', 'Connecting to server…')
          : dlT('وصل به سرور', 'Connected to server');
  return Padding(
    padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
    child: DLGlass(
      strong: true,
      radius: 22,
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        GestureDetector(
          onTap: onToggle,
          child: Container(
            width: 120,
            height: 120,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                on ? const Color(0x5514A89B) : const Color(0x338A9496),
                Colors.transparent
              ]),
            ),
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? DLC.accent : const Color(0xFF8A9496),
                boxShadow: [
                  BoxShadow(
                      color: on ? const Color(0x3314A89B) : Colors.transparent,
                      spreadRadius: 10),
                  BoxShadow(
                      color: on ? const Color(0x6614A89B) : const Color(0x33000000),
                      blurRadius: 30,
                      offset: const Offset(0, 10)),
                ],
              ),
              child: const Icon(Icons.power_settings_new_rounded,
                  size: 38, color: Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
            on
                ? dlT('آماده‌ی دریافت اتصال', 'Ready for connections')
                : dlT('اشتراک صفحه خاموش است', 'Screen sharing is off'),
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: DLC.text(context))),
        const SizedBox(height: 4),
        Text(
            on
                ? dlT('این اطلاعات را به کسی که می‌خواهد کمکتان کند بدهید',
                    'Give these to the person who will help you')
                : dlT('برای شروع، دکمه را بزنید', 'Tap the button to start'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: DLC.mute(context))),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(dlT('ID شما', 'Your ID'),
              style: TextStyle(fontSize: 12, color: DLC.mute(context))),
        ),
        const SizedBox(height: 6),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(children: [
            for (var i = 0; i < groups.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              tile(groups[i]),
            ],
            if (groups.isEmpty) tile('-'),
            square(Icons.copy_rounded, () => dlCopy(id)),
          ]),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(translate('One-time Password'),
              style: TextStyle(fontSize: 12, color: DLC.mute(context))),
        ),
        const SizedBox(height: 6),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(children: [
            tile(showOneTime ? m.serverPasswd.value.text : '-',
                size: 21, spacing: 3),
            if (showOneTime) ...[
              square(Icons.refresh_rounded,
                  () => bind.mainUpdateTemporaryPassword()),
              square(Icons.copy_rounded,
                  () => dlCopy(m.serverPasswd.value.text.trim())),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: m.connectStatus == 1
                  ? DLC.online
                  : m.connectStatus == 0
                      ? const Color(0xFFE8B44C)
                      : Colors.redAccent,
            ),
          ),
          const SizedBox(width: 8),
          Text(status,
              style: TextStyle(fontSize: 12.5, color: DLC.sub(context))),
        ]),
      ]),
    ),
  );
}

Widget dlPaddingCard(BuildContext context, String? title, Widget child) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
    child: DLGlass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(title,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: DLC.text(context))),
          ),
        child,
      ]),
    ),
  );
}

Widget dlSwitchRow(BuildContext context, String name, bool value,
    VoidCallback onPressed, bool enabled) {
  return InkWell(
    onTap: enabled ? onPressed : null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(
          child: Text(name,
              style: TextStyle(
                  fontSize: 14,
                  color: enabled ? DLC.text(context) : DLC.mute(context))),
        ),
        const SizedBox(width: 10),
        DLToggle(value: value, onChanged: enabled ? (_) => onPressed() : null),
      ]),
    ),
  );
}

// ---------------------------------------------------------------- settings

SettingsThemeData dlSettingsTheme(bool dark) {
  return SettingsThemeData(
    settingsListBackground:
        dark ? const Color(0xFF0A0F10) : const Color(0xFFE8F0EE),
    settingsSectionBackground:
        dark ? const Color(0xFF131B1C) : const Color(0xFFF7FBFA),
    titleTextColor: dark ? const Color(0xFF5FE0D2) : const Color(0xFF0A6F66),
    leadingIconsColor: dark ? const Color(0xFF5FE0D2) : const Color(0xFF0A6F66),
    settingsTileTextColor:
        dark ? const Color(0xFFEAF1F0) : const Color(0xFF11201F),
    tileDescriptionTextColor:
        dark ? const Color(0xFF8B9A9B) : const Color(0xFF56676A),
    dividerColor: dark ? const Color(0x1AFFFFFF) : const Color(0x140A3C3C),
    tileHighlightColor: const Color(0x2214A89B),
  );
}

// ---------------------------------------------------------------- servers

/// Set by the home page so the Connect page can open the chat tab.
VoidCallback? dlOpenChat;

const _dlBrandHost = 'panel.desklink.ir';
const _dlSelfhostCmd =
    'curl -fsSL https://panel.desklink.ir/update/selfhost/install.sh | sudo bash';

class _DLSrv {
  final String name, host, key;
  const _DLSrv(this.name, this.host, this.key);
}

List<_DLSrv> _dlServers() {
  try {
    final raw = bind.mainGetLocalOption(key: 'desklink-servers');
    if (raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map((e) => _DLSrv('${e['name'] ?? ''}', '${e['host'] ?? ''}',
            '${e['key'] ?? ''}'))
        .where((e) => e.host.isNotEmpty)
        .toList();
  } catch (_) {
    return [];
  }
}

Future<void> _dlSaveServers(List<_DLSrv> l) => bind.mainSetLocalOption(
    key: 'desklink-servers',
    value: jsonEncode(
        l.map((e) => {'name': e.name, 'host': e.host, 'key': e.key}).toList()));

String _dlActiveHost() {
  final h = bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
  return h == _dlBrandHost || (dlNetGatewayHost.isNotEmpty && h == dlNetGatewayHost)
      ? ''
      : h;
}

String _dlServerLabel() {
  final h = _dlActiveHost();
  if (h.isEmpty) return dlT('سرور DeskLink', 'DeskLink server');
  final m = _dlServers().where((e) => e.host == h);
  return m.isNotEmpty && m.first.name.isNotEmpty ? m.first.name : h;
}

Future<void> dlShowServerSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: DLC.bg(context),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const _DLServerSheet(),
  );
}

class _DLServerSheet extends StatefulWidget {
  const _DLServerSheet();
  @override
  State<_DLServerSheet> createState() => _DLServerSheetState();
}

class _DLServerSheetState extends State<_DLServerSheet> {
  late List<_DLSrv> _list = _dlServers();
  late String _active = _dlActiveHost();
  final _name = TextEditingController();
  final _host = TextEditingController();
  final _key = TextEditingController();
  bool _adding = false, _guide = false, _busy = false;
  String _err = '';

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _use(_DLSrv? s) async {
    setState(() => _busy = true);
    await dlNetLeaveGateway();
    await setServerConfig(
        null,
        null,
        s == null
            ? ServerConfig()
            : ServerConfig(idServer: s.host, relayServer: s.host, key: s.key));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _active = s?.host ?? '';
    });
  }

  Future<void> _add() async {
    final host = _host.text.trim().replaceAll(RegExp(r'^https?://'), '');
    final key = _key.text.trim();
    if (host.isEmpty || key.isEmpty) {
      setState(() => _err =
          dlT('IP سرور و Key را وارد کنید.', 'Enter the server IP and Key.'));
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    final bad =
        await bind.mainTestIfValidServer(server: host, testWithProxy: true);
    if (!mounted) return;
    if (bad.isNotEmpty) {
      setState(() {
        _busy = false;
        _err = translate(bad);
      });
      return;
    }
    final s = _DLSrv(
        _name.text.trim().isEmpty ? host : _name.text.trim(), host, key);
    _list = [..._list.where((e) => e.host != host), s];
    await _dlSaveServers(_list);
    _name.clear();
    _host.clear();
    _key.clear();
    _adding = false;
    await _use(s);
  }

  Future<void> _remove(_DLSrv s) async {
    if (_active == s.host) await _use(null);
    _list = _list.where((e) => e.host != s.host).toList();
    await _dlSaveServers(_list);
    if (mounted) setState(() {});
  }

  Widget _opt(String title, String sub, bool on, VoidCallback onTap,
      {VoidCallback? onDelete}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: on ? DLC.soft(context) : DLC.tile(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: on ? DLC.accent : DLC.stroke(context),
                width: on ? 1.5 : 1),
          ),
          child: Row(children: [
            Icon(on ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20, color: on ? DLC.acc(context) : DLC.mute(context)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: DLC.text(context))),
                  Text(sub,
                      style:
                          TextStyle(fontSize: 11.5, color: DLC.mute(context))),
                ],
              ),
            ),
            if (onDelete != null)
              IconButton(
                onPressed: _busy ? null : onDelete,
                icon: Icon(Icons.close_rounded,
                    size: 18, color: DLC.mute(context)),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          style: TextStyle(fontSize: 14, color: DLC.text(context)),
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            isDense: true,
            filled: true,
            fillColor: DLC.input(context),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: DLC.stroke(context))),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: DLC.stroke(context))),
          ),
        ),
      );

  Widget _step(String n, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: DLC.soft(context), shape: BoxShape.circle),
            child: Text(n,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: DLC.acc(context))),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Text(t,
                  style: TextStyle(
                      fontSize: 13, height: 1.5, color: DLC.sub(context)))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: dlDir,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              children: [
                Center(
                  child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: DLC.mute(context).withOpacity(0.5),
                          borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: Text(dlT('انتخاب سرور', 'Choose server'),
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: DLC.text(context))),
                  ),
                  if (_busy)
                    const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                ]),
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 12),
                  child: Text(
                      dlT('دو دستگاه فقط وقتی به هم وصل می‌شوند که هر دو همین سرور (همین IP و Key) را انتخاب کرده باشند.',
                          'Two devices connect only when both use the same server (same IP and Key).'),
                      style:
                          TextStyle(fontSize: 12, color: DLC.mute(context))),
                ),
                _opt(dlT('سرور DeskLink', 'DeskLink server'),
                    dlT('پیش‌فرض، بدون نیاز به تنظیم', 'Default, nothing to set up'),
                    _active.isEmpty, () => _use(null)),
                for (final s in _list)
                  _opt(s.name, s.host, _active == s.host, () => _use(s),
                      onDelete: () => _remove(s)),
                if (!_adding)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _adding = true),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                          dlT('افزودن سرور شخصی', 'Add your own server')),
                    ),
                  )
                else ...[
                  const SizedBox(height: 6),
                  _field(_name, dlT('نام (دلخواه)', 'Name (optional)'),
                      hint: dlT('مثلاً سرور شرکت', 'e.g. Office server')),
                  _field(_host, dlT('IP یا دامنه‌ی سرور', 'Server IP or domain'),
                      hint: '203.0.113.10'),
                  _field(_key, 'Key',
                      hint: dlT('همان Key که بعد از نصب سرور نمایش داده شد',
                          'The Key shown after server setup')),
                  if (_err.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(_err,
                          style: const TextStyle(
                              fontSize: 12.5, color: Colors.redAccent)),
                    ),
                  ElevatedButton(
                    onPressed: _busy ? null : _add,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: DLC.accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13)),
                    ),
                    child: Text(dlT('ذخیره و استفاده', 'Save and use')),
                  ),
                ],
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () => setState(() => _guide = !_guide),
                  icon: const Icon(Icons.menu_book_rounded, size: 18),
                  label: Text(dlT('راهنمای ساخت سرور شخصی',
                      'How to set up your own server')),
                ),
                if (_guide)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: DLC.tile(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: DLC.stroke(context)),
                    ),
                    child: Column(children: [
                      _step('1', dlT('یک سرور لینوکس (Ubuntu یا Debian) با IP ثابت تهیه کنید.',
                          'Get a Linux server (Ubuntu or Debian) with a fixed IP.')),
                      _step('2', dlT('با SSH وارد سرور شوید و این دستور را بزنید:',
                          'Log in over SSH and run:')),
                      InkWell(
                        onTap: () => dlCopy(_dlSelfhostCmd),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: const Color(0xFF0B1415),
                              borderRadius: BorderRadius.circular(10)),
                          child: Row(children: [
                            const Expanded(
                              child: Text(_dlSelfhostCmd,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      color: Color(0xFF9FF2E8))),
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.copy_rounded,
                                size: 16, color: Color(0xFF9FF2E8)),
                          ]),
                        ),
                      ),
                      _step('3', dlT('آخر کار، IP و Key سرور نمایش داده می‌شود.',
                          'At the end it shows the server IP and Key.')),
                      _step('4', dlT('روی همین گوشی «افزودن سرور شخصی» را بزنید و IP و Key را وارد کنید.',
                          'Tap "Add your own server" here and enter the IP and Key.')),
                      _step('5', dlT('روی هر دستگاه دیگری که می‌خواهید به آن وصل شوید یا از آن به شما وصل شوند، همین کار را بکنید: DeskLink را باز کنید، «افزودن سرور شخصی» را بزنید و همین IP و Key را وارد کنید.',
                          'Do the same on every other device that should connect: open DeskLink, tap "Add your own server" and enter the same IP and Key.')),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


// ---------------------------------------------------------------- Android in-app update
// Same feed as Windows: https://panel.desklink.ir/update/latest.json, field "android".
// Android itself refuses an APK not signed with our key, so a bad file can't install.

const int _dlBuild = 0;
const String _dlUpdBase = 'https://panel.desklink.ir/update';
bool _dlUpdChecked = false;

String? _dlAbi() {
  final v = Platform.version;
  if (v.contains('android_arm64')) return 'aarch64';
  if (v.contains('android_arm')) return 'armv7';
  if (v.contains('android_x64')) return 'x86_64';
  return null;
}

void dlAndroidUpdateCheck(BuildContext context) {
  if (!isAndroid || _dlUpdChecked) return;
  _dlUpdChecked = true;
  Future.delayed(const Duration(seconds: 4), () async {
    try {
      final abi = _dlAbi();
      if (abi == null) return;
      final r = await http
          .get(Uri.parse('$_dlUpdBase/latest.json'))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return;
      final m = jsonDecode(r.body) as Map<String, dynamic>;
      final build = (m['build'] as num?)?.toInt() ?? 0;
      final a = (m['android'] as Map?)?[abi] as Map?;
      if (build <= _dlBuild || a == null) return;
      final file = '${a['file'] ?? ''}';
      if (!RegExp(r'^[A-Za-z0-9._-]+\.apk$').hasMatch(file)) return;
      if (!context.mounted) return;
      showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => _DLUpdateDialog(
              version: '${m['version'] ?? ''}',
              url: '$_dlUpdBase/$file',
              size: (a['size'] as num?)?.toInt() ?? 0));
    } catch (e) {
      debugPrint('DeskLink update: $e');
    }
  });
}

class _DLUpdateDialog extends StatefulWidget {
  final String version;
  final String url;
  final int size;
  const _DLUpdateDialog(
      {required this.version, required this.url, required this.size});
  @override
  State<_DLUpdateDialog> createState() => _DLUpdateDialogState();
}

class _DLUpdateDialogState extends State<_DLUpdateDialog> {
  bool _busy = false;
  double? _progress;
  String? _path;
  String? _note;

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _note = null;
      _progress = 0;
    });
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', Uri.parse(widget.url)));
      if (res.statusCode != 200) throw 'HTTP ${res.statusCode}';
      final total = res.contentLength ?? widget.size;
      final dir = Directory('${(await getTemporaryDirectory()).path}/dl_update');
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final f = File('${dir.path}/update.apk');
      final out = f.openWrite();
      var got = 0;
      await for (final chunk in res.stream) {
        out.add(chunk);
        got += chunk.length;
        if (mounted && total > 0) setState(() => _progress = got / total);
      }
      await out.close();
      if (widget.size > 0 && got != widget.size) throw 'size';
      _path = f.path;
      await _install();
    } catch (e) {
      debugPrint('DeskLink update download: $e');
      if (mounted) {
        setState(() => _note = dlT('دانلود ناموفق بود. اینترنت را بررسی کنید و دوباره امتحان کنید.',
            'Download failed. Check the connection and try again.'));
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _install() async {
    final ok = await platformFFI.invokeMethodWithResult<bool>(
        'dl_install_apk', _path);
    if (!mounted) return;
    if (ok != true) {
      setState(() => _note = dlT(
          'در صفحه‌ای که باز شد، «اجازه از این منبع» را برای DeskLink روشن کنید، برگردید و «نصب» را بزنید.',
          'Allow installs from DeskLink on the screen that opened, come back and tap Install.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mb = widget.size > 0 ? ' (${(widget.size / 1048576).round()} MB)' : '';
    return Directionality(
      textDirection: dlDir,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(children: [
          const Icon(Icons.system_update_rounded, color: DLC.accent),
          const SizedBox(width: 10),
          Expanded(child: Text(dlT('نسخه‌ی جدید DeskLink', 'New DeskLink version'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(dlT('نسخه‌ی ${widget.version}$mb آماده است. تنظیمات و دستگاه‌های شما حفظ می‌شوند.',
              'Version ${widget.version}$mb is ready. Your settings and devices are kept.'),
              style: const TextStyle(height: 1.6)),
          if (_busy) ...[
            const SizedBox(height: 16),
            ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: _progress, minHeight: 6, color: DLC.accent)),
            const SizedBox(height: 6),
            Text(_progress == null ? '' : '${(_progress! * 100).round()}%',
                style: const TextStyle(fontSize: 12)),
          ],
          if (_note != null) ...[
            const SizedBox(height: 12),
            Text(_note!, style: const TextStyle(fontSize: 13, height: 1.6, color: Colors.orange)),
          ],
        ]),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: Text(dlT('بعداً', 'Later'))),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: DLC.accent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _busy ? null : (_path != null ? _install : _download),
              child: Text(_path != null ? dlT('نصب', 'Install') : dlT('دانلود و نصب', 'Download & install'))),
        ],
      ),
    );
  }
}


// ---------------------------------------------------------------- start-sharing warning
// Replaces upstream's pink scam warning: same purpose, calm DeskLink look, short wait.

void dlScamWarning(BuildContext context, VoidCallback start) {
  showDialog(context: context, builder: (_) => _DLShareWarning(start: start));
}

class _DLShareWarning extends StatefulWidget {
  final VoidCallback start;
  const _DLShareWarning({required this.start});
  @override
  State<_DLShareWarning> createState() => _DLShareWarningState();
}

class _DLShareWarningState extends State<_DLShareWarning> {
  int _wait = 3;
  bool _dontShow = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locked = _wait > 0;
    Widget point(IconData i, String t) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 18, color: DLC.mute(context)),
            const SizedBox(width: 10),
            Expanded(
                child: Text(t,
                    style: TextStyle(
                        fontSize: 13.5, height: 1.6, color: DLC.text(context)))),
          ]),
        );
    return Directionality(
      textDirection: dlDir,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Material(
        color: DLC.bg(context),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: DLC.stroke(context))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: const Color(0x2EE8B44C),
                  borderRadius: BorderRadius.circular(18)),
              child: const Icon(Icons.shield_outlined,
                  size: 28, color: Color(0xFFD99A1E)),
            ),
            const SizedBox(height: 14),
            Text(dlT('قبل از اشتراک صفحه', 'Before you share your screen'),
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: DLC.text(context))),
            const SizedBox(height: 16),
            point(Icons.visibility_outlined,
                dlT('هر کس شناسه و رمز شما را داشته باشد، صفحه‌ی گوشی را می‌بیند و می‌تواند کنترلش کند.',
                    'Anyone with your ID and password can see and control this phone.')),
            point(Icons.phone_disabled_outlined,
                dlT('اگر کسی که نمی‌شناسید پشت تلفن از شما خواسته این کار را بکنید، ادامه ندهید؛ احتمالاً کلاهبردار است.',
                    'If a stranger on the phone asked you to do this, stop: it is likely a scam.')),
            const SizedBox(height: 2),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _dontShow = !_dontShow),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                        value: _dontShow,
                        activeColor: DLC.accent,
                        onChanged: (v) => setState(() => _dontShow = v == true)),
                  ),
                  const SizedBox(width: 10),
                  Text(dlT('دیگر نشان نده', "Don't show again"),
                      style: TextStyle(fontSize: 13, color: DLC.sub(context))),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      side: BorderSide(color: DLC.stroke(context)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14))),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(dlT('انصراف', 'Cancel'),
                      style: TextStyle(color: DLC.text(context))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      backgroundColor: DLC.accent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14))),
                  onPressed: locked
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          if (_dontShow) {
                            bind.mainSetLocalOption(
                                key: 'show-scam-warning', value: 'N');
                          }
                          widget.start();
                        },
                  child: Text(
                      locked
                          ? dlT('شروع اشتراک (${dlNum('$_wait')})',
                              'Start sharing ($_wait)')
                          : dlT('شروع اشتراک', 'Start sharing'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ]),
        ),
      ),
        ),
      ),
    );
  }
}
