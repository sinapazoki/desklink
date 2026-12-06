part of 'desktop_home_page.dart';

// DeskLink home: glass shell with a side rail, the "link bridge" (this device <-> target)
// and device cards. Copied into flutter/lib/desktop/pages/ by branding/tools/apply_brand.py.

final RxInt _dlPage = 0.obs;
final TextEditingController _dlPeer = TextEditingController();

class _DL {
  static const accent = Color(0xFF14A89B);
  static bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color bg(BuildContext c) =>
      dark(c) ? const Color(0xFF0A0F10) : const Color(0xFFE8F0EE);
  static Color glass(BuildContext c) =>
      dark(c) ? const Color(0x0EFFFFFF) : const Color(0x8CFFFFFF);
  static Color glass2(BuildContext c) =>
      dark(c) ? const Color(0x14FFFFFF) : const Color(0xB8FFFFFF);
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
  static const walls = [
    Color(0xFF1F6F6A),
    Color(0xFF2C5D8F),
    Color(0xFF5A4A8A),
    Color(0xFF8F5A2C),
    Color(0xFF3B6B4A),
    Color(0xFF7A3D5C),
  ];

  static bool get fa {
    final l = bind.mainGetLocalOption(key: 'lang');
    if (l == 'fa') return true;
    if (l.isNotEmpty && l != 'default') return false;
    return Platform.localeName.toLowerCase().startsWith('fa');
  }

  static String t(String fa, String en) => _DL.fa ? fa : en;
}

class _DLGlass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool strong;
  final Color? border;
  const _DLGlass(
      {required this.child,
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
            color: strong ? _DL.glass2(context) : _DL.glass(context),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
                color: border ?? _DL.stroke(context),
                width: border == null ? 1 : 1.5),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _DLBlob extends StatelessWidget {
  final double size;
  final Color color;
  const _DLBlob(this.size, this.color);
  @override
  Widget build(BuildContext context) => ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 90, sigmaY: 90),
        child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      );
}

