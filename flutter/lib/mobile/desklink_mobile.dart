// DESKLINK-BRAND: Android screens in the DeskLink style: glass bottom bar, Connect page,
// Devices page, share-screen card, glass cards / switches and settings colors.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/desklink_ui.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:settings_ui/settings_ui.dart';

import 'pages/home_page.dart';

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
          SafeArea(bottom: false, child: page),
          if (hiddenNav != null) Offstage(child: hiddenNav),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: DLGlass(
              strong: true,
              radius: 24,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                for (var i = 0; i < pages.length; i++)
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
        Text(p.title,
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
  return GridView.builder(
    padding: const EdgeInsets.only(bottom: 110),
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.98),
    itemCount: peers.length,
    itemBuilder: (_, i) {
      final p = peers[i];
      return GestureDetector(
        onTap: () => connect(context, p.id),
        onLongPress: () => _dlPeerMenu(context, p, refresh),
        child: DLPeerCard(
          peer: p,
          onConnect: () => connect(context, p.id),
          onMore: (_) => _dlPeerMenu(context, p, refresh),
        ),
      );
    },
  );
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
    final host = bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: DLC.tile(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: DLC.stroke(context)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.dns_rounded, size: 13, color: DLC.sub(context)),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Text(
                      host.isEmpty || host == 'desk.task-manager.ir'
                          ? dlT('سرور DeskLink', 'DeskLink server')
                          : host,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 11.5, color: DLC.sub(context))),
                ),
              ]),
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
        Switch(
          value: value,
          onChanged: enabled ? (_) => onPressed() : null,
          activeColor: Colors.white,
          activeTrackColor: DLC.accent,
          inactiveThumbColor: Colors.white,
          inactiveTrackColor: const Color(0x738090A0),
          trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        ),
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
