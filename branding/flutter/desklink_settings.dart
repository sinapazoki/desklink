part of 'desktop_setting_page.dart';

// DESKLINK-BRAND: settings in the DeskLink style: glass side menu, grouped glass cards,
// switches instead of checkboxes, theme tiles and a security status card. Every option,
// dialog and page stays upstream's; only the look changes.

final bool _dlSettingsOn = true;

const Map<String, IconData> _dlOptionIcons = {
  'enable-keyboard': Icons.keyboard_outlined,
  'enable-clipboard': Icons.content_paste_rounded,
  'enable-file-transfer': Icons.folder_outlined,
  'enable-audio': Icons.mic_none_rounded,
  'enable-camera': Icons.videocam_outlined,
  'enable-terminal': Icons.terminal_rounded,
  'enable-remote-printer': Icons.print_outlined,
  'enable-tunnel': Icons.swap_horiz_rounded,
  'enable-remote-restart': Icons.restart_alt_rounded,
  'enable-record-session': Icons.fiber_manual_record_outlined,
  'enable-block-input': Icons.block_rounded,
  'allow-remote-config-modification': Icons.tune_rounded,
  'enable-lan-discovery': Icons.wifi_tethering_rounded,
  'direct-server': Icons.lan_outlined,
  'allow-auto-record-incoming': Icons.fiber_manual_record_outlined,
  'allow-auto-record-outgoing': Icons.fiber_manual_record_outlined,
  'enable-hwcodec': Icons.memory_rounded,
  'allow-always-software-render': Icons.brush_outlined,
  'enable-udp-punch': Icons.hub_outlined,
  'enable-ipv6-punch': Icons.hub_outlined,
  'allow-websocket': Icons.public_rounded,
  'enable-directx-capture': Icons.monitor_rounded,
  'enable-abr': Icons.speed_rounded,
  'enable-confirm-closing-tabs': Icons.tab_rounded,
  'enable-open-new-connections-in-tabs': Icons.tab_rounded,
  'allow-auto-disconnect': Icons.timer_outlined,
  'allow-only-conn-window-open': Icons.web_asset_rounded,
  'enable-trusted-devices': Icons.verified_user_outlined,
};

extension _DLSettingsShell on _DesktopSettingPageState {
  Widget _dlSettingsShell(BuildContext context) {
    final dark = DLC.dark(context);
    final tabs = _settingTabs();
    return Scaffold(
      backgroundColor: DLC.bg(context),
      body: Directionality(
        textDirection: dlDir,
        child: Stack(children: [
          PositionedDirectional(
            top: -200,
            end: -120,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 90, sigmaY: 90),
              child: Container(
                  width: 560,
                  height: 560,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dark
                          ? const Color(0x5C14A89B)
                          : const Color(0x4714A89B))),
            ),
          ),
          PositionedDirectional(
            bottom: -220,
            start: 160,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 100, sigmaY: 100),
              child: Container(
                  width: 480,
                  height: 480,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dark
                          ? const Color(0x572C5D8F)
                          : const Color(0x425A8CC8))),
            ),
          ),
          _buildBlock(children: [
            SizedBox(
              width: 250,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 8, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: Text(translate('Settings'),
                          style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              color: DLC.text(context))),
                    ),
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(8, 2, 8, 16),
                      child: FutureBuilder<String>(
                        future: bind.mainGetVersion(),
                        builder: (_, s) => Text(
                            '${dlT('نسخه‌ی', 'Version')} ${s.data ?? ''}',
                            style: TextStyle(
                                fontSize: 12.5, color: DLC.mute(context))),
                      ),
                    ),
                    Flexible(
                      child: DLGlass(
                        padding: const EdgeInsets.all(8),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            _dlHomeItem(),
                            for (final t in tabs) _dlTabItem(t),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: controller,
                physics: const NeverScrollableScrollPhysics(),
                children: _children(),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _dlHomeItem() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          try {
            Get.find<DesktopTabController>().jumpTo(0);
          } catch (e) {
            debugPrint('DeskLink home: $e');
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: DLC.tile(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: DLC.stroke(context)),
          ),
          child: Row(children: [
            Icon(Icons.home_outlined, size: 19, color: DLC.acc(context)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(dlT('بازگشت به صفحه‌ی اصلی', 'Back to home'),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: DLC.acc(context))),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _dlTabItem(_TabInfo tab) {
    return Obx(() {
      final selected = tab.key == selectedTab.value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (selectedTab.value != tab.key) {
              final index = DesktopSettingPage.tabKeys.indexOf(tab.key);
              if (index == -1) return;
              controller.jumpToPage(index);
            }
            selectedTab.value = tab.key;
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: selected ? DLC.soft(context) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color:
                      selected ? const Color(0x5514A89B) : Colors.transparent),
            ),
            child: Row(children: [
              Icon(selected ? tab.selected : tab.unselected,
                  size: 19,
                  color: selected ? DLC.acc(context) : DLC.sub(context)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(translate(tab.label),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                        color:
                            selected ? DLC.acc(context) : DLC.sub(context))),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

Widget _dlCard(String title, List<Widget> children, List<Widget>? suffix) {
  return Builder(builder: (context) {
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(22, 18, 26, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 6, 8),
                child: Row(children: [
                  Expanded(
                    child: Text(translate(title),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: DLC.sub(context))),
                  ),
                  ...?suffix,
                ]),
              ),
              DLGlass(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  });
}

Widget _dlOptionRow(BuildContext context, String label, String key, RxBool ref,
    void Function(bool?)? onChanged, Widget? trailing, bool enabled) {
  final icon = _dlOptionIcons[key];
  return InkWell(
    borderRadius: BorderRadius.circular(10),
    onTap: onChanged == null ? null : () => onChanged(!ref.value),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Obx(() => Row(children: [
            if (icon != null) ...[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: DLC.soft(context),
                    borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, size: 18, color: DLC.acc(context)),
              ),
              const SizedBox(width: 13),
            ],
            Expanded(
              child: Text(translate(label),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: enabled
                          ? DLC.text(context)
                          : disabledTextColor(context, false))),
            ),
            if (trailing != null) trailing,
            const SizedBox(width: 10),
            DLToggle(value: ref.value, onChanged: onChanged),
          ])),
    ),
  );
}

Widget _dlThemeTiles(BuildContext context, String current,
    Future<void> Function(String)? onChanged) {
  Widget tile(String value, String label, Widget preview) {
    final on = current == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onChanged == null ? null : () => onChanged(value),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: on ? DLC.soft(context) : DLC.tile(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: on ? DLC.accent : DLC.stroke(context),
                width: on ? 1.5 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(height: 62, child: preview)),
            const SizedBox(height: 8),
            Row(children: [
              if (on) ...[
                Icon(Icons.check_rounded, size: 15, color: DLC.acc(context)),
                const SizedBox(width: 4),
              ],
              Text(translate(label),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                      color: on ? DLC.acc(context) : DLC.sub(context))),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget mini(Color bg, Color side, Color bar) => Container(
        color: bg,
        padding: const EdgeInsets.all(6),
        child: Row(children: [
          Container(
              width: 16,
              decoration: BoxDecoration(
                  color: side, borderRadius: BorderRadius.circular(5))),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                      height: 16,
                      decoration: BoxDecoration(
                          color: bar, borderRadius: BorderRadius.circular(5))),
                  const SizedBox(height: 6),
                  FractionallySizedBox(
                    widthFactor: 0.45,
                    child: Container(
                        height: 16,
                        decoration: BoxDecoration(
                            color: DLC.accent,
                            borderRadius: BorderRadius.circular(5))),
                  ),
                ]),
          ),
        ]),
      );

  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(children: [
      tile('light', 'Light',
          mini(const Color(0xFFE8F0EE), Colors.white, const Color(0xCCFFFFFF))),
      const SizedBox(width: 10),
      tile('dark', 'Dark',
          mini(const Color(0xFF0A0F10), const Color(0xFF1B2324), const Color(0x18FFFFFF))),
      const SizedBox(width: 10),
      tile(
          'system',
          'Follow System',
          Row(children: [
            Expanded(
                child: mini(const Color(0xFF0A0F10), const Color(0xFF1B2324),
                    const Color(0x18FFFFFF))),
            Expanded(
                child: mini(const Color(0xFFE8F0EE), Colors.white,
                    const Color(0xCCFFFFFF))),
          ])),
    ]),
  );
}

