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
                      case 2:
                      case 3:
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: _DLGlass(
                              padding: const EdgeInsets.all(8),
                              child: const PeerTabPage()),
                        );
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
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              if (tab != null) gFFI.peerTabModel.setCurrentTab(tab);
              _dlPage.value = page;
            },
            child: Container(
              width: 62,
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: active ? _DL.soft(context) : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: active
                        ? _DL.accent.withOpacity(0.3)
                        : Colors.transparent),
              ),
              child: Column(children: [
                Icon(icon,
                    size: 21,
                    color: active ? _DL.acc(context) : _DL.mute(context)),
                const SizedBox(height: 4),
                Text(label,
                    style: TextStyle(
                        fontSize: 10.5,
                        color: active ? _DL.acc(context) : _DL.mute(context))),
              ]),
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
                _DL.t('دستگاه‌ها', 'Devices')),
            item(2, Icons.contacts_outlined, _DL.t('دفترچه', 'Book'), tab: 3),
            item(3, Icons.history, _DL.t('اخیر', 'Recent'), tab: 0),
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