extension _DeskLinkHome on _DesktopHomePageState {
  Widget buildDeskLinkHome(BuildContext context) {
    final dark = _DL.dark(context);
    return Directionality(
      textDirection: _DL.fa ? TextDirection.rtl : TextDirection.ltr,
      child: Container(
        color: _DL.bg(context),
        child: Stack(
          children: [
            Positioned(
                top: -180,
                left: -120,
                child: _DLBlob(
                    520,
                    dark
                        ? const Color(0x6114A89B)
                        : const Color(0x4D14A89B))),
            Positioned(
                bottom: -200,
                right: 180,
                child: _DLBlob(
                    460,
                    dark
                        ? const Color(0x3D0078BE)
                        : const Color(0x3350A0FF))),
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _dlRail(context),
                Expanded(
                  child: Obx(() {
                    switch (_dlPage.value) {
                      case 1:
                        return const _DLDevicesPage();
                      case 2:
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(22, 0, 26, 8),
                          child: Obx(() => gFFI.userModel.isLogin
                              ? const AddressBook(
                                  menuPadding: EdgeInsets.all(8))
                              : _dlLoginCard(context)),
                        );
                      case 3:
                        return const _DLHistoryPage();
                      default:
                        return _dlHome(context);
                    }
                  }),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dlRail(BuildContext context) {
    Widget item(int page, IconData icon, String label, {int? tab}) {
      return Obx(() {
        final active = _dlPage.value == page;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              if (tab != null) gFFI.peerTabModel.setCurrentTab(tab);
              _dlPage.value = page;
            },
            child: Tooltip(
              message: label,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: active ? _DL.soft(context) : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: active
                          ? _DL.accent.withOpacity(0.33)
                          : Colors.transparent),
                ),
                child: Icon(icon,
                    size: 21,
                    color: active ? _DL.acc(context) : _DL.mute(context)),
              ),
            ),
          ),
        );
      });
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          width: 78,
          decoration: BoxDecoration(
            color: _DL.glass(context),
            border: BorderDirectional(
                end: BorderSide(color: _DL.stroke(context))),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(children: [
            Image.asset('assets/icon.png',
                width: 42,
                height: 42,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.link, color: _DL.accent)),
            const SizedBox(height: 16),
            item(0, Icons.home_outlined, _DL.t('خانه', 'Home')),
            item(1, Icons.desktop_windows_outlined,
                _DL.t('دستگاه‌ها', 'Devices'), tab: 0),
            item(2, Icons.contacts_outlined, _DL.t('دفترچه', 'Book'), tab: 3),
            item(3, Icons.history, _DL.t('تاریخچه', 'History'), tab: 0),
            const Spacer(),
            if (!bind.isDisableSettings())
              IconButton(
                tooltip: translate('Settings'),
                onPressed: () => DesktopTabPage.onAddSetting(),
                icon: Icon(Icons.settings_outlined, color: _DL.mute(context)),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _dlHome(BuildContext context) {
    final outgoingOnly = bind.isOutgoingOnly();
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
      children: [
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Image.asset(
                    _DL.dark(context)
                        ? 'assets/logo_dark.png'
                        : 'assets/logo_light.png',
                    height: 34,
                    errorBuilder: (_, __, ___) => Text('DeskLink',
                        style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: _DL.text(context)))),
                const SizedBox(height: 4),
                Text(
                    _DL.t('به کدام دستگاه می‌خواهی وصل شوی؟',
                        'Which device do you want to reach?'),
                    style:
                        TextStyle(fontSize: 12.5, color: _DL.mute(context))),
              ],
            ),
          ),
          if (!outgoingOnly) buildPresetPasswordWarning(),
          const SizedBox(width: 10),
          const _DLServerChip(),
        ]),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (!outgoingOnly) Expanded(flex: 100, child: _dlMyDevice(context)),
            if (!outgoingOnly) _dlBridge(context),
            Expanded(flex: 115, child: _dlTarget(context)),
          ],
        ),
        const _DLUpdateBanner(),
        Obx(() => buildHelpCards(stateGlobal.updateUrl.value)),
        const SizedBox(height: 18),
        Row(children: [
          Text(_DL.t('دستگاه‌های اخیر', 'Recent devices'),
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _DL.text(context))),
          const Spacer(),
          TextButton(
            onPressed: () => _dlPage.value = 1,
            child: Text(_DL.t('همه‌ی دستگاه‌ها', 'All devices'),
                style: TextStyle(color: _DL.acc(context), fontSize: 12.5)),
          ),
        ]),
        const SizedBox(height: 8),
        const _DLRecentGrid(),
      ],
    );
  }

  Widget _dlMyDevice(BuildContext context) {
    final model = gFFI.serverModel;
    return _DLGlass(
      child: ChangeNotifierProvider.value(
        value: model,
        child: Consumer<ServerModel>(builder: (context, model, _) {
          final groups = model.serverId.text
              .split(' ')
              .where((s) => s.isNotEmpty)
              .toList();
          final showOneTime = model.approveMode != 'click' &&
              model.verificationMethod != kUsePermanentPassword;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_DL.t('این دستگاه', 'This device'),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: _DL.sub(context))),
              const SizedBox(height: 12),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in (groups.isEmpty ? ['...'] : groups))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _DL.tile(context),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: _DL.stroke(context)),
                        ),
                        child: Text(g,
                            style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1,
                                color: _DL.text(context))),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Text(
                    showOneTime
                        ? _DL.t('رمز یک‌بار مصرف', 'One-time password')
                        : _DL.t('رمز ثابت', 'Permanent password'),
                    style: TextStyle(fontSize: 12, color: _DL.mute(context))),
                const SizedBox(width: 8),
                if (showOneTime)
                  SelectableText(model.serverPasswd.text,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _DL.text(context))),
                const Spacer(),
                if (showOneTime)
                  IconButton(
                    tooltip: translate('Refresh Password'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => bind.mainUpdateTemporaryPassword(),
                    icon: Icon(Icons.refresh,
                        size: 18, color: _DL.mute(context)),
                  ),
                if (!bind.isDisableSettings())
                  IconButton(
                    tooltip: translate('Change Password'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        DesktopSettingPage.switch2page(SettingsTabKey.safety),
                    icon:
                        Icon(Icons.edit, size: 17, color: _DL.mute(context)),
                  ),
                IconButton(
                  tooltip: translate('Copy'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    final pw = showOneTime ? '\n${model.serverPasswd.text}' : '';
                    Clipboard.setData(
                        ClipboardData(text: '${model.serverId.text}$pw'));
                    showToast(translate('Copied'));
                  },
                  icon: Icon(Icons.copy_rounded,
                      size: 17, color: _DL.mute(context)),
                ),
              ]),
            ],
          );
        }),
      ),
    );
  }

  Widget _dlBridge(BuildContext context) {
    return SizedBox(
      width: 60,
      height: 60,
      child: Stack(alignment: Alignment.center, children: [
        Container(height: 2, color: _DL.stroke(context)),
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: _DL.glass2(context),
            shape: BoxShape.circle,
            border: Border.all(color: _DL.accent, width: 2),
          ),
          child: Icon(Icons.link, size: 20, color: _DL.acc(context)),
        ),
      ]),
    );
  }

  Widget _dlTarget(BuildContext context) {
    void go({bool file = false}) {
      final id = _dlPeer.text.replaceAll(' ', '').trim();
      if (id.isEmpty) return;
      connect(context, id, isFileTransfer: file);
    }

    return _DLGlass(
      strong: true,
      border: _DL.accent.withOpacity(0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_DL.t('دستگاه مقصد', 'Target device'),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _DL.sub(context))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _dlPeer,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                style: TextStyle(
                    fontSize: 22,
                    letterSpacing: 1.5,
                    color: _DL.text(context)),
                decoration: InputDecoration(
                  hintText: '000 000 000',
                  hintStyle: TextStyle(color: _DL.mute(context)),
                  filled: true,
                  fillColor: _DL.tile(context),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _DL.stroke(context))),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _DL.stroke(context))),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _DL.accent)),
                ),
                onSubmitted: (_) => go(),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _DL.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => go(),
                child: Text(translate('Connect'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: () => go(file: true),
              icon: Icon(Icons.folder_outlined,
                  size: 16, color: _DL.acc(context)),
              label: Text(translate('Transfer file'),
                  style: TextStyle(fontSize: 12, color: _DL.acc(context))),
            ),
          ),
        ],
      ),
    );
  }
}