class _DLSecurityStatus extends StatefulWidget {
  const _DLSecurityStatus();
  @override
  State<_DLSecurityStatus> createState() => _DLSecurityStatusState();
}

class _DLSecurityStatusState extends State<_DLSecurityStatus> {
  bool _pw = false;

  @override
  void initState() {
    super.initState();
    bind.mainGetCommon(key: 'permanent-password-set').then((v) {
      if (mounted) setState(() => _pw = v == 'true');
    });
  }

  @override
  Widget build(BuildContext context) {
    final tfa = bind.mainHasValid2FaSync();
    final approve = bind.mainGetOptionSync(key: kOptionApproveMode);
    final click = approve != 'password';
    final white = bind.mainGetOptionSync(key: kOptionWhitelist).isNotEmpty;
    final checks = [
      (_pw, dlT('رمز دائمی تنظیم شده', 'Permanent password set')),
      (tfa, dlT('تأیید دومرحله‌ای فعال', '2FA enabled')),
      (click, dlT('فقط با تأیید شما وصل می‌شوند', 'Connections need your approval')),
      (white, dlT('لیست IP مجاز', 'IP whitelist')),
    ];
    final score = checks.where((c) => c.$1).length;
    final good = score >= 3;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(22, 18, 26, 0),
          child: DLGlass(
            strong: true,
            border: good ? const Color(0x6614A89B) : const Color(0x66E8B44C),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                    color: good ? DLC.accent : const Color(0xFFE8B44C),
                    borderRadius: BorderRadius.circular(14)),
                child: Icon(
                    good ? Icons.verified_user_rounded : Icons.shield_outlined,
                    color: Colors.white,
                    size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        good
                            ? dlT('امنیت شما خوب است', 'Your security is good')
                            : dlT('امنیت را بهتر کنید', 'Improve your security'),
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: DLC.text(context))),
                    const SizedBox(height: 3),
                    Text(
                        checks
                            .map((c) => '${c.$1 ? '✓' : '✗'} ${c.$2}')
                            .join('  ·  '),
                        style: TextStyle(
                            fontSize: 12.5, color: DLC.mute(context))),
                  ],
                ),
              ),
              Text(dlNum('$score/4'),
                  style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: good ? DLC.acc(context) : const Color(0xFFE8B44C))),
            ]),
          ),
        ),
      ),
    );
  }
}
