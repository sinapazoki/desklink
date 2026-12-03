part of 'desktop_setting_page.dart';

// DESKLINK-BRAND: About page in the DeskLink style. RustDesk's copyright and the
// AGPL-3.0 notice stay visible, as the license requires.

final bool _dlAboutEnabled = true;

bool get _dlFa {
  final l = bind.mainGetLocalOption(key: 'lang');
  if (l == 'fa') return true;
  if (l.isNotEmpty && l != 'default') return false;
  return Platform.localeName.toLowerCase().startsWith('fa');
}

String _dlT(String fa, String en) => _dlFa ? fa : en;

class _DLAbout extends StatelessWidget {
  const _DLAbout();

  static const _accent = Color(0xFF14A89B);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = dark ? const Color(0xFFEAF1F0) : const Color(0xFF11201F);
    final mute = dark ? const Color(0xFF8B9A9B) : const Color(0xFF56676A);
    final tile = dark ? const Color(0x10FFFFFF) : const Color(0xB3FFFFFF);
    final stroke = dark ? const Color(0x1AFFFFFF) : const Color(0x1A0A3C3C);
    return futureBuilder(future: () async {
      return {
        'version': await bind.mainGetVersion(),
        'build': await bind.mainGetBuildDate(),
        'fp': await bind.mainGetFingerprint(),
        'id': await bind.mainGetMyId(),
        'license': await bind.mainGetLicense(),
      };
    }(), hasData: (d) {
      Widget info(IconData icon, String label, String value) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: tile,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: stroke),
          ),
          child: Row(children: [
            Icon(icon, size: 19, color: _accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 12, color: mute)),
                  const SizedBox(height: 2),
                  SelectableText(value,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: text)),
                ],
              ),
            ),
            IconButton(
              tooltip: translate('Copy'),
              icon: Icon(Icons.copy_rounded, size: 17, color: mute),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
                showToast(translate('Copied'));
              },
            ),
          ]),
        );
      }

      final license = '${d['license']}'.trim();
      return Directionality(
        textDirection: _dlFa ? TextDirection.rtl : TextDirection.ltr,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: dark
                          ? const [Color(0xFF0F3B37), Color(0xFF10202A)]
                          : const [Color(0xFFD5F1EC), Color(0xFFE3ECF5)],
                    ),
                    border: Border.all(color: stroke),
                  ),
                  child: Column(children: [
                    Image.asset(
                        dark ? 'assets/logo_dark.png' : 'assets/logo_light.png',
                        height: 64,
                        errorBuilder: (_, __, ___) => Text(
                            bind.mainGetAppNameSync(),
                            style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                color: text))),
                    const SizedBox(height: 12),
                    Text(
                        _dlT('دسترسی سریع و امن به هر دستگاه، روی سرور خودتان',
                            'Fast, private remote access on your own server'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: mute)),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: _accent.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _accent.withOpacity(0.4)),
                      ),
                      child: Text('${_dlT('نسخه', 'Version')} ${d['version']}',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: dark
                                  ? const Color(0xFF5FE0D2)
                                  : const Color(0xFF0A6F66))),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                info(Icons.badge_outlined, _dlT('شناسه (ID)', 'ID'),
                    '${d['id']}'),
                const SizedBox(height: 8),
                info(Icons.event_outlined, _dlT('تاریخ ساخت', 'Build date'),
                    '${d['build']}'),
                if (!isWeb) ...[
                  const SizedBox(height: 8),
                  info(Icons.fingerprint_rounded,
                      _dlT('اثر انگشت (Fingerprint)', 'Fingerprint'),
                      '${d['fp']}'),
                ],
                const SizedBox(height: 18),
                Text(
                  '${_dlT('DeskLink بر پایه‌ی RustDesk ساخته شده است، یک نرم‌افزار متن‌باز با مجوز AGPL-3.0.', 'DeskLink is built on RustDesk, open-source software licensed under AGPL-3.0.')}\n'
                  'Copyright © ${DateTime.now().year} Purslane Tech Pte. Ltd.'
                  '${license.isEmpty ? '' : '\n$license'}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, height: 1.6, color: mute),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