class _DLRecentGrid extends StatefulWidget {
  const _DLRecentGrid();
  @override
  State<_DLRecentGrid> createState() => _DLRecentGridState();
}

class _DLRecentGridState extends State<_DLRecentGrid> {
  String _queried = '';

  @override
  void initState() {
    super.initState();
    gFFI.recentPeersModel.addListener(_onPeers);
    bind.mainLoadRecentPeers();
    dlWolStart();
    dlNetStart();
  }

  @override
  void dispose() {
    gFFI.recentPeersModel.removeListener(_onPeers);
    super.dispose();
  }

  void _onPeers() {
    final ids = gFFI.recentPeersModel.peers.take(8).map((p) => p.id).toList();
    final key = ids.join(',');
    if (key.isNotEmpty && key != _queried) {
      _queried = key;
      bind.queryOnlines(ids: ids);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final peers = gFFI.recentPeersModel.peers.take(8).toList();
    if (peers.isEmpty) {
      return _DLGlass(
        child: Text(
            _DL.t('هنوز به دستگاهی وصل نشده‌اید. شناسه‌ی مقصد را بالا وارد کنید.',
                'No recent devices yet. Enter a target ID above.'),
            style: TextStyle(color: _DL.mute(context), fontSize: 13)),
      );
    }
    return LayoutBuilder(builder: (context, c) {
      final cols = (c.maxWidth / 210).floor().clamp(2, 6);
      final w = (c.maxWidth - (cols - 1) * 14) / cols;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          for (final p in peers) SizedBox(width: w, child: _DLCard(peer: p)),
        ],
      );
    });
  }
}

class _DLCard extends StatelessWidget {
  final Peer peer;
  const _DLCard({required this.peer});

