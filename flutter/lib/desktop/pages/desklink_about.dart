part of 'desktop_setting_page.dart';

// DESKLINK-BRAND: About page in the DeskLink style. The upstream copyright and the
// AGPL-3.0 notice are kept behind "Open-source licenses", as the license requires.

final bool _dlAboutEnabled = true;
const _dlAboutHost = 'desk.task-manager.ir';
const _dlSite = 'https://pazoki.org';
const _dlSupport = 'https://t.me/Fit_man';
const _dlSource = 'https://github.com/sinapazoki/desklink';

class _DLAbout extends StatefulWidget {
  const _DLAbout();
  @override
  State<_DLAbout> createState() => _DLAboutState();
}

class _DLAboutState extends State<_DLAbout> {
  // '' = not checked yet, 'checking', 'latest', 'available', 'installing'
  String _upd = '';
  String _newVersion = '';

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!isWindows) return;
    setState(() => _upd = 'checking');
    final r = await bind.mainGetCommon(key: 'desklink-update-check');
    if (!mounted) return;
    var v = '';
    if (r.isNotEmpty) {
      try {
        final m = jsonDecode(r) as Map<String, dynamic>;
        if (m['available'] == true) v = '${m['version'] ?? ''}';
      } catch (e) {
        debugPrint('DeskLink update: $e');
      }
    }
    setState(() {
      _newVersion = v;
      _upd = v.isEmpty ? 'latest' : 'available';
    });
  }

  String _serverLabel() {
    final h = bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
    if (h.isEmpty || h == _dlAboutHost) {
      return dlT('سرور DeskLink', 'DeskLink server');
    }
    try {
      final raw = bind.mainGetLocalOption(key: 'desklink-servers');
      if (raw.isNotEmpty) {
        for (final e in jsonDecode(raw) as List) {
          if (e['host'] == h && '${e['name'] ?? ''}'.isNotEmpty) {
            return '${e['name']}';
          }
        }
      }
    } catch (_) {}
    return h;
  }

  void _licenses(String license) {
    gFFI.dialogManager.show((setState, close, context) => CustomAlertDialog(
          title: Text(dlT('مجوزهای متن‌باز', 'Open-source licenses')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: SelectableText(
                'DeskLink is based on RustDesk (https://github.com/rustdesk/rustdesk).\n'
                'Copyright © ${DateTime.now().year} Purslane Tech Pte. Ltd.\n'
                'Licensed under the GNU Affero General Public License v3.0 (AGPL-3.0):\n'
                'https://www.gnu.org/licenses/agpl-3.0.html\n\n'
                'Source code of this build: $_dlSource'
                '${license.trim().isEmpty ? '' : '\n\n${license.trim()}'}',
                style: const TextStyle(fontSize: 12.5, height: 1.6),
              ),
            ),
          ),
          actions: [dialogButton('Close', onPressed: close)],
          onCancel: close,
        ));
  }

  @override
  Widget build(BuildContext context) {
    return futureBuilder(future: () async {
      return {
        'version': await bind.mainGetVersion(),
        'build': await bind.mainGetBuildDate(),
        'fp': await bind.mainGetFingerprint(),
        'id': await bind.mainGetMyId(),
        'license': await bind.mainGetLicense(),
      };
    }(), hasData: (d) {
      Widget info(IconData icon, String label, String value,
          {bool copy = true, bool ltr = true}) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: DLC.tile(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: DLC.stroke(context)),
          ),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                  color: DLC.soft(context),
                  borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 18, color: DLC.acc(context)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(fontSize: 12, color: DLC.mute(context))),
                  const SizedBox(height: 2),
                  Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: ltr ? TextDirection.ltr : null,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: DLC.text(context))),
                ],
              ),
            ),
            if (copy)
              IconButton(
                tooltip: translate('Copy'),
                icon: Icon(Icons.copy_rounded,
                    size: 17, color: DLC.mute(context)),
                onPressed: () => dlCopy(value),
              ),
          ]),
        );
      }

      Widget chip(Widget child, Color bg, Color border, {VoidCallback? onTap}) {
        return InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: border),
            ),
            child: child,
          ),
        );
      }

      Widget link(IconData icon, String label, String url) => Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => launchUrlString(url),
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: DLC.tile(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: DLC.stroke(context)),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, size: 17, color: DLC.acc(context)),
                  const SizedBox(width: 8),
                  Text(label,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: DLC.acc(context))),
                ]),
              ),
            ),
          );

      const cText = Color(0xFFCFE2DF);
      final updChip = switch (_upd) {
        'checking' => chip(
            Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 8),
              Text(dlT('در حال بررسی…', 'Checking…'),
                  style: const TextStyle(fontSize: 13, color: cText)),
            ]),
            const Color(0x12FFFFFF),
            const Color(0x24FFFFFF)),
        'available' => chip(
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.system_update_alt_rounded,
                  size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(dlT('نصب نسخه‌ی $_newVersion', 'Install $_newVersion'),
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ]),
            DLC.accent,
            DLC.accent, onTap: () {
            bind.mainSetCommon(key: 'desklink-update-install', value: '');
            setState(() => _upd = 'installing');
          }),
        'installing' => chip(
            Text(dlT('در حال دانلود و نصب…', 'Downloading and installing…'),
                style: const TextStyle(fontSize: 13, color: cText)),
            const Color(0x12FFFFFF),
            const Color(0x24FFFFFF)),
        'latest' => chip(
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.check_rounded,
                  size: 15, color: Color(0xFF7EE2B6)),
              const SizedBox(width: 6),
              Text(dlT('آخرین نسخه را دارید', 'You have the latest version'),
                  style:
                      const TextStyle(fontSize: 13, color: Color(0xFF7EE2B6))),
            ]),
            const Color(0x2422C58B),
            const Color(0x6622C58B)),
        _ => const SizedBox.shrink(),
      };

      return Directionality(
        textDirection: dlDir,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: DLC.stroke(context)),
                        gradient: const LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [Color(0xFF0F3B37), Color(0xFF10202A)],
                        ),
                      ),
                      child: Column(children: [
                        Image.asset('assets/icon.png',
                            height: 74,
                            errorBuilder: (_, __, ___) => const SizedBox()),
                        const SizedBox(height: 10),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: RichText(
                            text: const TextSpan(
                              style: TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFEAF1F0)),
                              children: [
                                TextSpan(text: 'Desk'),
                                TextSpan(
                                    text: 'Link',
                                    style: TextStyle(color: DLC.accent)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                            dlT('دسترسی سریع و امن به هر دستگاه، روی سرور خودتان',
                                'Fast, private remote access on your own server'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 14.5, color: Color(0xFFAEBBBB))),
                        const SizedBox(height: 18),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            chip(
                                Text.rich(TextSpan(children: [
                                  TextSpan(text: '${dlT('نسخه‌ی', 'Version')} '),
                                  TextSpan(
                                      text: '${d['version']}',
                                      style: const TextStyle(
                                          fontFamilyFallback: ['Inter'])),
                                ]),
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF5FE0D2))),
                                const Color(0x2914A89B),
                                const Color(0x6614A89B)),
                            updChip,
                            if (isWindows && _upd != 'installing')
                              chip(
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.refresh_rounded,
                                        size: 15, color: cText),
                                    const SizedBox(width: 6),
                                    Text(
                                        dlT('بررسی به‌روزرسانی',
                                            'Check for updates'),
                                        style: const TextStyle(
                                            fontSize: 13, color: cText)),
                                  ]),
                                  const Color(0x12FFFFFF),
                                  const Color(0x24FFFFFF),
                                  onTap: _check),
                          ],
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(
                        child: info(Icons.devices_rounded,
                            dlT('شناسه‌ی این دستگاه (ID)', 'This device ID'),
                            formatID('${d['id']}'))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: info(Icons.dns_rounded,
                            dlT('سرور فعلی', 'Current server'), _serverLabel(),
                            copy: false, ltr: false)),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                        child: info(Icons.schedule_rounded,
                            dlT('تاریخ ساخت', 'Build date'), '${d['build']}')),
                    const SizedBox(width: 12),
                    Expanded(
                        child: info(Icons.fingerprint_rounded,
                            dlT('اثر انگشت (Fingerprint)', 'Fingerprint'),
                            '${d['fp']}')),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    link(Icons.link_rounded,
                        dlT('وب‌سایت pazoki.org', 'Website pazoki.org'),
                        _dlSite),
                    const SizedBox(width: 12),
                    link(Icons.chat_bubble_outline_rounded,
                        dlT('پشتیبانی در تلگرام', 'Support on Telegram'),
                        _dlSupport),
                  ]),
                  const SizedBox(height: 22),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('© ${DateTime.now().year} DeskLink · ',
                        textDirection: TextDirection.ltr,
                        style:
                            TextStyle(fontSize: 12, color: DLC.mute(context))),
                    InkWell(
                      onTap: () => _licenses('${d['license']}'),
                      child: Text(dlT('مجوزهای متن‌باز', 'Open-source licenses'),
                          style: TextStyle(
                              fontSize: 12,
                              color: DLC.acc(context),
                              decoration: TextDecoration.underline)),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}
