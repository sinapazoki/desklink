part of 'install_page.dart';

// DESKLINK-BRAND: first-run install screen in the DeskLink style. Install logic,
// options and paths are upstream's.

final bool _dlInstallOn = true;

extension _DLInstall on _InstallPageBodyState {
  Widget _dlInstallBody(BuildContext context) {
    final dark = DLC.dark(context);
    Widget opt(RxBool v, String label) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(fontSize: 14, color: DLC.text(context))),
            ),
            Obx(() => DLToggle(
                value: v.value,
                onChanged: btnEnabled.value ? (x) => v.value = x : null)),
          ]),
        );
    return Directionality(
      textDirection: dlDir,
      child: Scaffold(
        backgroundColor: DLC.bg(context),
        body: Stack(children: [
          PositionedDirectional(
            top: -220,
            end: -120,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 90, sigmaY: 90),
              child: Container(
                  width: 480,
                  height: 480,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dark
                          ? const Color(0x5C14A89B)
                          : const Color(0x4714A89B))),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  SizedBox(
                    width: 240,
                    child: Column(children: [
                      Image.asset('assets/icon.png',
                          height: 86,
                          errorBuilder: (_, __, ___) => const SizedBox()),
                      const SizedBox(height: 12),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: RichText(
                          text: TextSpan(
                            style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                color: DLC.text(context)),
                            children: const [
                              TextSpan(text: 'Desk'),
                              TextSpan(
                                  text: 'Link',
                                  style: TextStyle(color: DLC.accent)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                          dlT('دسترسی سریع و امن به هر دستگاه،\nروی سرور خودتان',
                              'Fast, private remote access\non your own server'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13.5,
                              height: 1.7,
                              color: DLC.sub(context))),
                    ]),
                  ),
                  const SizedBox(width: 28),
                  Expanded(
                    child: DLGlass(
                      strong: true,
                      radius: 20,
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(dlT('نصب روی این کامپیوتر', 'Install on this computer'),
                              style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: DLC.text(context))),
                          const SizedBox(height: 4),
                          Text(
                              dlT('با نصب، DeskLink همراه ویندوز اجرا می‌شود و بدون حضور شما هم می‌شود به این کامپیوتر وصل شد.',
                                  'Once installed, DeskLink starts with Windows and this computer can be reached even when you are away.'),
                              style: TextStyle(
                                  fontSize: 12.5, color: DLC.mute(context))),
                          const SizedBox(height: 16),
                          Text(dlT('محل نصب', 'Install location'),
                              style: TextStyle(
                                  fontSize: 12, color: DLC.mute(context))),
                          const SizedBox(height: 5),
                          Row(children: [
                            Expanded(
                              child: TextField(
                                controller: controller,
                                readOnly: true,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                    fontSize: 13, color: DLC.text(context)),
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: true,
                                  fillColor: DLC.input(context),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 12),
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(11),
                                      borderSide: BorderSide(
                                          color: DLC.stroke(context))),
                                  enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(11),
                                      borderSide: BorderSide(
                                          color: DLC.stroke(context))),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Obx(() => OutlinedButton.icon(
                                  onPressed: btnEnabled.value
                                      ? selectInstallPath
                                      : null,
                                  icon: const Icon(Icons.folder_outlined,
                                      size: 16),
                                  label: Text(dlT('تغییر', 'Change')),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: DLC.acc(context),
                                    side: BorderSide(
                                        color: DLC.stroke(context)),
                                    minimumSize: const Size(0, 44),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(11)),
                                  ),
                                )),
                          ]),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: controller,
                            builder: (context, value, child) =>
                                InstallDirectoryWarning(
                                    directoryPath: value.text),
                          ),
                          const SizedBox(height: 8),
                          opt(startmenu,
                              dlT('میان‌بر در منوی Start', 'Start menu shortcut')),
                          opt(desktopicon,
                              dlT('آیکن روی دسکتاپ', 'Desktop icon')),
                          opt(printer,
                              dlT('پرینتر DeskLink (چاپ از راه دور)',
                                  'DeskLink printer (remote printing)')),
                          const SizedBox(height: 14),
                          Obx(() => showProgress.value
                              ? const Padding(
                                  padding: EdgeInsets.only(bottom: 12),
                                  child: LinearProgressIndicator(
                                      color: DLC.accent))
                              : const SizedBox.shrink()),
                          Row(children: [
                            Expanded(
                              flex: 3,
                              child: Obx(() => ElevatedButton.icon(
                                    onPressed:
                                        btnEnabled.value ? install : null,
                                    icon: const Icon(Icons.check_rounded,
                                        size: 18),
                                    label: Text(dlT('نصب', 'Install'),
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: DLC.accent,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      minimumSize: const Size(0, 46),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(13)),
                                    ),
                                  )),
                            ),
                            if (!bind.installShowRunWithoutInstall()) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: Obx(() => OutlinedButton(
                                      onPressed: btnEnabled.value
                                          ? () => bind
                                              .installRunWithoutInstall()
                                          : null,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: DLC.sub(context),
                                        side: BorderSide(
                                            color: DLC.stroke(context)),
                                        minimumSize: const Size(0, 46),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(13)),
                                      ),
                                      child: Text(dlT('اجرا بدون نصب',
                                          'Run without installing')),
                                    )),
                              ),
                            ],
                          ]),
                          const SizedBox(height: 10),
                          Center(
                            child: InkWell(
                              onTap: () =>
                                  launchUrlString('https://pazoki.org'),
                              child: Text(
                                  dlT('با نصب، شرایط استفاده را می‌پذیرید.',
                                      'By installing you accept the terms of use.'),
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: DLC.mute(context))),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