  @override
  Widget build(BuildContext context) {
    final name = peer.alias.isNotEmpty
        ? peer.alias
        : (peer.hostname.isNotEmpty ? peer.hostname : peer.id);
    final wall = _DL.walls[peer.id.hashCode.abs() % _DL.walls.length];
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => connect(context, peer.id),
      child: _DLGlass(
        radius: 16,
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Opacity(
              opacity: peer.online ? 1 : 0.7,
              child: Container(
                height: 100,
                decoration: BoxDecoration(
                    color: wall, borderRadius: BorderRadius.circular(11)),
                child: Center(
                    child: getPlatformImage(peer.platform, size: 40)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 9, 4, 2),
              child: Row(children: [
                Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _DL.text(context))),
                ),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: peer.online
                        ? const Color(0xFF22C58B)
                        : _DL.mute(context).withOpacity(0.6),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(children: [
                Expanded(
                    child: Text(peer.platform,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12, color: _DL.mute(context)))),
                Text(peer.id,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 12, color: _DL.mute(context))),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// In-app update from the DeskLink server (Windows, installed app only).
class _DLUpdateBanner extends StatefulWidget {
  const _DLUpdateBanner();
  @override
  State<_DLUpdateBanner> createState() => _DLUpdateBannerState();
}

class _DLUpdateBannerState extends State<_DLUpdateBanner> {
  String _version = '';
  String _notes = '';
  String _status = '';
  Timer? _check;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    if (isWindows && bind.mainIsInstalled()) {
      Future.delayed(const Duration(seconds: 5), _checkNow);
      _check = Timer.periodic(const Duration(hours: 6), (_) => _checkNow());
    }
  }

  @override
  void dispose() {
    _check?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _checkNow() async {
    if (!mounted || _poll != null) return;
    final r = await bind.mainGetCommon(key: 'desklink-update-check');
    if (!mounted) return;
    var v = '', n = '';
    if (r.isNotEmpty) {
      try {
        final m = jsonDecode(r) as Map<String, dynamic>;
        if (m['available'] == true) {
          v = '${m['version'] ?? ''}';
          n = '${m['notes'] ?? ''}';
        }
      } catch (e) {
        debugPrint('DeskLink update check: $e');
      }
    }
    setState(() {
      _version = v;
      _notes = n;
    });
  }

  Future<void> _install() async {
    setState(() => _status = 'downloading');
    await bind.mainSetCommon(key: 'desklink-update-install', value: '');
    if (!mounted) return;
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = bind.mainGetCommonSync(key: 'desklink-update-status');
      if (!mounted) return;
      if (s.startsWith('error:') || s.isEmpty) {
        _poll?.cancel();
        _poll = null;
      }
      setState(() => _status = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_version.isEmpty) return const SizedBox.shrink();
    final busy = _status == 'downloading' || _status == 'installing';
    final failed = _status.startsWith('error:');
    final String line;
    if (_status == 'downloading') {
      line = _DL.t('در حال دانلود نسخه‌ی جدید…', 'Downloading the new version…');
    } else if (_status == 'installing') {
      line = _DL.t('در حال نصب؛ برنامه چند لحظه بسته و دوباره باز می‌شود.',
          'Installing; the app will close and reopen in a moment.');
    } else if (failed) {
      line = _DL.t('به‌روزرسانی انجام نشد. دوباره امتحان کنید.',
          'Update failed. Please try again.');
    } else {
      line = _notes.isNotEmpty
          ? _notes
          : _DL.t('نسخه‌ی جدید آماده‌ی نصب است.', 'A new version is ready to install.');
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _DLGlass(
        strong: true,
        border: _DL.accent.withOpacity(0.55),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration:
                BoxDecoration(color: _DL.soft(context), shape: BoxShape.circle),
            child: Icon(Icons.system_update_alt_rounded,
                size: 20, color: _DL.acc(context)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    _DL.t('به‌روزرسانی $_version', 'Update $_version'),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _DL.text(context))),
                const SizedBox(height: 2),
                Text(line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5,
                        color: failed ? Colors.redAccent : _DL.sub(context))),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (busy)
            const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4))
          else
            ElevatedButton(
              onPressed: _install,
              style: ElevatedButton.styleFrom(
                backgroundColor: _DL.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(failed
                  ? _DL.t('تلاش دوباره', 'Retry')
                  : _DL.t('به‌روزرسانی', 'Update')),
            ),
        ]),
      ),
    );
  }
}

// ---- Server picker: DeskLink server or the user's own ID/relay server ----

const _dlBrandHost = 'panel.desklink.ir';
const _dlSelfhostCmd =
    'curl -fsSL https://panel.desklink.ir/update/selfhost/install.sh | sudo bash';
const _dlServersKey = 'desklink-servers';

class _DLServer {
  final String name, host, key;
  const _DLServer(this.name, this.host, this.key);
  Map<String, String> toJson() => {'name': name, 'host': host, 'key': key};
}

List<_DLServer> _dlLoadServers() {
  try {
    final raw = bind.mainGetLocalOption(key: _dlServersKey);
    if (raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map((e) => _DLServer('${e['name'] ?? ''}', '${e['host'] ?? ''}',
            '${e['key'] ?? ''}'))
        .where((e) => e.host.isNotEmpty)
        .toList();
  } catch (e) {
    debugPrint('DeskLink servers: $e');
    return [];
  }
}

Future<void> _dlSaveServers(List<_DLServer> list) => bind.mainSetLocalOption(
    key: _dlServersKey,
    value: jsonEncode(list.map((e) => e.toJson()).toList()));

/// Host currently used; '' means the built-in DeskLink server.
String _dlActiveHost() {
  final h = bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
  // The automatic second way in (gateway) is still the DeskLink server.
  return h == _dlBrandHost || (dlNetGatewayHost.isNotEmpty && h == dlNetGatewayHost)
      ? ''
      : h;
}

Future<void> _dlUse(_DLServer? s) async {
  await dlNetLeaveGateway();
  await setServerConfig(
      null,
      null,
      s == null
          ? ServerConfig()
          : ServerConfig(idServer: s.host, relayServer: s.host, key: s.key));
}

class _DLServerChip extends StatefulWidget {
  const _DLServerChip();
  @override
  State<_DLServerChip> createState() => _DLServerChipState();
}

class _DLServerChipState extends State<_DLServerChip> {
  @override
  Widget build(BuildContext context) {
    final host = _dlActiveHost();
    String label = _DL.t('سرور DeskLink', 'DeskLink server');
    if (host.isNotEmpty) {
      final m = _dlLoadServers().where((e) => e.host == host);
      label = m.isNotEmpty && m.first.name.isNotEmpty ? m.first.name : host;
    }
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () async {
        await showDialog(
            context: context, builder: (_) => const _DLServerDialog());
        if (mounted) setState(() {});
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: _DL.tile(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _DL.stroke(context)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          dlNetDot(size: 9),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: _DL.sub(context))),
          ),
          Obx(() => Text(
              ' · ${dlNetText()}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: dlNetColor()))),
          const SizedBox(width: 4),
          Icon(Icons.expand_more_rounded, size: 16, color: _DL.mute(context)),
        ]),
      ),
    );
  }
}

class _DLServerDialog extends StatefulWidget {
  const _DLServerDialog();
  @override
  State<_DLServerDialog> createState() => _DLServerDialogState();
}

class _DLServerDialogState extends State<_DLServerDialog> {
  late List<_DLServer> _list = _dlLoadServers();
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

  Future<void> _select(_DLServer? s) async {
    setState(() => _busy = true);
    await _dlUse(s);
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
      setState(() => _err = _DL.t('IP سرور و Key را وارد کنید.',
          'Enter the server IP and Key.'));
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    final bad = await bind.mainTestIfValidServer(
        server: host, testWithProxy: true);
    if (!mounted) return;
    if (bad.isNotEmpty) {
      setState(() {
        _busy = false;
        _err = translate(bad);
      });
      return;
    }
    final s = _DLServer(
        _name.text.trim().isEmpty ? host : _name.text.trim(), host, key);
    _list = [..._list.where((e) => e.host != host), s];
    await _dlSaveServers(_list);
    _name.clear();
    _host.clear();
    _key.clear();
    _adding = false;
    await _select(s);
  }

  Future<void> _remove(_DLServer s) async {
    if (_active == s.host) await _select(null);
    _list = _list.where((e) => e.host != s.host).toList();
    await _dlSaveServers(_list);
    if (mounted) setState(() {});
  }

  Widget _option(String title, String sub, bool on, VoidCallback onTap,
      {VoidCallback? onDelete}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: on ? _DL.soft(context) : _DL.tile(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: on ? _DL.accent : _DL.stroke(context),
                width: on ? 1.5 : 1),
          ),
          child: Row(children: [
            Icon(on ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20, color: on ? _DL.acc(context) : _DL.mute(context)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _DL.text(context))),
                  Text(sub,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 12, color: _DL.mute(context))),
                ],
              ),
            ),
            if (onDelete != null)
              IconButton(
                tooltip: _DL.t('حذف', 'Remove'),
                icon: Icon(Icons.delete_outline_rounded,
                    size: 19, color: _DL.mute(context)),
                onPressed: _busy ? null : onDelete,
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
          style: TextStyle(fontSize: 14, color: _DL.text(context)),
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            isDense: true,
            filled: true,
            fillColor: _DL.tile(context),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: _DL.stroke(context))),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: _DL.stroke(context))),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _DL.accent, width: 1.5)),
          ),
        ),
      );

  Widget _step(String n, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: _DL.soft(context), shape: BoxShape.circle),
            child: Text(n,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _DL.acc(context))),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 13, height: 1.5, color: _DL.sub(context)))),
        ]),
      );

  Widget _guideBox() {
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _DL.tile(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _DL.stroke(context)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _step('1', _DL.t(
            'یک سرور لینوکس (Ubuntu یا Debian) با IP ثابت تهیه کنید. ۱ هسته و ۱ گیگ رم کافی است.',
            'Get a Linux server (Ubuntu or Debian) with a fixed IP. 1 CPU and 1 GB RAM is enough.')),
        _step('2', _DL.t('با SSH و کاربر root وارد سرور شوید و این دستور را بزنید:',
            'Log in to the server over SSH as root and run:')),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            margin: const EdgeInsets.only(bottom: 10, left: 32, right: 32),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
                color: const Color(0xFF0B1415),
                borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              const Expanded(
                child: SelectableText(_dlSelfhostCmd,
                    style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        color: Color(0xFF9FF2E8))),
              ),
              IconButton(
                tooltip: _DL.t('کپی', 'Copy'),
                icon: const Icon(Icons.copy_rounded,
                    size: 17, color: Color(0xFF9FF2E8)),
                onPressed: () {
                  Clipboard.setData(const ClipboardData(text: _dlSelfhostCmd));
                  showToast(translate('Copied'));
                },
              ),
            ]),
          ),
        ),
        _step('3', _DL.t(
            'اگر فایروال سرویس‌دهنده (پنل ابری) فعال است، پورت‌های TCP 21115 تا 21119 و UDP 21116 را باز کنید. فایروال خود سرور را دستور بالا باز می‌کند.',
            'If your provider has a cloud firewall, open TCP 21115-21119 and UDP 21116. The command above opens the server\'s own firewall.')),
        _step('4', _DL.t(
            'آخر کار، IP و Key سرور نمایش داده می‌شود. آن‌ها را در «افزودن سرور» همین صفحه وارد کنید.',
            'At the end it prints the server IP and Key. Enter them under "Add server" on this page.')),
        _step('5', _DL.t(
            'روی هر دستگاه دیگری که می‌خواهید به آن وصل شوید یا از آن به شما وصل شوند، همین کار را بکنید: DeskLink را باز کنید، «افزودن سرور شخصی» را بزنید و همین IP و Key را وارد کنید.',
            'Do the same on every other device that should connect: open DeskLink, choose "Add your own server" and enter the same IP and Key.')),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = _DL.dark(context);
    return Directionality(
      textDirection: _DL.fa ? TextDirection.rtl : TextDirection.ltr,
      child: Center(
        child: Padding(
        padding: const EdgeInsets.all(24),
        child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 680),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xF00E1617)
                      : const Color(0xF2F4F8F7),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _DL.stroke(context)),
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(22),
                  children: [
                    Row(children: [
                      Icon(Icons.dns_rounded, color: _DL.acc(context)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_DL.t('انتخاب سرور', 'Choose server'),
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: _DL.text(context))),
                      ),
                      if (_busy)
                        const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                      IconButton(
                          icon: Icon(Icons.close_rounded,
                              color: _DL.mute(context)),
                          onPressed: () => Navigator.of(context).pop()),
                    ]),
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 14),
                      child: Text(
                          _DL.t(
                              'دو دستگاه فقط وقتی به هم وصل می‌شوند که هر دو همین سرور (همین IP و Key) را انتخاب کرده باشند.',
                              'Two devices connect only when both use the same server (same IP and Key).'),
                          style: TextStyle(
                              fontSize: 12.5, color: _DL.mute(context))),
                    ),
                    _option(
                        _DL.t('سرور DeskLink', 'DeskLink server'),
                        _DL.t('پیش‌فرض، بدون نیاز به تنظیم',
                            'Default, nothing to set up'),
                        _active.isEmpty,
                        () => _select(null)),
                    if (_active.isEmpty) const DLNetRoutePicker(),
                    for (final s in _list)
                      _option(s.name, s.host, _active == s.host,
                          () => _select(s),
                          onDelete: () => _remove(s)),
                    if (_active.isNotEmpty &&
                        !_list.any((e) => e.host == _active))
                      _option(_active, _DL.t('تنظیم‌شده از تنظیمات شبکه',
                          'Set in network settings'), true, () {}),
                    const SizedBox(height: 6),
                    if (!_adding)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          label: Text(_DL.t('افزودن سرور شخصی',
                              'Add your own server')),
                          onPressed: () => setState(() => _adding = true),
                        ),
                      )
                    else ...[
                      _field(_name, _DL.t('نام (دلخواه)', 'Name (optional)'),
                          hint: _DL.t('مثلاً سرور شرکت', 'e.g. Office server')),
                      _field(_host, _DL.t('IP یا دامنه‌ی سرور', 'Server IP or domain'),
                          hint: '203.0.113.10'),
                      _field(_key, 'Key',
                          hint: _DL.t('Key که بعد از نصب نمایش داده شد',
                              'The Key shown after setup')),
                      if (_err.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(_err,
                              style: const TextStyle(
                                  fontSize: 12.5, color: Colors.redAccent)),
                        ),
                      Row(children: [
                        ElevatedButton(
                          onPressed: _busy ? null : _add,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _DL.accent,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(_DL.t('ذخیره و استفاده', 'Save and use')),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => setState(() {
                            _adding = false;
                            _err = '';
                          }),
                          child: Text(_DL.t('انصراف', 'Cancel')),
                        ),
                      ]),
                    ],
                    const SizedBox(height: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _guide = !_guide),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          Icon(Icons.menu_book_rounded,
                              size: 18, color: _DL.acc(context)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                                _DL.t('راهنمای ساخت سرور شخصی',
                                    'How to set up your own server'),
                                style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _DL.acc(context))),
                          ),
                          Icon(
                              _guide
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              color: _DL.mute(context)),
                        ]),
                      ),
                    ),
                    if (_guide) _guideBox(),
                  ],
                ),
              ),
            ),
          ),
        ),
        ),
        ),
      ),
    );
  }
}

Widget _dlLoginCard(BuildContext context) {
  return Center(
    child: SizedBox(
      width: 380,
      child: DLGlass(
        strong: true,
        padding: const EdgeInsets.all(26),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.contacts_outlined, size: 40, color: DLC.acc(context)),
          const SizedBox(height: 12),
          Text(dlT('دفترچه‌ی آدرس', 'Address book'),
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: DLC.text(context))),
          const SizedBox(height: 6),
          Text(
              dlT('برای ذخیره و همگام‌سازی دستگاه‌ها وارد حساب خود شوید.',
                  'Sign in to save and sync your devices.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: DLC.mute(context))),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: loginDialog,
            style: ElevatedButton.styleFrom(
              backgroundColor: DLC.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size(160, 44),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(dlT('ورود', 'Sign in')),
          ),
        ]),
      ),
    ),
  );
}

// ---- Devices page ----

class _DLDevicesPage extends StatefulWidget {
  const _DLDevicesPage();
  @override
  State<_DLDevicesPage> createState() => _DLDevicesPageState();
}

class _DLDevicesPageState extends State<_DLDevicesPage> {
  @override
  void initState() {
    super.initState();
    dlRefreshFavs(force: true);
  }

  @override
  Widget build(BuildContext context) {
    final chips = [
      MapEntry('', dlT('همه', 'All')),
      MapEntry('online', dlT('آنلاین', 'Online')),
      MapEntry('fav', dlT('علاقه‌مندی‌ها', 'Favorites')),
      MapEntry('windows', dlT('ویندوز', 'Windows')),
      MapEntry('android', dlT('اندروید', 'Android')),
      MapEntry('linux', dlT('لینوکس', 'Linux')),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 0, 26, 8),
      child: Column(children: [
        DLPageHeader(
          title: dlT('دستگاه‌ها', 'Devices'),
          subtitle: AnimatedBuilder(
            animation: gFFI.recentPeersModel,
            builder: (_, __) {
              final all = gFFI.recentPeersModel.peers;
              final on = all.where((p) => p.online).length;
              return Text(dlNum(dlT('${all.length} دستگاه · $on آنلاین',
                  '${all.length} devices · $on online')));
            },
          ),
          actions: const [DLSearchBox(), DLViewToggle()],
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Obx(() => DLChips(
              items: chips, selected: dlPeerChip.value, onTap: dlSetChip)),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: RecentPeersView(menuPadding: const EdgeInsets.all(8)),
          ),
        ),
      ]),
    );
  }
}

// ---- History page ----

class _DLHistoryPage extends StatefulWidget {
  const _DLHistoryPage();
  @override
  State<_DLHistoryPage> createState() => _DLHistoryPageState();
}

class _DLHistoryPageState extends State<_DLHistoryPage> {
  late List<DLHistoryItem> _items = dlHistory();

  @override
  void initState() {
    super.initState();
    bind.mainLoadRecentPeers();
    dlRefreshFavs();
  }

  Peer _peer(String id) {
    for (final p in gFFI.recentPeersModel.peers) {
      if (p.id == id) return p;
    }
    return Peer.fromJson({'id': id});
  }

  String _group(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return dlT('امروز', 'Today');
    if (diff == 1) return dlT('دیروز', 'Yesterday');
    if (diff < 7) return dlT('این هفته', 'This week');
    return dlT('قدیمی‌تر', 'Earlier');
  }

  String _when(DateTime d) {
    final now = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day)
        .difference(DateTime(d.year, d.month, d.day))
        .inDays;
    String two(int v) => v.toString().padLeft(2, '0');
    if (diff <= 1) return dlNum('${two(d.hour)}:${two(d.minute)}');
    if (diff < 7) {
      const fa = ['دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه', 'شنبه', 'یکشنبه'];
      const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return dlFa ? fa[d.weekday - 1] : en[d.weekday - 1];
    }
    return dlNum('${d.year}/${two(d.month)}/${two(d.day)}');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 0, 26, 8),
      child: Column(children: [
        DLPageHeader(
          title: dlT('تاریخچه', 'History'),
          subtitle: Text(dlT('آخرین اتصال‌های شما', 'Your latest connections')),
          actions: [
            if (_items.isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  await bind.mainSetLocalOption(
                      key: 'desklink-history', value: '');
                  setState(() => _items = []);
                },
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text(dlT('پاک کردن', 'Clear')),
              ),
            const DLSearchBox(),
          ],
        ),
        Expanded(
          child: AnimatedBuilder(
            animation: gFFI.recentPeersModel,
            builder: (context, _) => Obx(() {
              final q = peerSearchText.value.trim().toLowerCase();
              final groups = <String, List<DLHistoryItem>>{};
              for (final e in _items) {
                final p = _peer(e.id);
                if (q.isNotEmpty &&
                    !e.id.contains(q.replaceAll(' ', '')) &&
                    !p.alias.toLowerCase().contains(q) &&
                    !p.hostname.toLowerCase().contains(q)) {
                  continue;
                }
                final d = DateTime.fromMillisecondsSinceEpoch(e.start);
                groups.putIfAbsent(_group(d), () => []).add(e);
              }
              if (groups.isEmpty) {
                return Center(
                  child: Text(
                      dlT('هنوز اتصالی ثبت نشده است.', 'No connections yet.'),
                      style: TextStyle(color: DLC.mute(context))),
                );
              }
              return ListView(children: [
                for (final g in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 12),
                    child: Row(children: [
                      Text(g.key,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: DLC.text(context))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Container(
                              height: 1, color: DLC.stroke(context))),
                    ]),
                  ),
                  Wrap(spacing: 16, runSpacing: 16, children: [
                    for (final e in g.value)
                      SizedBox(
                        width: 252,
                        height: 196,
                        child: DLPeerCard(
                          peer: _peer(e.id),
                          meta:
                              '${_when(DateTime.fromMillisecondsSinceEpoch(e.start))}\n${dlDuration(e.dur)}',
                          onConnect: () => connect(context, e.id),
                          onFile: () =>
                              connect(context, e.id, isFileTransfer: true),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 14),
                ],
              ]);
            }),
          ),
        ),
      ]),
    );
  }
}
